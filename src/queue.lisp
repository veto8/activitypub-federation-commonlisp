(in-package #:activitypub-federation-commonlisp)

(defstruct delivery-job
  id
  actor-id
  inbox-url
  body
  attempts
  next-time
  last-error)

(defclass delivery-queue ()
  ((lock :initform (bordeaux-threads:make-lock "delivery-queue-lock") :reader queue-lock)
   (cv :initform (bordeaux-threads:make-condition-variable :name "delivery-queue-cv") :reader queue-cv)
   (jobs :initform '() :accessor queue-jobs)
   (thread :initform nil :accessor queue-thread)
   (threads :initform '() :accessor queue-threads)
   (running :initform nil :accessor queue-running)
   (max-attempts :initarg :max-attempts :initform 5 :reader queue-max-attempts)
   (base-delay :initarg :base-delay :initform 2 :reader queue-base-delay)
   (workers :initarg :workers :initform 1 :reader queue-workers)
   (path :initarg :path :initform nil :accessor queue-path)
   (store :initarg :store :initform nil :accessor queue-store)))

(defun make-delivery-queue (&key (max-attempts 5) (base-delay 2) (workers 1) path store)
  (make-instance 'delivery-queue :max-attempts max-attempts :base-delay base-delay
                                :workers workers :path path :store store))

(defun job->json (job)
  (list (cons "id" (delivery-job-id job))
        (cons "actorId" (delivery-job-actor-id job))
        (cons "inboxUrl" (delivery-job-inbox-url job))
        (cons "body" (delivery-job-body job))
        (cons "attempts" (delivery-job-attempts job))
        (cons "nextTime" (delivery-job-next-time job))
        (cons "lastError" (delivery-job-last-error job))))

(defun json->job (json)
  (make-delivery-job :id (jget json "id")
                     :actor-id (jget json "actorId")
                     :inbox-url (jget json "inboxUrl")
                     :body (jget json "body")
                     :attempts (or (jget json "attempts") 0)
                     :next-time (or (jget json "nextTime") (get-universal-time))
                     :last-error (jget json "lastError")))

(defun persist-queue (queue)
  (cond
    ((queue-store queue)
     (store-save-queue-jobs (queue-store queue)
                            (mapcar #'job->json (queue-jobs queue))))
    ((queue-path queue)
     (write-json-file (queue-path queue)
                      (list (cons "jobs" (coerce (mapcar #'job->json (queue-jobs queue)) 'vector)))))))

(defun load-queue (queue)
  (cond
    ((queue-store queue)
     (let ((jobs (store-load-queue-jobs (queue-store queue))))
       (when jobs
         (setf (queue-jobs queue) (mapcar #'json->job jobs)))))
    ((and (queue-path queue) (probe-file (queue-path queue)))
     (let ((json (read-json-file (queue-path queue))))
       (when json
         (setf (queue-jobs queue)
               (mapcar #'json->job (json-items (jget json "jobs")))))))))

(defun enqueue-delivery (queue actor-id inbox-url body &key (id (random-id)))
  (bordeaux-threads:with-lock-held ((queue-lock queue))
    (or (find id (queue-jobs queue) :key #'delivery-job-id :test #'string=)
        (let ((job (make-delivery-job :id id
                                      :actor-id actor-id
                                      :inbox-url inbox-url
                                      :body body
                                      :attempts 0
                                      :next-time (get-universal-time)
                                      :last-error nil)))
          (setf (queue-jobs queue) (append (queue-jobs queue) (list job)))
          (persist-queue queue)
          (bordeaux-threads:condition-notify (queue-cv queue))
          job))))

(defun queue-due-job (queue now)
  (bordeaux-threads:with-lock-held ((queue-lock queue))
    (let ((job (find-if (lambda (item) (<= (delivery-job-next-time item) now))
                        (queue-jobs queue))))
      (when job
        (setf (queue-jobs queue) (remove job (queue-jobs queue)))
        (persist-queue queue))
      job)))

(defun queue-requeue-job (queue job)
  (bordeaux-threads:with-lock-held ((queue-lock queue))
    (setf (queue-jobs queue) (append (queue-jobs queue) (list job)))
    (persist-queue queue)
    (bordeaux-threads:condition-notify (queue-cv queue))))

(defun delivery-backoff-seconds (queue attempts)
  (* (queue-base-delay queue) (expt 2 (max 0 (1- attempts)))))

(defun run-delivery-job (node job)
  (let ((actor (find-actor-in-memory (delivery-job-actor-id job))))
    (unless actor
      (fail 400 "Delivery actor ~A not found" (delivery-job-actor-id job)))
    (post-activity-now actor (json-decode (string-to-octets (delivery-job-body job)))
                       (delivery-job-inbox-url job))))

(defun delivery-worker-loop (node queue)
  (loop while (queue-running queue) do
    (let* ((now (get-universal-time))
           (job (queue-due-job queue now)))
      (if job
          (handler-case
              (progn
                (run-delivery-job node job)
                (store-persist-node (node-store node) node))
            (error (condition)
              (setf (delivery-job-attempts job) (1+ (delivery-job-attempts job))
                    (delivery-job-last-error job) (princ-to-string condition))
              (if (< (delivery-job-attempts job) (queue-max-attempts queue))
                  (progn
                    (setf (delivery-job-next-time job)
                          (+ (get-universal-time)
                             (delivery-backoff-seconds queue (delivery-job-attempts job))))
                    (queue-requeue-job queue job))
                  (progn
                    (store-record-dead-letter
                     (node-store node)
                     (list (cons "id" (delivery-job-id job))
                           (cons "actor" (delivery-job-actor-id job))
                           (cons "inbox" (delivery-job-inbox-url job))
                           (cons "body" (delivery-job-body job))
                           (cons "attempts" (delivery-job-attempts job))
                           (cons "error" (delivery-job-last-error job)))
                     "delivery-max-attempts")
                    (store-persist-node (node-store node) node)))))
          (bordeaux-threads:with-lock-held ((queue-lock queue))
            (when (queue-running queue)
              (bordeaux-threads:condition-wait (queue-cv queue) (queue-lock queue)
                                               :timeout 1)))))))

(defun start-delivery-queue (node queue)
  (load-queue queue)
  (unless (queue-running queue)
    (setf (queue-running queue) t)
    (setf (queue-threads queue)
          (loop for i from 1 to (max 1 (queue-workers queue))
                collect (bordeaux-threads:make-thread
                         (lambda () (delivery-worker-loop node queue))
                         :name (format nil "delivery-queue-~A-~D" (node-domain node) i)))))
  queue)

(defun stop-delivery-queue (queue)
  (when queue
    (setf (queue-running queue) nil)
    (bordeaux-threads:with-lock-held ((queue-lock queue))
      (bordeaux-threads:condition-notify (queue-cv queue)))
    (dolist (thread (queue-threads queue))
      (when (and thread (bordeaux-threads:thread-alive-p thread))
        (ignore-errors (bordeaux-threads:join-thread thread))))
    (setf (queue-threads queue) nil))
  queue)

(defun replay-dead-letter-to-queue (store queue index)
  (let ((item (store-replay-dead-letter store index)))
    (when item
      (let* ((payload (jget item "payload"))
             (actor (jget payload "actor"))
             (inbox (jget payload "inbox"))
             (body (jget payload "body")))
        (when (and actor inbox body)
          (enqueue-delivery queue actor inbox body :id (or (jget payload "id") (random-id))))))))

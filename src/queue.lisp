(in-package #:activitypub-federation-commonlisp)

(defstruct delivery-job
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
   (running :initform nil :accessor queue-running)
   (max-attempts :initarg :max-attempts :initform 5 :reader queue-max-attempts)
   (base-delay :initarg :base-delay :initform 2 :reader queue-base-delay)))

(defun make-delivery-queue (&key (max-attempts 5) (base-delay 2))
  (make-instance 'delivery-queue :max-attempts max-attempts :base-delay base-delay))

(defun enqueue-delivery (queue actor-id inbox-url body)
  (let ((job (make-delivery-job :actor-id actor-id
                                :inbox-url inbox-url
                                :body body
                                :attempts 0
                                :next-time (get-universal-time)
                                :last-error nil)))
    (bordeaux-threads:with-lock-held ((queue-lock queue))
      (setf (queue-jobs queue) (append (queue-jobs queue) (list job)))
      (bordeaux-threads:condition-notify (queue-cv queue)))
    job))

(defun queue-due-job (queue now)
  (bordeaux-threads:with-lock-held ((queue-lock queue))
    (let ((job (find-if (lambda (item) (<= (delivery-job-next-time item) now))
                        (queue-jobs queue))))
      (when job
        (setf (queue-jobs queue) (remove job (queue-jobs queue))))
      job)))

(defun queue-requeue-job (queue job)
  (bordeaux-threads:with-lock-held ((queue-lock queue))
    (setf (queue-jobs queue) (append (queue-jobs queue) (list job)))
    (bordeaux-threads:condition-notify (queue-cv queue))))

(defun delivery-backoff-seconds (queue attempts)
  (* (queue-base-delay queue) (expt 2 (max 0 (1- attempts)))))

(defun run-delivery-job (node job)
  (let ((actor (find-actor-in-memory (delivery-job-actor-id job))))
    (unless actor
      (fail 400 "Delivery actor ~A not found" (delivery-job-actor-id job)))
    (post-activity actor (json-decode (string-to-octets (delivery-job-body job)))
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
                  (store-record-dead-letter
                   (node-store node)
                   (list (cons "actor" (delivery-job-actor-id job))
                         (cons "inbox" (delivery-job-inbox-url job))
                         (cons "body" (delivery-job-body job))
                         (cons "attempts" (delivery-job-attempts job))
                         (cons "error" (delivery-job-last-error job)))
                   "delivery-max-attempts"))))
          (bordeaux-threads:with-lock-held ((queue-lock queue))
            (when (queue-running queue)
              (bordeaux-threads:condition-wait (queue-cv queue) (queue-lock queue)
                                               :timeout 1)))))))

(defun start-delivery-queue (node queue)
  (unless (queue-running queue)
    (setf (queue-running queue) t)
    (setf (queue-thread queue)
          (bordeaux-threads:make-thread
           (lambda () (delivery-worker-loop node queue))
           :name (format nil "delivery-queue-~A" (node-domain node)))))
  queue)

(defun stop-delivery-queue (queue)
  (when queue
    (setf (queue-running queue) nil)
    (bordeaux-threads:with-lock-held ((queue-lock queue))
      (bordeaux-threads:condition-notify (queue-cv queue)))
    (when (and (queue-thread queue)
               (bordeaux-threads:thread-alive-p (queue-thread queue)))
      (ignore-errors (bordeaux-threads:join-thread (queue-thread queue))))
    (setf (queue-thread queue) nil))
  queue)

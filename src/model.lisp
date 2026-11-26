(in-package #:activitypub-federation-commonlisp)

(defstruct node
  domain
  port
  name
  acceptor
  users
  posts
  lock
  store
  queue)

(defstruct user
  name
  id
  inbox
  public-key-pem
  private-key
  local
  followers)

(defstruct post
  id
  text
  creator
  local)

(defvar *nodes* (make-hash-table :test #'equal))

(defun make-node-state (domain name &key (store (make-memory-store)) queue
                                       (queue-workers 1))
  (let* ((node (make-node :domain domain
                          :port (parse-integer
                                 (subseq domain (1+ (position #\: domain))))
                          :name name
                          :users '()
                          :posts '()
                          :lock (bordeaux-threads:make-lock (format nil "~A-lock" name))
                          :store store
                          :queue nil)))
    (setf (gethash domain *nodes*) node)
    (when store
      (store-load-node store node))
    (unless (local-user node)
      (let* ((keypair (generate-keypair))
             (id (format nil "http://~A/~A" domain name))
             (inbox (format nil "http://~A/~A/inbox" domain name))
             (user (make-user :name name
                              :id id
                              :inbox inbox
                              :public-key-pem (getf keypair :public-pem)
                              :private-key (getf keypair :private)
                              :local t
                              :followers '())))
        (add-user node user)))
    (setf (node-queue node)
          (or queue
              (make-delivery-queue :workers queue-workers :store store)))
    (when store
      (store-persist-node store node))
    node))

(defun find-node (domain)
  (gethash domain *nodes*))

(defun local-user (node)
  (find-if #'user-local (node-users node)))

(defun find-user-by-id (node id)
  (find id (node-users node) :key #'user-id :test #'string=))

(defun find-user-by-name (node name)
  (find name (node-users node) :key #'user-name :test #'string=))

(defun add-user (node user)
  (bordeaux-threads:with-lock-held ((node-lock node))
    (unless (find-user-by-id node (user-id user))
      (push user (node-users node))))
  user)

(defun add-post (node post)
  (bordeaux-threads:with-lock-held ((node-lock node))
    (unless (find (post-id post) (node-posts node) :key #'post-id :test #'string=)
      (push post (node-posts node))))
  post)

(defun add-follower (node user follower-id)
  (bordeaux-threads:with-lock-held ((node-lock node))
    (unless (member follower-id (user-followers user) :test #'string=)
      (setf (user-followers user)
            (append (user-followers user) (list follower-id)))))
  user)

(defun find-actor-in-memory (id)
  (loop for node being the hash-values of *nodes*
        thereis (find-user-by-id node id)))

(defun make-remote-user (json)
  (let* ((id (jget json "id"))
         (public-key (jget json "publicKey"))
         (pem (jget public-key "publicKeyPem"))
         (name (or (jget json "preferredUsername")
                   (first (last (split-string id #\/))))))
    (unless (and id pem)
      (fail 400 "Actor JSON is missing id or publicKeyPem"))
    (make-user :name name
               :id id
               :inbox (jget json "inbox")
               :public-key-pem pem
               :private-key nil
               :local nil
               :followers '())))

(defpackage #:activitypub-federation-commonlisp
  (:nicknames #:apfcl)
  (:use #:cl)
  (:export #:main
           #:start-demo
           #:stop-demo
           #:run-scenario
           #:make-node-state
           #:node
           #:user
           #:post
           #:memory-store
           #:file-store
           #:sqlite-store
           #:make-memory-store
           #:make-file-store
           #:make-sqlite-store
           #:delivery-queue
           #:make-delivery-queue
           #:start-delivery-queue
           #:stop-delivery-queue
           #:store-list-dead-letters
           #:store-replay-dead-letter
           #:replay-dead-letter-to-queue))

(in-package #:activitypub-federation-commonlisp)

(define-condition federation-error (error)
  ((status :initarg :status :initform 400 :reader federation-error-status)
   (message :initarg :message :initform "Federation error" :reader federation-error-message))
  (:report (lambda (condition stream)
             (write-string (federation-error-message condition) stream))))

(defun fail (status control &rest arguments)
  (error 'federation-error
         :status status
         :message (apply #'format nil control arguments)))

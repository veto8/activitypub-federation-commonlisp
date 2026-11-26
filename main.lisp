(defvar cl-user::*apfcl-auto-start* t)
(defvar cl-user::*apfcl-keep-running* nil)
(defvar cl-user::*apfcl-data-dir* nil)

#+sbcl
(let ((args (rest sb-ext:*posix-argv*)))
  (setf cl-user::*apfcl-keep-running*
        (and (member "--keep-running" args :test #'string=) t))
  (let ((pos (position "--data-dir" args :test #'string=)))
    (when (and pos (< (1+ pos) (length args)))
      (setf cl-user::*apfcl-data-dir* (nth (1+ pos) args))))
  (dolist (arg args)
    (let ((prefix "--data-dir="))
      (when (and (>= (length arg) (length prefix))
                 (string= prefix arg :end2 (length prefix)))
        (setf cl-user::*apfcl-data-dir* (subseq arg (length prefix)))))))

(let ((setup (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname))))
  (cond ((find-package "QL") nil)
        ((probe-file setup) (load setup))
        (t (error "Quicklisp not found. Run task 1 in ask.sh."))))

(when (fboundp 'ql:register-local-projects)
  (ql:register-local-projects))

(let ((here (make-pathname :name nil :type nil :version nil
                           :defaults (or *load-truename* *default-pathname-defaults*))))
  (pushnew here asdf:*central-registry* :test #'equal))

(ql:quickload :activitypub-federation-commonlisp)

(when cl-user::*apfcl-auto-start*
  (activitypub-federation-commonlisp:main
   :keep-running cl-user::*apfcl-keep-running*
   :data-dir cl-user::*apfcl-data-dir*))

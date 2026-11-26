(defvar cl-user::*apfcl-auto-start* t)
(defvar cl-user::*apfcl-keep-running* nil)

#+sbcl
(setf cl-user::*apfcl-keep-running*
      (and (member "--keep-running" (rest sb-ext:*posix-argv*) :test #'string=) t))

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
   :keep-running cl-user::*apfcl-keep-running*))

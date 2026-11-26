(defsystem "activitypub-federation-commonlisp"
  :version "0.1.0"
  :description "A Common Lisp port of the local_federation ActivityPub demo"
  :license "AGPL-3.0"
  :depends-on ("hunchentoot" "dexador" "quri" "cl-json" "cl-base64"
               "ironclad" "local-time" "babel" "bordeaux-threads" "sqlite")
  :components
  ((:module "src"
            :components
            ((:file "package")
             (:file "util" :depends-on ("package"))
             (:file "crypto" :depends-on ("package" "util"))
             (:file "model" :depends-on ("package" "util" "crypto"))
             (:file "storage" :depends-on ("package" "util" "model"))
             (:file "queue" :depends-on ("package" "util" "model" "storage"))
             (:file "federation" :depends-on ("package" "util" "crypto" "model" "storage" "queue"))
             (:file "server" :depends-on ("package" "util" "model" "federation"))
             (:file "demo" :depends-on ("package" "util" "model" "storage" "queue" "federation" "server"))))))

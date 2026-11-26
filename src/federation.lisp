(in-package #:activitypub-federation-commonlisp)

(defparameter +activity-context+
  (vector "https://www.w3.org/ns/activitystreams"
          "https://w3id.org/security/v1"))

(defparameter +activity-content-type+ "application/activity+json")
(defparameter +webfinger-content-type+ "application/jrd+json")
(defparameter +public-uri+ "https://www.w3.org/ns/activitystreams#Public")

(defun new-object-id (node)
  (format nil "http://~A/objects/~A" (node-domain node) (random-id)))

(defun actor-json (node user)
  (declare (ignore node))
  (list (cons "@context" +activity-context+)
        (cons "type" "Person")
        (cons "id" (user-id user))
        (cons "preferredUsername" (user-name user))
        (cons "inbox" (user-inbox user))
        (cons "publicKey"
              (list (cons "id" (concatenate 'string (user-id user) "#main-key"))
                    (cons "owner" (user-id user))
                    (cons "publicKeyPem" (user-public-key-pem user))))))

(defun webfinger-json (node resource user)
  (declare (ignore node))
  (list (cons "subject" resource)
        (cons "links"
              (vector
               (list (cons "rel" "http://webfinger.net/rel/profile-page")
                     (cons "type" "text/html")
                     (cons "href" (user-id user)))
               (list (cons "rel" "self")
                     (cons "type" +activity-content-type+)
                     (cons "href" (user-id user)))))))

(defun fetch-json (url accept)
  (handler-case
      (multiple-value-bind (body status headers final-uri)
          (dex:get url
                   :headers (list (cons "Accept" accept))
                   :force-binary t
                   :max-redirects 0)
        (declare (ignore headers final-uri))
        (values (json-decode body) status nil))
    (error (condition) (values nil 0 condition))))

(defun fetch-actor-by-url (url)
  (multiple-value-bind (json status condition)
      (fetch-json url +activity-content-type+)
    (unless (and json (= status 200))
      (fail 400 "Could not fetch actor ~A: ~A" url (or condition status)))
    (make-remote-user json)))

(defun find-or-fetch-actor (id)
  (or (find-actor-in-memory id) (fetch-actor-by-url id)))

(defun webfinger-resolve-actor (node identifier)
  (let ((at (position #\@ identifier)))
    (unless at
      (fail 400 "Invalid WebFinger identifier ~A" identifier))
    (let* ((domain (subseq identifier (1+ at)))
           (resource (concatenate 'string "acct:" identifier))
           (url (format nil "http://~A/.well-known/webfinger?resource=~A"
                        domain (quri:url-encode resource))))
      (multiple-value-bind (json status condition)
          (fetch-json url +webfinger-content-type+)
        (unless (and json (= status 200))
          (fail 400 "Could not resolve ~A: ~A" identifier (or condition status)))
        (let ((href
                (loop for link in (json-items (jget json "links"))
                      for kind = (jget link "type")
                      when (and (string= (or (jget link "rel") "") "self")
                                kind
                                (string-starts-with-p kind "application/"))
                        return (jget link "href"))))
          (unless href
            (fail 400 "WebFinger response for ~A has no ActivityPub link" identifier))
          (let ((actor (fetch-actor-by-url href)))
            (add-user node actor)
            actor))))))

(defun follow (node actor identifier)
  (let ((target (webfinger-resolve-actor node identifier)))
    (post-activity actor (build-follow node actor target) (user-inbox target) :node node)))

(defun build-follow (node actor target)
  (list (cons "@context" +activity-context+)
        (cons "type" "Follow")
        (cons "id" (new-object-id node))
        (cons "actor" (user-id actor))
        (cons "object" (user-id target))))

(defun build-accept (node actor follow)
  (list (cons "@context" +activity-context+)
        (cons "type" "Accept")
        (cons "id" (new-object-id node))
        (cons "actor" (user-id actor))
        (cons "object" (remove-json-key follow "@context"))))

(defun note-json (node creator post)
  (let ((followers-url (concatenate 'string (user-id creator) "/followers")))
    (list (cons "type" "Note")
          (cons "id" (post-id post))
          (cons "attributedTo" (user-id creator))
          (cons "to" (vector +public-uri+ followers-url))
          (cons "content" (post-text post)))))

(defun build-create (node actor note)
  (list (cons "@context" +activity-context+)
        (cons "type" "Create")
        (cons "id" (new-object-id node))
        (cons "actor" (user-id actor))
        (cons "to" (jget note "to"))
        (cons "object" note)))

(defun new-post (node creator text)
  (let ((post (make-post :id (new-object-id node)
                         :text text
                         :creator (user-id creator)
                         :local t)))
    (add-post node post)
    post))

(defun send-post (node creator post)
  (let* ((note (note-json node creator post))
         (activity (build-create node creator note)))
    (dolist (follower-id (user-followers creator))
      (let ((follower (find-or-fetch-actor follower-id)))
        (unless (user-inbox follower)
          (fail 400 "Follower ~A has no inbox" follower-id))
        (post-activity creator activity (user-inbox follower) :node node)))))

(defun signature-parameters (header)
  (let ((result '()))
    (dolist (part (split-string header #\,))
      (let* ((piece (trim-string part))
             (separator (position #\= piece)))
        (when separator
          (let ((key (string-downcase (trim-string (subseq piece 0 separator))))
                (value (trim-string (subseq piece (1+ separator)))))
            (when (and (> (length value) 1)
                       (char= (char value 0) #\")
                       (char= (char value (1- (length value))) #\"))
              (setf value (subseq value 1 (1- (length value)))))
            (push (cons key value) result)))))
    (nreverse result)))

(defun header-value (headers name)
  (let ((pair (or (assoc name headers :test #'string-equal)
                  (assoc (string-downcase name) headers :test #'string-equal))))
    (and pair (cdr pair))))

(defun signed-header-names (value)
  (remove "" (mapcar #'string-downcase (split-string (or value "") #\Space))
          :test #'string=))

(defun build-signing-string (headers method path names)
  (with-output-to-string (out)
    (loop for name in names
          for first = t then nil
          do (unless first (write-char #\Newline out))
             (if (string= name "(request-target)")
                 (format out "(request-target): ~A ~A" (string-downcase method) path)
                 (let ((value (header-value headers name)))
                   (unless value
                     (fail 400 "Missing signed header ~A" name))
                   (format out "~A: ~A" name value))))))

(defun post-activity-now (actor activity inbox-url)
  (let* ((body (json-encode activity))
         (octets (string-to-octets body))
         (digest (concatenate 'string "SHA-256=" (sha256-base64 octets)))
         (date (http-date))
         (host (url-host inbox-url))
         (path (url-path inbox-url))
         (names '("(request-target)" "host" "digest" "date"))
         (signing-string (build-signing-string
                          (list (cons "host" host)
                                (cons "digest" digest)
                                (cons "date" date))
                          "post" path names))
         (signature (base64-encode
                     (rsa-sign-string signing-string (user-private-key actor))))
         (signature-header
           (format nil "keyId=\"~A#main-key\",algorithm=\"hs2019\",headers=\"~A\",signature=\"~A\""
                   (user-id actor)
                   (with-output-to-string (out)
                     (loop for name in names
                           for first = t then nil
                           do (unless first (write-char #\Space out))
                              (write-string name out)))
                   signature)))
    (handler-case
        (multiple-value-bind (response status headers final-uri)
            (dex:post inbox-url
                      :content octets
                      :headers (list (cons "Content-Type" +activity-content-type+)
                                     (cons "Host" host)
                                     (cons "Digest" digest)
                                     (cons "Date" date)
                                     (cons "Signature" signature-header))
                      :force-binary t)
          (declare (ignore response headers final-uri))
          (unless (<= 200 status 299)
            (fail 400 "Inbox POST to ~A returned ~A" inbox-url status))
          (let* ((domain (url-host (user-id actor)))
                 (node (find-node domain)))
            (when (and node (node-store node))
              (store-save-activity (node-store node) "outbox" activity)
              (store-persist-node (node-store node) node)))
          status)
      (federation-error (condition) (error condition))
      (error (condition)
        (fail 400 "Inbox POST to ~A failed: ~A" inbox-url condition)))))

(defun post-activity (actor activity inbox-url &key node (async nil))
  (let ((queue (and node (node-queue node))))
    (if (and async queue (queue-running queue))
        (progn
          (enqueue-delivery queue (user-id actor) inbox-url (json-encode activity))
          :queued)
        (post-activity-now actor activity inbox-url))))

(defun verify-request-signature (headers method path body)
  (let ((digest (header-value headers "digest")))
    (unless (and digest (digest-matches-p digest body))
      (fail 400 "Request body digest is missing or invalid")))
  (let* ((header (header-value headers "signature"))
         (parameters (if header (signature-parameters header) '()))
         (key-id (cdr (assoc "keyid" parameters :test #'string=)))
         (encoded-signature (cdr (assoc "signature" parameters :test #'string=)))
         (names (signed-header-names (cdr (assoc "headers" parameters
                                                 :test #'string=)))))
    (unless (and key-id encoded-signature (member "(request-target)" names :test #'string=))
      (fail 401 "Request has no usable HTTP signature"))
    (let* ((fragment (position #\# key-id))
           (actor-id (if fragment (subseq key-id 0 fragment) key-id))
           (actor (find-or-fetch-actor actor-id))
           (public-key (read-public-key (user-public-key-pem actor)))
           (signing-string (build-signing-string headers method path names)))
      (unless (rsa-verify-string signing-string public-key (base64-decode encoded-signature))
        (fail 401 "HTTP signature verification failed for ~A" actor-id))
      actor-id)))

(defun handle-follow (node activity signing-actor)
  (let ((local (local-user node))
        (target (jget activity "object")))
    (unless (and local (string= target (user-id local)))
      (fail 400 "Follow object is not a local user"))
    (add-follower node local signing-actor)
    (let ((follower (find-or-fetch-actor signing-actor)))
      (unless (user-inbox follower)
        (fail 400 "Follower ~A has no inbox" signing-actor))
      (post-activity local (build-accept node local activity) (user-inbox follower) :node node)
      (store-persist-node (node-store node) node))))

(defun handle-create (node activity signing-actor)
  (let* ((note (jget activity "object"))
         (creator (and note (jget note "attributedTo")))
         (id (and note (jget note "id")))
         (text (and note (jget note "content"))))
    (unless (and creator id text (string= creator signing-actor))
      (fail 400 "Create activity has an invalid Note object"))
    (add-post node (make-post :id id
                              :text text
                              :creator creator
                              :local nil))))

(defun handle-accept (node activity signing-actor)
  (declare (ignore node activity))
  (format t "  Accept received from ~A~%" signing-actor))

(defun handle-activity (node activity signing-actor)
  (let ((type (jget activity "type")))
    (cond ((string= type "Follow") (handle-follow node activity signing-actor))
          ((string= type "Accept") (handle-accept node activity signing-actor))
          ((string= type "Create") (handle-create node activity signing-actor))
          (t (fail 400 "Unsupported activity type ~A" type)))))

(defun receive-activity (node headers path body)
  (let ((signing-actor (verify-request-signature headers "post" path body)))
    (let* ((activity (json-decode body))
           (id (jget activity "id")))
      (unless (string= (jget activity "actor") signing-actor)
        (fail 401 "Activity actor does not match the HTTP signature"))
      (when (and id (node-store node) (store-seen-p (node-store node) id))
        (return-from receive-activity :duplicate))
      (handle-activity node activity signing-actor)
      (when (and id (node-store node))
        (store-mark-seen (node-store node) id)
        (store-save-activity (node-store node) "inbox" activity))
      (store-persist-node (node-store node) node)
      activity)))

(in-package #:activitypub-federation-commonlisp)

(defun string-to-octets (string)
  (babel:string-to-octets string :encoding :utf-8))

(defun octets-to-string (octets)
  (babel:octets-to-string octets :encoding :utf-8))

(defun base64-encode (octets)
  (cl-base64:usb8-array-to-base64-string octets))

(defun base64-decode (string)
  (cl-base64:base64-string-to-usb8-array string))

(defun sha256-octets (octets)
  (ironclad:digest-sequence :sha256 octets))

(defun sha256-base64 (octets)
  (base64-encode (sha256-octets octets)))

(defun json-object-p (value)
  (and (consp value)
       (consp (car value))
       (stringp (caar value))))

(defun json-write-string (string stream)
  (write-char #\" stream)
  (loop for char across string do
    (case char
      (#\" (write-string "\\\"" stream))
      (#\\ (write-string "\\\\" stream))
      (#\Newline (write-string "\\n" stream))
      (#\Return (write-string "\\r" stream))
      (#\Tab (write-string "\\t" stream))
      (otherwise
       (if (< (char-code char) 32)
           (format stream "\\u~4,'0X" (char-code char))
           (write-char char stream)))))
  (write-char #\" stream))

(defun json-write-value (value stream)
  (cond
    ((null value) (write-string "null" stream))
    ((eq value t) (write-string "true" stream))
    ((stringp value) (json-write-string value stream))
    ((integerp value) (format stream "~D" value))
    ((realp value) (format stream "~F" value))
    ((vectorp value)
     (write-char #\[ stream)
     (loop for item across value
           for first = t then nil
           do (unless first (write-char #\, stream))
              (json-write-value item stream))
     (write-char #\] stream))
    ((json-object-p value)
     (write-char #\{ stream)
     (loop for pair in value
           for first = t then nil
           do (unless first (write-char #\, stream))
              (json-write-string (car pair) stream)
              (write-char #\: stream)
              (json-write-value (cdr pair) stream))
     (write-char #\} stream))
    ((listp value)
     (write-char #\[ stream)
     (loop for item in value
           for first = t then nil
           do (unless first (write-char #\, stream))
              (json-write-value item stream))
     (write-char #\] stream))
    (t (error "Cannot encode JSON value: ~S" value))))

(defun json-encode (object)
  (with-output-to-string (stream)
    (json-write-value object stream)))

(defun json-decode (octets)
  (let ((json:*json-identifier-name-to-lisp* #'identity)
        (json:*identifier-name-to-key* #'identity)
        (json:*json-symbols-package* nil))
    (json:decode-json-from-string (octets-to-string octets))))

(defun jget (object key &optional default)
  (if (consp object)
      (let ((pair (assoc key object :test #'string=)))
        (if pair (cdr pair) default))
      default))

(defun json-items (value)
  (cond ((vectorp value) (coerce value 'list))
        ((listp value) value)
        (t nil)))

(defun split-string (string separator)
  (let ((parts '())
        (start 0))
    (loop
      (let ((position (position separator string :start start)))
        (push (subseq string start (or position (length string))) parts)
        (unless position (return))
        (setf start (1+ position))))
    (nreverse parts)))

(defun trim-string (string)
  (string-trim '(#\Space #\Tab #\Return #\Newline) string))

(defun string-ends-with-p (string suffix)
  (let ((start (- (length string) (length suffix))))
    (and (not (minusp start))
         (string= string suffix :start1 start))))

(defun string-starts-with-p (string prefix)
  (let ((prefix-length (length prefix)))
    (and (>= (length string) prefix-length)
         (string= string prefix :end1 prefix-length :end2 prefix-length))))

(defun remove-json-key (object key)
  (remove key object :key #'car :test #'string=))

(defun random-id ()
  (ironclad:byte-array-to-hex-string (ironclad:random-data 6)))

(defun http-date ()
  (let* ((stamp (local-time:format-rfc1123-timestring
                 nil (local-time:now)
                 :timezone local-time:+utc-zone+))
         (base (if (string-ends-with-p stamp "+0000")
                   (subseq stamp 0 (- (length stamp) 5))
                   stamp)))
    (concatenate 'string base "GMT")))

(defun url-path (url)
  (let ((path (quri:uri-path (quri:uri url))))
    (if (or (null path) (zerop (length path))) "/" path)))

(defun url-host (url)
  (let* ((uri (quri:uri url))
         (host (quri:uri-host uri))
         (port (quri:uri-port uri)))
    (if port (format nil "~A:~A" host port) host)))

(defun url-domain (url)
  (quri:uri-domain (quri:uri url)))

(defun decode-query (uri)
  (let* ((query-start (position #\? uri))
         (query (and query-start (subseq uri (1+ query-start)))))
    (if query (quri:url-decode-params query) '())))

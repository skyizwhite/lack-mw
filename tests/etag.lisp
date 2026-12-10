(defpackage #:lack-mw-test/etag
  (:use #:cl
        #:rove)
  (:import-from #:lack)
  (:import-from #:ironclad)
  (:import-from #:lack/test
                #:testing-app
                #:request
                #:generate-env)
  (:import-from #:lack-mw/utils
                #:with-mw-args)
  (:import-from #:lack-mw/etag
                #:*etag-middleware*
                #:+retained-304-headers+))
(in-package #:lack-mw-test/etag)

(defun text-app (text &rest headers)
  (lambda (env)
    (declare (ignore env))
    `(200 (:content-type "text/plain" ,@headers) (,text))))

(defun body-app (body &key (status 200) headers)
  (lambda (env)
    (declare (ignore env))
    (list status headers body)))

(defun octets (&rest bytes)
  (make-array (length bytes) :element-type '(unsigned-byte 8) :initial-contents bytes))

(defun etag-of (app &rest args)
  (testing-app app
    (multiple-value-bind (body status headers) (apply #'request "/" args)
      (declare (ignore body status))
      (gethash "etag" headers))))

(defun patterned-body (length)
  (let ((body (make-array length :element-type '(unsigned-byte 8))))
    (dotimes (i length body)
      (setf (aref body i) (mod i 256)))))

(deftest etag
  (testing "returns an etag header"
    (ok (string= (etag-of (lack:builder *etag-middleware* (text-app "Lisp is cool")))
                 "\"7c7561e91907712f4c45a460bdba4fa6229f2013\""))
    (ok (string= (etag-of (lack:builder *etag-middleware* (text-app "{\"message\":\"Lisp is cool\"}")))
                 "\"0f689c10acc8465f6e198fc788e222861ceeaafa\"")))

  (testing "another algorithm"
    (let ((mw (with-mw-args *etag-middleware*
                :generate-digest (lambda (body)
                                   (ironclad:byte-array-to-hex-string
                                    (ironclad:digest-sequence :sha256 body))))))
      (ok (string= (etag-of (lack:builder mw (text-app "Lisp is cool")))
                   "\"2cb59c577f9602e56c7364893a82de294fd68fd07af4cfcda3bb535c5fdb606c\""))
      (ok (string= (etag-of (lack:builder mw (text-app "{\"message\":\"Lisp is cool\"}")))
                   "\"b232c8c2a1069be32f7012a4a07540020e80a6eb1653503d42302e1c7a7c9769\""))))

  (testing "binary bodies"
    (ok (string= (etag-of (lack:builder *etag-middleware* (body-app (octets 0))))
                 "\"5ba93c9db0cff93f52b521d7420e43f6eda2784f\""))
    (ok (string/= (etag-of (lack:builder *etag-middleware* (body-app (octets 0))))
                  (etag-of (lack:builder *etag-middleware* (body-app (octets 0 0))))))
    (ok (string/= (etag-of (lack:builder *etag-middleware* (body-app (octets 1 2 3))))
                  (etag-of (lack:builder *etag-middleware* (body-app (octets 1 2 3 4))))))
    (ok (string= (etag-of (lack:builder *etag-middleware* (body-app (patterned-body (* 256 1024)))))
                 "\"37ef77696fc255bf53b4cdd014b223676f2dc8bb\"")))

  (testing "same etag regardless of body chunks"
    (ok (string= (getf (second (funcall (lack:builder *etag-middleware* (body-app '("Lisp " "is " "cool")))
                                        (generate-env "/")))
                       :etag)
                 "\"7c7561e91907712f4c45a460bdba4fa6229f2013\""))
    (ok (string= (etag-of (lack:builder *etag-middleware* (body-app (patterned-body 1000000))))
                 "\"550563e0460b33a3540278a8446a70bb96eb5172\"")))

  (testing "pathname body"
    (let ((path (uiop:tmpize-pathname (uiop:merge-pathnames* "lack-mw-etag" (uiop:temporary-directory)))))
      (unwind-protect
           (progn
             (with-open-file (out path :direction :output :if-exists :supersede)
               (write-string "Lisp is cool" out))
             (ok (string= (etag-of (lack:builder *etag-middleware* (body-app path)))
                          "\"7c7561e91907712f4c45a460bdba4fa6229f2013\"")))
        (uiop:delete-file-if-exists path))))

  (testing "no etag for an empty body or an error"
    (ok (null (etag-of (lack:builder *etag-middleware* (body-app '())))))
    (ok (null (etag-of (lack:builder *etag-middleware* (body-app '() :status 500))))))

  (testing "no etag without a digest function"
    (ok (null (etag-of (lack:builder (with-mw-args *etag-middleware* :generate-digest nil)
                                     (text-app "Lisp is cool"))))))

  (testing "weak"
    (ok (string= (etag-of (lack:builder (with-mw-args *etag-middleware* :weak t) (text-app "Lisp is cool")))
                 "W/\"7c7561e91907712f4c45a460bdba4fa6229f2013\"")))

  (testing "conditional GETs"
    (testing-app (lack:builder
                  *etag-middleware*
                  (text-app "Lisp is great"
                            :cache-control "public, max-age=120"
                            :date "Mon, Feb 27 2023 12:08:36 GMT"
                            :expires "Mon, Feb 27 2023 12:10:36 GMT"
                            :server "Upstream 1.2"
                            :vary "Accept-Language"))
      (let ((etag (multiple-value-bind (body status headers) (request "/")
                    (declare (ignore body))
                    (ok (eql status 200))
                    (gethash "etag" headers))))
        (ok etag)
        (ok (eql (nth-value 1 (request "/" :headers '(("if-none-match" . "\"not the right etag\""))))
                 200))
        (multiple-value-bind (body status headers)
            (request "/" :headers `(("if-none-match" . ,etag)))
          (ok (eql status 304))
          (ok (string= body ""))
          (ok (string= (gethash "etag" headers) etag))
          (ok (string= (gethash "cache-control" headers) "public, max-age=120"))
          (ok (string= (gethash "date" headers) "Mon, Feb 27 2023 12:08:36 GMT"))
          (ok (string= (gethash "expires" headers) "Mon, Feb 27 2023 12:10:36 GMT"))
          (ok (string= (gethash "vary" headers) "Accept-Language"))
          (ok (null (gethash "server" headers)))
          (ok (null (gethash "content-type" headers))))
        (ok (eql (nth-value 1 (request "/" :headers `(("if-none-match" . ,(format nil "\"mismatch 1\", ~a, \"mismatch 2\"" etag)))))
                 304))
        (ok (eql (nth-value 1 (request "/" :headers `(("if-none-match" . ,(format nil "\"mismatch 1\", ~a , \"mismatch 2\"" etag)))))
                 304))
        (ok (eql (nth-value 1 (request "/" :headers '(("if-none-match" . "*"))))
                 304))
        (ok (eql (nth-value 1 (request "/" :headers `(("if-none-match" . ,(format nil "W/~a" etag)))))
                 304))
        (ok (eql (nth-value 1 (request "/" :method :head :headers `(("if-none-match" . ,etag))))
                 304))
        (ok (eql (nth-value 1 (request "/" :method :query :headers `(("if-none-match" . ,etag))))
                 304)))))

  (testing "no 304 on unsafe methods or error responses"
    (testing-app (lack:builder
                  *etag-middleware*
                  (lambda (env)
                    (if (eq (getf env :request-method) :put)
                        '(201 (:etag "\"etag-123\"") ("created"))
                        '(404 (:etag "\"etag-123\"") ("not found")))))
      (dolist (inm '("*" "\"etag-123\""))
        (multiple-value-bind (body status)
            (request "/" :method :put :headers `(("if-none-match" . ,inm)))
          (ok (eql status 201))
          (ok (string= body "created")))
        (ok (eql (nth-value 1 (request "/" :headers `(("if-none-match" . ,inm)))) 404)))))

  (testing "no duplicate etag values"
    (testing-app (lack:builder *etag-middleware* *etag-middleware* (text-app "Lisp is cool"))
      (ok (string= (gethash "etag" (nth-value 2 (request "/")))
                   "\"7c7561e91907712f4c45a460bdba4fa6229f2013\""))))

  (testing "does not override an upstream etag"
    (ok (string= (etag-of (lack:builder *etag-middleware* (text-app "x" :etag "\"f-0194-d\"")))
                 "\"f-0194-d\"")))

  (testing "retains the default and the specified headers"
    (testing-app (lack:builder
                  (with-mw-args *etag-middleware* :retained-headers (cons "x-message-retain" +retained-304-headers+))
                  (text-app "Lisp is cool"
                            :cache-control "public, max-age=120"
                            :x-message-retain "Hello!"
                            :x-message "Hello!"))
      (multiple-value-bind (body status headers)
          (request "/" :headers '(("if-none-match" . "\"7c7561e91907712f4c45a460bdba4fa6229f2013\"")))
        (declare (ignore body))
        (ok (eql status 304))
        (ok (string= (gethash "etag" headers) "\"7c7561e91907712f4c45a460bdba4fa6229f2013\""))
        (ok (string= (gethash "cache-control" headers) "public, max-age=120"))
        (ok (string= (gethash "x-message-retain" headers) "Hello!"))
        (ok (null (gethash "x-message" headers))))))

  (testing "delayed responses"
    (let ((app (funcall *etag-middleware*
                        (lambda (env)
                          (declare (ignore env))
                          (lambda (responder)
                            (funcall responder '(200 (:content-type "text/plain") ("Lisp is cool"))))))))
      (let (res)
        (funcall (funcall app (generate-env "/")) (lambda (r) (setf res r)))
        (ok (string= (getf (second res) :etag) "\"7c7561e91907712f4c45a460bdba4fa6229f2013\"")))
      (let (res)
        (funcall (funcall app (generate-env "/" :headers '(("if-none-match" . "*"))))
                 (lambda (r) (setf res r)))
        (ok (eql (first res) 304)))))

  (testing "streaming responses pass through"
    (let* ((app (funcall *etag-middleware*
                         (lambda (env)
                           (declare (ignore env))
                           (lambda (responder)
                             (funcall responder '(200 (:content-type "text/plain")))))))
           res)
      (funcall (funcall app (generate-env "/" :headers '(("if-none-match" . "*"))))
               (lambda (r) (setf res r)))
      (ok (equal res '(200 (:content-type "text/plain")))))))

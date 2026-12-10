(defpackage #:lack-mw-test/trailing-slash
  (:use #:cl
        #:rove)
  (:import-from #:lack)
  (:import-from #:lack/test
                #:testing-app
                #:request)
  (:import-from #:ningle)
  (:import-from #:lack-mw/trailing-slash
                #:*trim-trailing-slash-middleware*
                #:*append-trailing-slash-middleware*))
(in-package #:lack-mw-test/trailing-slash)

(defparameter *app-without-trailing-slash*
  (lack:builder
   *trim-trailing-slash-middleware*
   (let ((raw-app (make-instance 'ningle:app)))
     (setf (ningle:route raw-app "/") "ok")
     (setf (ningle:route raw-app "/without/trailing/slash") "ok")
     raw-app)))

(defparameter *app-with-trailing-slash*
  (lack:builder
   *append-trailing-slash-middleware*
   (let ((raw-app (make-instance 'ningle:app)))
     (setf (ningle:route raw-app "/") "ok")
     (setf (ningle:route raw-app "/something.file") "ok")
     (setf (ningle:route raw-app "/with/trailing/slash/") "ok")
     raw-app)))

(deftest trailing-slash
  (testing "trim"
    (testing-app *app-without-trailing-slash*
      (multiple-value-bind (body status headers)
          (request "/")
        (declare (ignore headers))
        (ok (string= body "ok"))
        (ok (eql status 200)))
      
      (multiple-value-bind (body status headers)
          (request "/without/trailing/slash")
        (declare (ignore headers))
        (ok (string= body "ok"))
        (ok (eql status 200)))
      
      (multiple-value-bind (body status headers)
          (request "/without/trailing/slash/" :max-redirects 0)
        (ok (string= body ""))
        (ok (eql status 301))
        (ok (string= (gethash "location" headers)
                     "/without/trailing/slash")))
      
      (multiple-value-bind (body status headers)
          (request "/without/trailing/slash/?param=foo" :max-redirects 0)
        (ok (string= body ""))
        (ok (eql status 301))
        (ok (string= (gethash "location" headers)
                     "/without/trailing/slash?param=foo")))))
  
  (testing "append"
    (testing-app *app-with-trailing-slash*
      (multiple-value-bind (body status headers)
          (request "/")
        (declare (ignore headers))        
        (ok (string= body "ok"))
        (ok (eql status 200)))
      
      (multiple-value-bind (body status headers)
          (request "/something.file")
        (declare (ignore headers))
        (ok (string= body "ok"))
        (ok (eql status 200)))

      (multiple-value-bind (body status headers)
          (request "/with/trailing/slash/")
        (declare (ignore headers))
        (ok (string= body "ok"))
        (ok (eql status 200)))
      
      (multiple-value-bind (body status headers)
          (request "/with/trailing/slash" :max-redirects 0)
        (ok (string= body ""))
        (ok (eql status 301))
        (ok (string= (gethash "location" headers)
                     "/with/trailing/slash/")))

      (multiple-value-bind (body status headers)
          (request "/with/trailing/slash?param=foo" :max-redirects 0)
        (ok (string= body ""))
        (ok (eql status 301))
        (ok (string= (gethash "location" headers)
                     "/with/trailing/slash/?param=foo"))))))

(defun not-found-app (env)
  (declare (ignore env))
  '(404 () ("not found")))

(defun redirect-location (mw request-uri)
  (let ((response (funcall (funcall mw #'not-found-app)
                           (list :request-method :get
                                 :request-uri request-uri
                                 :query-string (let ((query-start (position #\? request-uri)))
                                                 (and query-start
                                                      (subseq request-uri (1+ query-start))))))))
    (and (eql (first response) 301)
         (getf (second response) :location))))

(deftest trailing-slash-open-redirect
  (testing "trim"
    (ok (null (redirect-location *trim-trailing-slash-middleware* "//evil.example/x/")))
    (ok (null (redirect-location *trim-trailing-slash-middleware* "/\\evil.example/x/")))
    (ok (null (redirect-location *trim-trailing-slash-middleware*
                                 (format nil "/~C/evil.example/x/" #\Tab))))
    (ok (null (redirect-location *trim-trailing-slash-middleware*
                                 (format nil "/~C~C\\evil.example/x/" #\Return #\Linefeed))))
    (ok (null (redirect-location *trim-trailing-slash-middleware* "//")))
    (ok (null (redirect-location *trim-trailing-slash-middleware* "//?a=1")))
    (ok (string= (redirect-location *trim-trailing-slash-middleware* "/a%3Fb/?q=1")
                 "/a%3Fb?q=1")))

  (testing "append"
    (ok (null (redirect-location *append-trailing-slash-middleware* "//evil.example/x")))
    (ok (null (redirect-location *append-trailing-slash-middleware* "/\\evil.example/x")))
    (ok (null (redirect-location *append-trailing-slash-middleware*
                                 (format nil "/~C/evil.example/x" #\Tab))))
    (ok (null (redirect-location *append-trailing-slash-middleware*
                                 (format nil "/~C~C\\evil.example/x" #\Return #\Linefeed))))
    (ok (null (redirect-location *append-trailing-slash-middleware*
                                 (format nil "/~C" #\Tab))))
    (ok (string= (redirect-location *append-trailing-slash-middleware* "/a%3Fb?q=1")
                 "/a%3Fb/?q=1"))))

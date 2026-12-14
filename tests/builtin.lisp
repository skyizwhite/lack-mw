(defpackage #:lack-mw-test/builtin
  (:use #:cl
        #:rove)
  (:import-from #:lack)
  (:import-from #:lack/test
                #:testing-app
                #:request)
  (:import-from #:lack-mw/builtin
                #:basic-auth-middleware
                #:session-csrf-middleware
                #:mount-middleware
                #:session-middleware
                #:make-memory-store
                #:make-cookie-state))
(in-package #:lack-mw-test/builtin)

(defun text-app (text)
  (lambda (env)
    (declare (ignore env))
    `(200 (:content-type "text/plain") (,text))))

(deftest builtin
  (testing "Lack middlewares are defined"
    (dolist (name '("accesslog-middleware" "basic-auth-middleware" "backtrace-middleware"
                    "session-csrf-middleware" "mount-middleware" "session-middleware"
                    "static-middleware"))
      (dolist (package '(#:lack-mw/builtin #:lack-mw))
        (multiple-value-bind (symbol status)
            (find-symbol (string-upcase name) package)
          (ok (and (eq status :external) (fboundp symbol))
              (format nil "~A in ~A" name package))))))

  (testing "basic-auth"
    (testing-app (lack:builder
                  (basic-auth-middleware
                   :authenticator (lambda (user pass) (and (string= user "u") (string= pass "p"))))
                  (text-app "ok"))
      (multiple-value-bind (body status) (request "/")
        (declare (ignore body))
        (ok (eql status 401)))
      (multiple-value-bind (body status)
          (request "/" :headers '(("authorization" . "Basic dTpw")))
        (ok (eql status 200))
        (ok (string= body "ok")))))

  (testing "mount"
    (testing-app (lack:builder
                  (mount-middleware "/api" (text-app "api"))
                  (text-app "root"))
      (ok (string= (request "/api/x") "api"))
      (ok (string= (request "/x") "root"))))


  (testing "session and session-csrf"
    (testing-app (lack:builder
                  (session-middleware
                   :store (make-memory-store)
                   :state (make-cookie-state))
                  (session-csrf-middleware)
                  (text-app "ok"))
      (ok (eql (nth-value 1 (request "/")) 200))
      (ok (eql (nth-value 1 (request "/" :method :post :content "a=b")) 400)))))

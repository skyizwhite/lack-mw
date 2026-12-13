(defpackage #:lack-mw-test/combine
  (:use #:cl
        #:rove)
  (:import-from #:lack)
  (:import-from #:lack/test
                #:generate-env)
  (:import-from #:lack-mw/combine
                #:mw-some
                #:mw-every
                #:mw-only
                #:mw-except
                #:mw-condition
                #:unmet-condition))
(in-package #:lack-mw-test/combine)

(defparameter *app*
  (lambda (env)
    `(200 (:content-type "text/plain") (,(format nil "Hello ~a" (getf env :path-info))))))

(defvar *calls* nil)

(defun pass-through (name)
  "Middleware that records NAME and calls the app."
  (lambda (app)
    (lambda (env)
      (push name *calls*)
      (funcall app env))))

(defun failing-mw (name)
  "Middleware that records NAME and signals an error."
  (lambda (app)
    (declare (ignore app))
    (lambda (env)
      (declare (ignore env))
      (push name *calls*)
      (error "Error ~a" name))))

(defun rejecting (name &optional (status 401))
  "Middleware that records NAME and responds without calling the app."
  (lambda (app)
    (declare (ignore app))
    (lambda (env)
      (declare (ignore env))
      (push name *calls*)
      `(,status () (,(format nil "rejected by ~a" name))))))

(defun run-mw (mw &optional (path "/"))
  (setf *calls* nil)
  (funcall (funcall mw *app*) (generate-env path)))

(defun body (res) (first (third res)))

(defun error-message (thunk)
  (handler-case (progn (funcall thunk) nil)
    (error (e) (princ-to-string e))))

(deftest mw-some-test
  (testing "calls only the first middleware"
    (let ((res (run-mw (mw-some (pass-through :m1) (pass-through :m2)))))
      (ok (equal *calls* '(:m1)))
      (ok (equal (body res) "Hello /"))))
  (testing "tries the next middleware when the first one signals"
    (let ((res (run-mw (mw-some (failing-mw :m1) (pass-through :m2)))))
      (ok (equal *calls* '(:m2 :m1)))
      (ok (equal (body res) "Hello /"))))
  (testing "tries the next middleware when a condition is false"
    (let ((res (run-mw (mw-some (mw-condition (constantly nil)) (pass-through :m2)))))
      (ok (equal *calls* '(:m2)))
      (ok (equal (body res) "Hello /"))))
  (testing "tries the next middleware when the first one responds without calling the app"
    (let ((res (run-mw (mw-some (rejecting :m1) (pass-through :m2)))))
      (ok (equal *calls* '(:m2 :m1)))
      (ok (equal (body res) "Hello /"))))
  (testing "a true condition passes"
    (let ((res (run-mw (mw-some (mw-condition (constantly t)) (pass-through :m2)))))
      (ok (null *calls*))
      (ok (equal (body res) "Hello /"))))
  (testing "signals the last error if all middlewares signal"
    (ok (equal (error-message (lambda () (run-mw (mw-some (failing-mw :m1) (failing-mw :m2)))))
               "Error M2")))
  (testing "signals if all conditions are false"
    (ok (signals (run-mw (mw-some (mw-condition (constantly nil)) (mw-condition (constantly nil))))
                 'unmet-condition)))
  (testing "returns the last response if all middlewares reject"
    (let ((res (run-mw (mw-some (rejecting :m1) (rejecting :m2 403)))))
      (ok (= (first res) 403))
      (ok (equal (body res) "rejected by M2"))))
  (testing "does not call skipped middlewares when an error is signaled after the app was called"
    (ok (equal (error-message
                (lambda ()
                  (run-mw (mw-every (mw-some (pass-through :m1) (pass-through :m2))
                                 (failing-mw :m3)))))
               "Error M3"))
    (ok (equal *calls* '(:m3 :m1))))
  (testing "same with a true condition"
    (ok (equal (error-message
                (lambda ()
                  (run-mw (mw-every (mw-some (mw-condition (constantly t)) (pass-through :m2))
                                 (failing-mw :m3)))))
               "Error M3"))
    (ok (equal *calls* '(:m3))))
  (testing "nested"
    (let ((res (run-mw (mw-some (rejecting :m1)
                             (mw-every (mw-some (failing-mw :m2) (pass-through :m3))
                                       (pass-through :m4))))))
      (ok (equal *calls* '(:m4 :m3 :m2 :m1)))
      (ok (equal (body res) "Hello /")))))

(deftest mw-every-test
  (testing "calls all middlewares in order"
    (let ((res (run-mw (mw-every (pass-through :m1) (pass-through :m2)))))
      (ok (equal *calls* '(:m2 :m1)))
      (ok (equal (body res) "Hello /"))))
  (testing "signals if any middleware signals"
    (ok (equal (error-message (lambda () (run-mw (mw-every (failing-mw :m1) (pass-through :m2)))))
               "Error M1"))
    (ok (equal *calls* '(:m1))))
  (testing "signals if a condition is false"
    (ok (signals (run-mw (mw-every (mw-condition (constantly nil)) (pass-through :m2)))
                 'unmet-condition))
    (ok (null *calls*)))
  (testing "returns the response of a short-circuiting middleware"
    (let ((res (run-mw (mw-every (rejecting :m1) (pass-through :m2)))))
      (ok (equal (body res) "rejected by M1"))
      (ok (equal *calls* '(:m1)))))
  (testing "works inside lack:builder"
    (setf *calls* nil)
    (let ((app (lack:builder (mw-every (pass-through :m1) (pass-through :m2)) *app*)))
      (ok (equal (body (funcall app (generate-env "/x"))) "Hello /x"))
      (ok (equal *calls* '(:m2 :m1))))))

(defun admin-path-p (env)
  (uiop:string-prefix-p "/admin" (getf env :path-info)))

(deftest mw-only-test
  (testing "applies middlewares only when the path matches"
    (let ((mw (mw-only "/admin/*" (pass-through :m1) (pass-through :m2))))
      (run-mw mw "/admin/users")
      (ok (equal *calls* '(:m2 :m1)))
      (ok (equal (body (run-mw mw "/public")) "Hello /public"))
      (ok (null *calls*))))
  (testing "patterns and predicates"
    (let ((mw (mw-only (list "/admin"
                             (lambda (env) (search "secret" (getf env :path-info))))
                       (rejecting :auth))))
      (ok (= (first (run-mw mw "/admin")) 401))
      (ok (= (first (run-mw mw "/top-secret")) 401))
      (ok (= (first (run-mw mw "/public")) 200))))
  (testing "a predicate returning a non-boolean true value"
    (let ((mw (mw-only (lambda (env) (getf env :path-info)) (rejecting :auth))))
      (ok (= (first (run-mw mw "/x")) 401))))
  (testing "a symbol naming a predicate"
    (let ((mw (mw-only 'admin-path-p (rejecting :auth))))
      (ok (= (first (run-mw mw "/admin/users")) 401))
      (ok (= (first (run-mw mw "/public")) 200))))
  (testing "rejects keywords and warns about undefined functions"
    (ok (signals (mw-only :admin (rejecting :auth))))
    (ok (signals (mw-only 'no-such-predicate (rejecting :auth)) 'warning)))
  (testing "rejects an empty condition and NIL in a condition list"
    (ok (signals (mw-only nil (rejecting :auth)) 'error))
    (ok (signals (mw-except '() (rejecting :auth)) 'error))
    (ok (signals (mw-only (list "/admin/*" nil) (rejecting :auth)) 'error))
    (ok (signals (mw-except (list nil) (rejecting :auth)) 'error)))
  (testing "rejects other invalid conditions with a clear message"
    (ok (search "Invalid condition"
                (error-message (lambda () (mw-only (list "/admin/*" (list "/api/*"))
                                            (rejecting :auth))))))
    (ok (search "Invalid condition"
                (error-message (lambda () (mw-only 42 (rejecting :auth))))))
    (ok (search "Invalid condition"
                (error-message (lambda () (mw-except (cons "/admin/*" "/billing/*")
                                            (rejecting :auth)))))))
  (testing "rejects path patterns not starting with /"
    (ok (search "must start with /"
                (error-message (lambda () (mw-except "public/*" (rejecting :auth))))))
    (ok (search "must start with /"
                (error-message (lambda () (mw-only (list "/admin/*" "users/:id")
                                            (rejecting :auth))))))
    (ok (search "must start with /"
                (error-message (lambda () (mw-only "" (rejecting :auth)))))))
  (testing "rejects malformed parameter segments"
    (dolist (pattern '("/files/:p{.+/.+}"
                       "/x/:p{\\d{2}/y}"
                       "/a}/:p{.+/.+}"
                       "/a/:p{[0-9]+/b"
                       "/a/:p{[0-9]+"
                       "/posts/:id{}"
                       "/posts/:id{\\d+}x"))
      (ok (search "bad parameter segment"
                  (error-message (lambda () (mw-only pattern (rejecting :auth))))))))
  (testing "accepts braces that are not a parameter regex"
    (let ((mw (mw-only '("/posts/:id{[0-9]{2,}}"
                         "/a/:p{\\{}/b"
                         "/x/:p{[{]}/y"
                         "/files/a{/raw"
                         "/users/:user-id/edit")
                       (rejecting :auth))))
      (ok (= (first (run-mw mw "/posts/12")) 401))
      (ok (= (first (run-mw mw "/posts/1")) 200))
      (ok (= (first (run-mw mw "/a/{/b")) 401))
      (ok (= (first (run-mw mw "/x/{/y")) 401))
      (ok (= (first (run-mw mw "/files/a{/raw")) 401))
      (ok (= (first (run-mw mw "/users/42/edit")) 401))
      (ok (= (first (run-mw mw "/users/42")) 200))))
  (testing "rejects macros and special operators"
    (ok (search "Invalid condition"
                (error-message (lambda () (mw-only 'when (rejecting :auth))))))
    (ok (search "Invalid condition"
                (error-message (lambda () (mw-only 'if (rejecting :auth))))))
    (ok (search "Invalid condition"
                (error-message (lambda () (mw-only '(lambda (env) env) (rejecting :auth))))))))

(deftest mw-except-test
  (testing "skips middlewares when the path matches"
    (let ((mw (mw-except "/maintenance" (pass-through :m1) (pass-through :m2))))
      (run-mw mw "/")
      (ok (equal *calls* '(:m2 :m1)))
      (ok (equal (body (run-mw mw "/maintenance")) "Hello /maintenance"))
      (ok (null *calls*))))
  (testing "any of several patterns"
    (let ((mw (mw-except '("/maintenance" "/public/users/:id")
                         (pass-through :m1) (pass-through :m2))))
      (run-mw mw "/secret")
      (ok (equal *calls* '(:m2 :m1)))
      (run-mw mw "/maintenance")
      (ok (null *calls*))
      (ok (equal (body (run-mw mw "/public/users/123")) "Hello /public/users/123"))
      (ok (null *calls*))
      (run-mw mw "/public/users/123/edit")
      (ok (equal *calls* '(:m2 :m1)))))
  (testing "patterns and predicates"
    (let ((mw (mw-except (list "/maintenance"
                               (lambda (env) (search "public" (getf env :path-info))))
                         (pass-through :m1) (pass-through :m2))))
      (run-mw mw "/secret")
      (ok (equal *calls* '(:m2 :m1)))
      (run-mw mw "/maintenance")
      (ok (null *calls*))
      (run-mw mw "/public/users/123")
      (ok (null *calls*))))
  (testing "wildcards"
    (let ((mw (mw-except "/api/public/*" (rejecting :auth))))
      (ok (= (first (run-mw mw "/api/public")) 200))
      (ok (= (first (run-mw mw "/api/public/foo/bar")) 200))
      (ok (= (first (run-mw mw "/api/private")) 401)))
    (let ((mw (mw-except "*" (rejecting :auth))))
      (ok (= (first (run-mw mw "/anything")) 200)))
    (let ((mw (mw-except "/files/*.png" (rejecting :auth))))
      (ok (= (first (run-mw mw "/files/a.png")) 200))
      (ok (= (first (run-mw mw "/files/a.jpg")) 401))))
  (testing "regex and optional params"
    (let ((mw (mw-except '("/posts/:id{[0-9]+}" "/animal/:type?") (rejecting :auth))))
      (ok (= (first (run-mw mw "/posts/123")) 200))
      (ok (= (first (run-mw mw "/posts/abc")) 401))
      (ok (= (first (run-mw mw "/animal")) 200))
      (ok (= (first (run-mw mw "/animal/dog")) 200))
      (ok (= (first (run-mw mw "/animal/dog/cat")) 401)))
    (let ((mw (mw-except "/:lang?" (rejecting :auth))))
      (ok (= (first (run-mw mw "/")) 200))
      (ok (= (first (run-mw mw "/en")) 200))
      (ok (= (first (run-mw mw "/en/about")) 401)))))

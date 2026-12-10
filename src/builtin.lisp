(defpackage #:lack-mw/builtin
  (:use #:cl)
  (:import-from #:lack/middleware/accesslog
                #:*lack-middleware-accesslog*
                #:*time-format*
                #:default-formatter)
  (:import-from #:lack/middleware/auth/basic
                #:*lack-middleware-auth-basic*)
  (:import-from #:lack/middleware/backtrace
                #:*lack-middleware-backtrace*)
  (:import-from #:lack/middleware/csrf
                #:*lack-middleware-csrf*
                #:csrf-token
                #:csrf-html-tag)
  (:import-from #:lack/middleware/mount
                #:*lack-middleware-mount*)
  (:import-from #:lack/middleware/session
                #:*lack-middleware-session*)
  (:import-from #:lack/middleware/session/state/cookie
                #:make-cookie-state)
  (:import-from #:lack/middleware/session/store/memory
                #:make-memory-store)
  (:import-from #:lack/middleware/static
                #:*lack-middleware-static*)
  (:export #:accesslog-middleware
           #:*time-format*
           #:default-formatter
           #:basic-auth-middleware
           #:backtrace-middleware
           #:session-csrf-middleware
           #:csrf-token
           #:csrf-html-tag
           #:mount-middleware
           #:session-middleware
           #:make-cookie-state
           #:make-memory-store
           #:static-middleware))
(in-package #:lack-mw/builtin)

;;; Lack's built-in middlewares as functions returning a middleware, like the rest
;;; of lack-mw. Options are passed to the Lack middleware as they are; it is looked
;;; up when the middleware is applied, so redefining it in Lack is picked up.

(defun lack-middleware (symbol options)
  (lambda (app)
    (apply (symbol-value symbol) app options)))

(defun accesslog-middleware (&rest options)
  "Lack's accesslog middleware (lack/middleware/accesslog)."
  (lack-middleware '*lack-middleware-accesslog* options))

(defun basic-auth-middleware (&rest options)
  "Lack's basic auth middleware (lack/middleware/auth/basic)."
  (lack-middleware '*lack-middleware-auth-basic* options))

(defun backtrace-middleware (&rest options)
  "Lack's backtrace middleware (lack/middleware/backtrace)."
  (lack-middleware '*lack-middleware-backtrace* options))

(defun session-csrf-middleware (&rest options)
  "Lack's token based CSRF middleware (lack/middleware/csrf). Needs
SESSION-MIDDLEWARE; ORIGIN-CSRF-MIDDLEWARE is the Origin header based one."
  (lack-middleware '*lack-middleware-csrf* options))

(defun mount-middleware (path mount-app)
  "Lack's mount middleware (lack/middleware/mount): requests under PATH go to MOUNT-APP."
  (lack-middleware '*lack-middleware-mount* (list path mount-app)))

(defun session-middleware (&rest options)
  "Lack's session middleware (lack/middleware/session)."
  (lack-middleware '*lack-middleware-session* options))

(defun static-middleware (&rest options)
  "Lack's static middleware (lack/middleware/static)."
  (lack-middleware '*lack-middleware-static* options))

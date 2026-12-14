(uiop:define-package #:lack-mw/builtin
  (:use #:cl)
  (:import-from #:lack/middleware/accesslog
                #:*lack-middleware-accesslog*
                #:*time-format*
                #:default-formatter)
  (:import-from #:lack/middleware/auth/basic)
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
  (:export #:*time-format*
           #:default-formatter
           #:csrf-token
           #:csrf-html-tag
           #:make-cookie-state
           #:make-memory-store))
(in-package #:lack-mw/builtin)

(defmacro define-builtin-middlewares (&rest specs)
  `(progn
     ,@(loop for (function symbol) in specs
             append `((defun ,function (&rest options)
                        ,@(uiop:ensure-list (documentation symbol 'variable))
                        (lambda (app)
                          (apply ,symbol app options)))
                      (eval-when (:compile-toplevel :load-toplevel :execute)
                        (export ',function))))))

(define-builtin-middlewares
  (accesslog-middleware *lack-middleware-accesslog*)
  (basic-auth-middleware lack/middleware/auth/basic::*lack-middleware-auth-basic*)
  (backtrace-middleware *lack-middleware-backtrace*)
  (session-csrf-middleware *lack-middleware-csrf*)
  (mount-middleware *lack-middleware-mount*)
  (session-middleware *lack-middleware-session*)
  (static-middleware *lack-middleware-static*))

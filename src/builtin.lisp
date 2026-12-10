(defpackage #:lack-mw/builtin
  (:use #:cl)
  (:import-from #:lack-mw/utils
                #:with-mw-args)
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
  (:import-from #:lack/middleware/when
                #:*lack-middleware-when*)
  (:export #:*accesslog-middleware*
           #:*time-format*
           #:default-formatter
           #:*basic-auth-middleware*
           #:*backtrace-middleware*
           #:*session-csrf-middleware*
           #:csrf-token
           #:csrf-html-tag
           #:*mount-middleware*
           #:*session-middleware*
           #:make-cookie-state
           #:make-memory-store
           #:*static-middleware*
           #:*when-middleware*))
(in-package #:lack-mw/builtin)

;;; Lack's built-in middlewares under shorter names. Each looks the original up on
;;; every call, so redefining it in Lack is picked up here.

(defparameter *accesslog-middleware* (with-mw-args '*lack-middleware-accesslog*))
(defparameter *basic-auth-middleware* (with-mw-args '*lack-middleware-auth-basic*))
(defparameter *backtrace-middleware* (with-mw-args '*lack-middleware-backtrace*))
;; token based; *origin-csrf-middleware* is the Origin header based one
(defparameter *session-csrf-middleware* (with-mw-args '*lack-middleware-csrf*))
(defparameter *mount-middleware* (with-mw-args '*lack-middleware-mount*))
(defparameter *session-middleware* (with-mw-args '*lack-middleware-session*))
(defparameter *static-middleware* (with-mw-args '*lack-middleware-static*))
(defparameter *when-middleware* (with-mw-args '*lack-middleware-when*))

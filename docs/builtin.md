# Lack built-in middlewares

lack-mw re-exports Lack's built-in middlewares as functions under shorter names, so a single `lack-mw` import covers both and they combine with `mw-when`, `mw-some` and the like.

| lack-mw | Lack |
|---|---|
| `accesslog-middleware` | `lack/middleware/accesslog:*lack-middleware-accesslog*` |
| `basic-auth-middleware` | `lack/middleware/auth/basic:*lack-middleware-auth-basic*` |
| `backtrace-middleware` | `lack/middleware/backtrace:*lack-middleware-backtrace*` |
| `session-csrf-middleware` | `lack/middleware/csrf:*lack-middleware-csrf*` |
| `mount-middleware` | `lack/middleware/mount:*lack-middleware-mount*` |
| `session-middleware` | `lack/middleware/session:*lack-middleware-session*` |
| `static-middleware` | `lack/middleware/static:*lack-middleware-static*` |

These helpers are re-exported as they are: `*time-format*`, `default-formatter` (accesslog), `csrf-token`, `csrf-html-tag` (session-csrf), `make-cookie-state`, `make-memory-store` (session).

Each function takes the same options as the Lack middleware and returns a middleware. `mount-middleware` takes the path and the app to mount: `(mount-middleware "/api" *api-app*)`.

## Usage

```lisp
(defpackage #:app/main
  (:use #:cl)
  (:import-from #:lack)
  (:import-from #:lack-mw
                #:accesslog-middleware
                #:session-middleware
                #:make-memory-store
                #:secure-headers-middleware))
(in-package #:app/main)

(defparameter *app*
  (lack:builder
   (accesslog-middleware)
   (session-middleware :store (make-memory-store))
   (secure-headers-middleware)
   (lambda (env)
     (declare (ignore env))
     '(200 (:content-type "text/plain") ("ok")))))
```

## Note

- `session-csrf-middleware` is Lack's token based CSRF protection and needs `session-middleware`. lack-mw's own [`origin-csrf-middleware`](/docs/origin-csrf.md) checks the Origin and Sec-Fetch-Site headers instead.
- The Lack middleware is looked up when the returned middleware is applied, so redefining it in Lack is picked up.
- `when` is not re-exported: use [`mw-when`](/docs/combine.md), which also takes path patterns and several middlewares.
- `dbpool` and `deflater` are not re-exported: they bring heavy dependencies (cl-dbi, libzstd). Use them from Lack directly.

# combine middleware

`mw-some`, `mw-every`, `mw-only` and `mw-except` combine several middlewares into one, e.g. to build access control rules.

## Usage

```lisp
(defpackage #:app/main
  (:use #:cl)
  (:import-from #:lack)
  (:import-from #:lack-mw
                #:mw-some
                #:mw-every
                #:mw-except
                #:mw-condition
                #:ip-restriction-middleware))
(in-package #:app/main)

(defparameter *app*
  (lack:builder
    ;; Public pages need nothing. Everything else: clients in the local network
    ;; pass directly, others must pass authentication and rate limiting.
    (mw-except '("/" "/public/*")
      (mw-some
        (ip-restriction-middleware :allow-list '("192.168.0.0/16"))
        (mw-every *my-auth* *my-rate-limit*)))
    *raw-app*))
```

## API

| Function | Description |
| --- | --- |
| `(mw-some &rest middlewares)` | Tries each middleware in order and uses the first one that **passes**. |
| `(mw-every &rest middlewares)` | Applies all middlewares in order (plain composition, first one outermost). |
| `(mw-only condition &rest middlewares)` | Applies the middlewares (composed like `mw-every`) only when `condition` matches; otherwise the app is called directly. |
| `(mw-except condition &rest middlewares)` | Applies the middlewares (composed like `mw-every`) unless `condition` matches, in which case the app is called directly. |
| `(mw-condition predicate)` | Turns a predicate on `env` into a middleware usable in `mw-some` / `mw-every`: calls the app when true, signals `unmet-condition` when false. |

Like every lack-mw middleware, they are functions returning a middleware, so use them directly in `lack:builder`.

### `mw-some` semantics

A middleware **passes** when it calls the wrapped app. It **fails** when it returns a response without calling the app (e.g. an auth middleware answering `401`) or signals an error before calling the app; the next middleware is then tried. The last middleware's outcome is final: if every middleware fails, its response is returned or its error is signaled. Errors signaled after the app was called (i.e. by the app or by later middlewares) propagate and never cause other middlewares to be tried.

### `mw-only` / `mw-except` conditions

`condition` is a path pattern string, a predicate on `env` (a function or a symbol naming one), or a non-empty list of them (it matches when any of them does). `nil`, an empty list, or `nil` inside the list signals an error. Path patterns are matched against `:path-info` with this syntax:

| Pattern | Matches |
| --- | --- |
| `"/maintenance"` | exactly `/maintenance` |
| `"/api/public/*"` | `/api/public` and everything below it |
| `"*"` | every path |
| `"/files/*.png"` | `*` anywhere else matches any characters |
| `"/users/:id"` | one path segment |
| `"/posts/:id{[0-9]+}"` | one segment matching the regex |
| `"/animal/:type?"` | `/animal` and `/animal/dog` |

## Notes

- Names are prefixed with `mw-` because `some` and `every` are standard CL functions: exporting shadowing symbols would break any package that `:use`s both `cl` and `lack-mw`. `mw-condition` is prefixed for the same reason (`condition` is a CL type) and for consistency.
- Conditions and middlewares are both functions of one argument and cannot be told apart, so conditions must be wrapped in `mw-condition` for `mw-some` / `mw-every`. `mw-only` and `mw-except` take predicates directly.
- A middleware that returns a response without calling the app counts as failing in `mw-some`, because Lack middlewares reject requests by returning a response instead of signalling an error. Conversely, a middleware that returns a delayed response `(lambda (responder) ...)` passes only if it has called the app by the time it returns.
- For a false condition, `mw-condition` signals `unmet-condition`, which ends up as a server error unless handled.
- `mw-only` replaces Lack's builtin `lack/middleware/when` (`(:when test middleware)` in `lack:builder`), adding path patterns and several middlewares.
- Path patterns only support the syntax above: they must be `"*"` or start with `/`, a `:name` may contain letters, digits, `_` and `-`, and a `{regex}` must not contain `/`. Other patterns signal an error.

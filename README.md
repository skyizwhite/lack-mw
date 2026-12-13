# lack-mw

Middleware collection for [Lack](https://github.com/fukamachi/lack).

## Usage

Every middleware is a function that takes its options and returns a Lack middleware, so it goes straight into `lack:builder` and composes with `mw-some`, `mw-only` and the like:

```lisp
(lack:builder
  (accesslog-middleware)
  (cors-middleware :origin "https://example.com")
  (mw-only "/admin(/.*)?"
    (basic-auth-middleware :authenticator #'check-password))
  *app*)
```

## Middlewares

- [Lack built-in middlewares](/docs/builtin.md) (re-exported under shorter names)
- [bearer-auth](/docs/bearer-auth.md)
- [body-limit](/docs/body-limit.md)
- [cache-control](/docs/cache-control.md)
- [combine](/docs/combine.md)
- [cors](/docs/cors.md)
- [etag](/docs/etag.md)
- [ip-restriction](/docs/ip-restriction.md)
- [jwk](/docs/jwk.md)
- [jwt](/docs/jwt.md)
- [language](/docs/language.md)
- [method-override](/docs/method-override.md)
- [oauth-providers](/docs/oauth-providers.md) (GitHub, Google)
- [origin-csrf](/docs/origin-csrf.md)
- [powered-by](/docs/powered-by.md)
- [recovery](/docs/recovery.md)
- [request-id](/docs/request-id.md)
- [secure-headers](/docs/secure-headers.md)
- [timing](/docs/timing.md)
- [trailing-slash](/docs/trailing-slash.md)
- [ua-blocker](/docs/ua-blocker.md)

## License

Licensed under the MIT License.

© 2024 Akira Tempaku

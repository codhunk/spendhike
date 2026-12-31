# spendhike

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Authentication sessions

The app stores access and rotating refresh tokens using `flutter_secure_storage`.
Access tokens last 15 minutes; refresh sessions last 30 days by default and
extend on each successful refresh. Local PIN or biometric verification is
followed by server profile and dashboard restoration before the app opens the
authenticated screens. Temporary network failures preserve the saved session
and allow retry.

Configure these backend environment variables before starting the API:

- `MONGODB_URI`: MongoDB connection string.
- `BACKEND_SERVER`: public HTTPS origin used for API documentation and links.
- `JWT_SECRET`: random signing secret of at least 32 characters.
- `JWT_REFRESH_SECRET`: a different random signing secret of at least 32 characters.
- `JWT_REFRESH_TTL_DAYS`: refresh-session lifetime in days (defaults to `30`).
- `JWT_ISSUER` and `JWT_AUDIENCE`: optional JWT issuer/audience overrides.
- `NODE_ENV=production`: enables HTTPS-only request enforcement behind the
  configured reverse proxy.

Do not reuse or log either signing secret. Keep the existing `JWT_SECRET`
unchanged during rollout so active access tokens remain verifiable. Access
tokens issued before session support have no refresh session; those users may
need one credential login to establish a revocable refresh session.

The Mongoose `Session` model creates the `sessions` collection and its indexes.
For deployments with automatic index creation disabled, create the indexes
before rollout:

```javascript
db.sessions.createIndex({ refreshTokenHash: 1 }, { unique: true })
db.sessions.createIndex({ expiresAt: 1 }, { expireAfterSeconds: 0 })
db.sessions.createIndex({ userId: 1, revokedAt: 1 })
```

Build and test the Flutter app with `flutter analyze` and `flutter test`. Build
the backend from `spendhike_backend` with `npm run build`. For lifecycle testing,
log in and unlock locally, then test refresh after 15 minutes, app resumes and
reopens after 10/24 hours, concurrent requests, expired/replayed refresh tokens,
offline refresh, and logout/session revocation.

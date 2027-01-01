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

## Site ledgers and sharing

The Dashboard and Reports filters share one selection of site, From Date, and To
Date. The API accepts `projectId`, `fromDate`, and `toDate` (`YYYY-MM-DD`) on
dashboard and report requests. Dates are inclusive UTC calendar days.

Each authorized project group has a ledger at
`GET /api/v1/reports/sites/:id/ledger`; append `/pdf` to download a real PDF.
The ledger shows the balance before the selected start date, each transaction,
period debits and credits, and the closing balance. Site managers and owners can
send the PDF through `POST /api/v1/reports/sites/:id/ledger/email` with an
`email` field (up to ten comma-separated recipients). Configure `RESEND_API_KEY`
or `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, and `SMTP_PASS` on the backend. Set
`EMAIL_FROM` to an address verified by the mail provider.

WhatsApp sharing uses `POST /api/v1/reports/sites/:id/ledger/whatsapp-link` with
an international `phone` number such as `+919876543210`. Set `BACKEND_SERVER`
to the deployed HTTPS origin. The generated message contains a random,
unguessable PDF link that expires after ten minutes. The server stores only a
hash of its token and disables caching and indexing for the download.

Run the backend integration suite with `npm run test:qa` from
`spendhike_backend`. It uses a disposable local MongoDB instance and a local
SMTP test server; it does not send test email externally.

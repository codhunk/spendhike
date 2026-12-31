# SpendHike QA report — 31 December 2026

## Release assessment

**Hold.** The three reproduced S1 cross-account authorization defects passed local retest after a backend fix. The S2 client credential exposure finding and S3 login enumeration defect remain open, and documented cases still have unexecuted variants. No release sign-off or risk acceptance was available. The QA workbooks supplied under `spendhike_backend/src/docs/qa` are planning templates; their proposed acceptance criteria and conditional features have not been approved by product.

## Build and environment

- Source commit: `979aee3c3fe4411abfed69f7c54a576654858c75` plus uncommitted backend fixes, QA tests, and artifacts.
- Flutter application at repository root; TypeScript API in `spendhike_backend`; QA files in `spendhike_backend/src/docs/qa`.
- Backend: `npm run build` passed. API checks used a loopback Node process and a disposable MongoDB 7.0 single-node database with two synthetic `@spendhike.app` accounts. No production or third-party endpoints were called.
- Flutter: the original `flutter test --no-pub --coverage` passed 19 tests, including four new breakpoint widget tests. After the dynamic report change, `flutter test --no-pub` passed 22 tests, including three new report widget checks. The earlier LCOV reports 341 covered of 10,726 instrumented lines (3.18%); it predates the new tests and has not been refreshed. Backend coverage was not instrumented.
- Playwright: `flutter build web --no-pub --no-web-resources-cdn` succeeded. Six supplemental browser scenarios passed again in installed Chrome at 390×844 and 1280×800 (`RUN-20261231-05`). The static server listened only on loopback. The browser blocked non-loopback requests; the login API response and Google Fonts responses were fulfilled locally. No outbound request origin was observed. A separate Playwright `APIRequestContext` run against a loopback API and disposable MongoDB passed all three critical cross-account retests (`RUN-20261231-06`).
- `flutter analyze --no-pub` exited nonzero with 32 diagnostics: 3 warnings and 29 informational findings. See `flutter-analyze.log`.
- Exploratory local load: `RUN-20261231-07` used two synthetic accounts, two groups, and ten seeded transactions per group against a loopback API and disposable MongoDB. Eight baseline reads ran at 1 RPS, followed by 80 mixed requests over 20 seconds at 4 RPS with four concurrent requests per burst. The load mix was 40 transaction reads, 20 profit/loss reads, and 20 transaction writes. There were zero unexpected API errors. Load p95 was 16.6 ms for transaction reads, 13.8 ms for profit/loss reads, and 17.5 ms for writes. The 20 successful writes increased A's transaction count from 10 to 30 and changed its balance from -10 to -30; B's count remained 10. No stop condition triggered. These are local loopback measurements, not an approved capacity or release SLO result.
- Dynamic report correction: the expense donut and transaction breakdown no longer insert sample categories or amounts when the API returns empty lists. The backend report now groups recorded transactions by category and income/expense type, returning numeric totals and counts; the UI displays these values instead of calculated sample previous-period/variance figures. An empty report displays clear empty states. A focused loopback API run passed 15 subtests (`RUN-20261231-08`), including an empty account and real MATERIAL expense/income rows. Three Flutter widget checks passed for empty data, populated data and filters, and desktop layout; the full suite passed 22 tests. The original report header overflowed in a 1280 px widget run, then passed after constraining the header title.

## Documented-case disposition

The 89 candidate cases were reviewed against routes, controllers, schemas, Flutter screens/services, and the local test capability. The tracker now records **3 Pass, 1 Fail, 38 Blocked, and 47 Not Run**; no case is marked Not Applicable because product approval is required for exclusions. The original API run had five passing and five failing assertions. The full local retest had 14 passing and one failing subtest; the remaining failure is AUTH-02. The focused authorization run passed all 14 subtests. SEC-01, SEC-08, and API-05 have passing fix checks but incomplete documented variants, so the full cases are not marked Pass.

| Case | Result | Evidence and script |
| --- | --- | --- |
| AUTH-03 | Pass | Missing bearer token returned 401 with `TOKEN_MISSING`; `spendhike_backend/test/qa_local_api.test.js`, `RUN-20261231-01-api-results.json`. |
| AUTH-02 | Fail | Wrong password and unknown account returned distinct messages. DEF-004. |
| API-01 | Pass | Valid transaction returned 201 and amount 125.50 persisted in the isolated database. |
| API-05 | Not Run; fix check passed | Malformed group ID now returns 404 without internal detail. Other documented resource variants remain untested. DEF-005. |
| SEC-01 | Not Run; fix check passed | A receives 404 for B's group and member routes. Documented group update/delete routes are absent. DEF-001. |
| DB-02 | Pass | Foreign and nonexistent parent IDs return 404 without a write; balance reconciliation passed. DEF-002. |
| SEC-08 | Blocked; fix check passed | A's profit/loss and category reports exclude B; foreign report filters return 404. The documented expiring report link has no approved implementation/test target. DEF-003. |
| AUTH-04, TXN-05, DB-03 | Partial checks passed | Malformed token rejection, malformed amount rejection, and a two-group balance reconciliation passed. The documented variants and edit/delete path remain untested; none of these cases is a Pass. |

The new `test/qa_responsive_widget_test.dart` covers breakpoint predicates at 320, 360, 600 and 900 px. It is supplementary evidence for MOB-02, which remains Blocked pending an approved physical device/OS matrix.

`qa_browser/spendhike.spec.js` covers web login startup, empty/malformed email validation, a synthetic 401 login response, OTP tab switching, signup navigation, and desktop rendering. It is supplemental evidence for MOB-01/02; it does not meet the documented native install or device-matrix steps. The browser substituted a local test font for runtime Google Fonts, so the screenshots do not verify production typography. Flutter's font loader emitted 12 page errors during the latest isolated run despite the six functional checks passing. An initial retest timed out before the mocked login case rendered; rerun passed without an application change. `qa_browser/authz.playwright.js` tests the backend fix through Playwright HTTP requests. It does not exercise authenticated Flutter screens against the local API.

The backend suite is repeatable with `npm run test:qa` from `spendhike_backend`; it builds TypeScript, starts loopback services with synthetic accounts, and removes its own temporary MongoDB directory. It still exits nonzero because AUTH-02 fails. A focused authorization run with `QA_AUTHZ_ONLY=1` passes and has separate evidence; AUTH-02 is deliberately excluded from that focused run.

## Defects and findings

| ID | Severity | Finding | Evidence |
| --- | --- | --- | --- |
| DEF-001 | S1 Critical; fixed locally | Group detail endpoint lacked membership or ownership enforcement. | `groupController.ts` `getGroupById`; SEC-01 original failure and local retest. |
| DEF-002 | S1 Critical; fixed locally | Transaction creation accepted a foreign `projectId` and changed that group's balance. | `transactionController.ts` `createTransaction`; DB-02 original failure and local retest. |
| DEF-003 | S1 Critical; fixed locally | Profit/loss aggregate was not scoped to accessible groups. | `reportController.ts` `getProfitAndLoss`; SEC-08 original failure and local retest. |
| DEF-004 | S3 Medium | Login failures enumerate existing accounts. | `authController.ts` `login`; AUTH-02 local result. |
| DEF-005 | S3 Medium; fixed locally | Invalid group ID produced 500 rather than a safe client error. | `groupController.ts` `getGroupById`; API-05 original failure and local retest. |
| DEF-006 | S2 High | Cloudinary API secret is a literal in the distributed Flutter source. Treat as exposed; rotate and move privileged upload authorization server-side. Secret value omitted here. | `lib/services/cloudinary_service.dart:12`; local source review. |

The backend now applies one owner/member role filter to group reads and management, transaction reads and writes, report aggregation/exports, and invitation creation. The local retest verifies the three original critical reproductions, related routes, report export content, and Viewer/Editor role behavior. DEF-004 and DEF-006 remain open. No staging or owner acceptance is recorded.

### Root cause of the cross-account failures

The `authenticateToken` middleware validates the JWT and active session, then sets `req.user`. It does not authorize access to a specific group or transaction. The `getGroups` list and main dashboard constructed a group query using `ownerId`, `members.userId`, or `members.email`, showing that the application had an access relationship available. Three failing handlers did not apply it before the fix:

- DEF-001: `getGroupById` calls `ProjectGroup.findById(id)` and returns the populated group. It does not compare the group's owner or members with `req.user`.
- DEF-002: `createTransaction` calls `ProjectGroup.findById(projectId)` to establish that the group exists, then inserts the transaction and changes that group's balance. Existence is the only group check.
- DEF-003: `getProfitAndLoss` starts its aggregate with an empty match when `projectId` is omitted, covering every transaction. When `projectId` is supplied, it uses the caller's value without checking group access. `getUnifiedReports` already uses scoped group IDs, but this endpoint does not.

The fix adds a shared group access helper with read, write, and manage permissions, then applies it to group member handlers, transaction list/update/delete, report aggregation/exports, and invitation creation. Two-account tests cover those adjacent routes and shared Viewer/Editor behavior. Reports filter by authorized group IDs so legitimate shared-ledger entries remain visible. Balance writes still need an atomicity review.

## Requirement and coverage gaps

- Product approval is missing for amount sign/range, monetary precision, date zone, duplicate/idempotency policy, conflict handling, report filter semantics, supported platforms, and release SLOs. Existing candidate expectations cannot be promoted to approved requirements without that decision.
- Category CRUD and budgets, SMS/statement ingestion, location ingestion, and webhook handling are absent from the inspected code. Cases for these features are Blocked pending product scope disposition, not approved N/A.
- Current transaction list has a `limit` query but no page/cursor contract. API-06 is Blocked pending a pagination requirement. There is no backend automated test suite or coverage configuration in the original package.
- Group and transaction ownership checks, report/export scoping, negative API validation, auth reset/refresh, concurrent updates, data rollback, and labour flows require further automation. The local test demonstrates MongoDB storage and one aggregate invariant; it does not establish transaction atomicity. The API's transaction and group balance writes are separate document operations with no session/transaction, so fault-injection and concurrency checks remain necessary.
- Source review covered the QA package, route inventory, auth/group/transaction/report controllers, relevant MongoDB models, mobile configuration and test surfaces, plus full TypeScript compilation and Flutter static analysis. It was not a line-by-line manual audit of the large labour controller or every generated platform file.
- Flutter's default API configuration points to a deployed host. No app-to-local-API end-to-end run, device matrix, accessibility pass, offline recovery test, or install/upgrade test was completed. The widget run is not a device test.
- The Playwright login response was mocked to avoid contacting the deployed API. It verifies client handling of that synthetic response, not real backend login integration. Font substitution also limits visual fidelity.
- No approved staging asset, representative workload, load targets/SLOs, least-privilege DB role, backup, or restore target was supplied. The bounded local load run supplies exploratory PERF-01 and PERF-06 evidence, but the documented performance acceptance cases remain Blocked; peak, spike, endurance, device, restore, deployment, and staging security checks were not completed. The three Windows working-set snapshots in the load evidence varied sharply, so they are not evidence of stable memory usage. No production or third-party probing was performed.

## Evidence and next gate

- API logs: `qa_evidence/api-test.log`, `qa_evidence/api-retest.log`, and `qa_evidence/api-authz-retest.log`; structured outcomes: `qa_evidence/RUN-20261231-01-api-results.json`, `RUN-20261231-03-api-results.json`, and `RUN-20261231-04-api-results.json`; script: `spendhike_backend/test/qa_local_api.test.js`.
- Load script and evidence: `qa_tools/local_load.js`, `qa_evidence/local-load.log`, `qa_evidence/RUN-20261231-07-load-results.json`, `qa_evidence/load-backend.log`, and `qa_evidence/load-mongo.log`.
- Dynamic report evidence: `spendhike_backend/test/qa_local_api.test.js`, `qa_evidence/RUN-20261231-08-api-results.json`, `qa_evidence/api-report-data.log`, `test/reports_dynamic_data_test.dart`, and `qa_evidence/flutter-report-retest.log`.
- Flutter logs: `qa_evidence/flutter-test.log`, `qa_evidence/flutter-analyze.log`; coverage: `coverage/lcov.info`.
- Playwright logs and results: `qa_evidence/playwright-retest.log`, `qa_evidence/RUN-20261231-05-playwright-results.json`, `qa_evidence/playwright-authz.log`, and `qa_evidence/RUN-20261231-06-playwright-results.json`; screenshots: `qa_evidence/playwright-mobile-login.png`, `qa_evidence/playwright-login-error.png`, `qa_evidence/playwright-mobile-otp.png`, and `qa_evidence/playwright-desktop-login.png`.
- Updated copies of workbooks 05–08: `outputs/spendhike-qa-20261231/`. Original planning templates are preserved.
- The spreadsheet runtime crashed on template import. Tracker copies were updated by a focused OOXML patch and then checked for ZIP integrity, parseable worksheet XML, unchanged formula counts, and all 89 saved case statuses. Native Excel recalculation and visual layout were not verified; the files request full recalculation on open.

The cross-account access paths fixed here should receive staging retest and review. Engineering still needs to address the exposed client credential and login enumeration, and QA still needs authorization checks for labour endpoints and report link expiry if that feature is approved. Product and operations must supply approved requirements, device matrix, staging scope, performance limits, and recovery objectives before the remaining gates can be executed. The release checklist remains Blocked, with all sign-off cells blank.

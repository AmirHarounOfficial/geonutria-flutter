# Flutter ⇄ server-frontend parity plan

**Contract:** `server-backend/` (read-only; must not be edited). **Reference UI:** `server-frontend/app/src`.
**Specs:** [web-spec-A-core.md](web-spec-A-core.md) (shell, auth, profile, IoT, control, admin, validation) and [web-spec-B-ai.md](web-spec-B-ai.md) (AI views, satellite, pesticide, irrigation, vermicompost, accounting, export, support, billing).

## Blocking gap: authentication
The current app sends no `Authorization` header. It identifies the user with `user_id` in the query or body, which the old backend accepted. `server-backend/services/security.py` now enforces:
- a signed JWT (HS256, 14-day TTL) sent as `Authorization: Bearer <token>`. The WebSocket passes it as `?token=` instead.
- a `user_id`/`userId` in the query, body or path must equal the token's user, otherwise **403** "You can only access your own account data." Admin accounts are exempt.
- **401** with "Authentication required. Please sign in again." when the token is missing or invalid.
- `X-Credits-Remaining`, `X-Team-Credits` and `X-Credits-Charged` headers on responses.

**As a result, every authenticated screen in the current app fails against server-backend.** Phase 0 fixes this.

## Gap summary (web → Flutter)
| Area | Web (server-frontend) | Flutter today | Work |
|---|---|---|---|
| HTTP layer | Bearer, Accept-Language, 401→logout, 402→paywall, credits headers, SSE refresh-credits, `detail[]` errors | user_id only; 401 ignored; no headers read | **Rewrite interceptor** |
| Login | forgot/reset password, resend OTP (60 s), 6-box OTP, `authErrorText` mapping, login→OTP on "not verified" | none of these | Add |
| Sign-up wizard | password ≥8 with a letter and a digit, `date_of_birth` (not age), farm `context` fields, map picker, `/context/options`, `preferred_lang` | password ≥6, age, no context | Update |
| Shell/nav | sidebar order dashboard, control, irrigation, crops, yield, satellite, pesticide, advanced_ai, billing, accounting, vermicompost, admin; mobile bottom bar dashboard/control/irrigation/advanced_ai/More; header farm selector, notification bell, credits chips, theme picker | different order; has My Devices/Report/Support/Profile tabs | Restructure |
| Themes | 8 themes (sand, meadow, sky, clay, midnight, forest, graphite, ocean), synced via `ui_theme` | light/dark only | Add |
| Language | default **ar**; synced via `preferred_lang` | default en, local only | Update |
| Notifications | bell, 45 s poll, prefs, read/read-all | missing | New |
| Farm context | `/context/me`, `/context/farm/{id}`, `/context/prefs`, 8-field bar, water baselines, active farm per user | local-only store | Rewrite |
| Profile | given/family name, DOB, address, company, user_type, delete photo, password returns new token, `has_password`, theme grid | partial | Update |
| Assets | farms/crops/trees with health/yield/age, media gallery + multi-upload, farm context edit, default farm | partial | Update |
| IoT dashboard | live/manual modes, 12 sensors + gauges, `/iot/live` 10 s poll, 6 history intervals, macro weather (Open-Meteo), weather chart, map, RAG diagnostics panel | 4 tabs, fewer sensors | Rework |
| Control | actuators (RGB/LED), schedules, builder modal, AutomationTimer (`/control/automation-status`), AI suggest stream + apply all, Irrigation plan (`/control/irrigation-plan`) | partial; wrong stream path `/suggest-automation/stream` | Rework |
| Water & Irrigation | `/water/context`, `/water/calculate` | missing | New |
| Pesticide | `/v1/pesticide-*` (materials, auto-consult, recommend, suggest, followup) | missing | New |
| Vermicompost | `/vermicompost/batches` CRUD + logs | missing | New |
| Satellite | + AI insight (`/satellite-ai-insight`, cost from `/app-config`) | no AI insight | Add |
| Leaf Doctor | multi-image queue, palm disease/segmentation | not in nav | Port (reachable via links only, as on the web) |
| Crop / Yield | soil compression ≤1 MB / ≤1600 px, context, SSE | mostly done | Align |
| Advanced AI | sessions persisted, premium model toggle, health check 30 s | in-memory sessions | Align |
| Accounting | tree, categories, advisor, reports | mostly done | Align |
| Billing | PaymentCheckout: InstaPay from `/app-config`, `/admin/payments/mine` history, receipt shrink | hard-coded placeholder bank details | Rewrite |
| Export report | modal with sections → `/generate-report` PDF | standalone screen | Align |
| Support | floating widget, `/support/message`, `/support/history`, WS `?token=`, admin inbox | screen, old paths | Rework |
| Help | HelpGuideModal: `/help/ask`, `/tutorials/screen/{key}`, `/support/guides/{tab}` | missing | New |
| Admin | overview, users, IoT fleet, actuators, approvals + receipt viewer, content managers (AI settings, sponsored products, tutorials) | partial | Expand |
| Validation | `validationRules.js` smart ranges, mobile 7–15 digits, password rules, image guards | inconsistent, English-only messages | Centralise |

## Phases
0. **Foundation**: auth interceptor (Bearer, Accept-Language, 401/402/403, credits headers, SSE credit refresh), token from `/login`, restore via `/me`, `/credits/balance`, error parsing, `authErrorText`, shared SSE parser, central validators, 8 themes, language/theme sync.
1. **Auth**: login, forgot/reset, OTP + resend, wizard (DOB, password rules, farm context, map), Google flows.
2. **Shell**: web nav order, More sheet, header (farm selector, bell, credits, top up), notifications, paywall, help guide, support widget entry.
3. **Farm context + profile + assets.**
4. **IoT dashboard.**
5. **Control & automation + irrigation plan.**
6. **New modules**: Water & Irrigation, Pesticide, Vermicompost.
7. **AI modules**: Advanced AI, Crop, Yield, Satellite + AI insight, Leaf Doctor, Consultant.
8. **Accounting, billing, export report, support.**
9. **Admin panel.**
10. **Verification**: `flutter analyze` (with a heap workaround), tests, debug APK + web build, endpoint contract test against the server-backend route list.

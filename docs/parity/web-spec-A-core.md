# GeoNutria React frontend: porting spec for Flutter

All files are under `D:\work\app.geonutria.ai\server-frontend\app\src\`. I read every file you listed in full. For `translationService.js` I read only its structure and the lang/RTL mechanics.

---

## 0. Cross-cutting: session, HTTP, credits, events, storage

### 0.1 HTTP client (`services/apiService.js`)

**Base URL:** `API_BASE = process.env.REACT_APP_API_URL || "/api"` (L14). Every path below is relative to it.

**Token storage:**
- localStorage key `gn_token` (L15).
- `setToken` also writes a mirror key `access_token`, because older screens read it directly (L28-30).
- An in-memory fallback `memoryToken` is used when localStorage is blocked (L46-47).
- `Session.clear()` removes both keys (L40-42).

**Global fetch wrapper `installAuthFetch()`** (L126-147, installed once in `index.js:10`):
- It applies only to URLs that start with API_BASE or match its origin and path (`isApiUrl` L51-62).
- It sets `Authorization: Bearer <token>` if the header is missing or is exactly `"Bearer"` (L134-138).
- It sets `Accept-Language` to `document.documentElement.lang === "en" ? "en" : "ar"` if absent (L49, L139).
- After every API response it calls `publishResponseMeta` (L64-86):
  - **Credits headers:** if `X-Credits-Remaining` is present, it dispatches `credits-updated` with detail `{ai_credits: Number(X-Credits-Remaining), team_credits: Number(X-Team-Credits) | undefined, charged: Number(X-Credits-Charged || 0)}`.
  - **401** while a token exists → dispatches `session-expired`.
  - **402** → dispatches `credits-depleted`.
- `watchChargedStream` (L91-124): when `X-Credits-Charged > 0` and the content-type is `text/event-stream`, it wraps the body. When the stream ends, errors, is cancelled, or a chunk contains `[DONE]`, it dispatches `refresh-credits` once after 300 ms. The server refunds a failed AI call, so the client re-reads the balance.

**`request(method, endpoint, data, isFormData)`** (L195-224):
- For JSON it sets `Content-Type: application/json` and sends `JSON.stringify` of the data. FormData is sent as-is.
- A network failure throws `err.status = 0` with a localized message. AR: "تعذر الاتصال بالخادم. تأكد من الإنترنت وحاول مرة أخرى." EN: "Could not reach the server. Check your connection and try again."
- A non-ok response (402 included) throws an Error from `errorFromResponse` (L150-172):
  - message = FastAPI `detail` if it is a string, or array `detail[].msg` joined with "; ", or `message`, or the raw text sliced to 300 chars.
  - It also sets `err.status` and `err.detail`.
- 204 → `null`. A JSON content-type → `.json()`, otherwise `.text()`.

**Helpers:**
- `get/post/put/delete(endpoint, data=null)`. Note: `delete` can send a JSON body (L238).
- `assetUrl(path)`: returns absolute http/https, `data:` and `blob:` URLs unchanged; otherwise returns `BASE_URL + "/" + path` (L180-184).
- `wsUrl(path)`: builds a ws/wss URL from the base and appends `?token=` or `&token=` (L187-193).
- `postPdf(endpoint, data)` (L302-325): POST with `Accept: application/pdf`. It requires `content-type` to include `application/pdf` and a non-empty blob. Otherwise it throws the descriptive message from `describePdfFailure` (L246-300).

### 0.2 App-level session (`App.js`)

**Restore on boot** (L48, L176-189):
- If a saved token exists, show a spinner (`restoring`).
- Call `GET /me`. On success: set the token, run `applyIdentity(me)`, apply `preferred_lang` (en|ar) and `ui_theme` (if a valid theme id).
- On failure: `Session.clear()`.

**`applyIdentity(json)`** (L127-134):
- reads `user_id`
- `isAdmin = !!json.is_admin || json.role === 'Admin'`
- reads `ai_credits`, `team_credits`, `default_farm_id`, `name`, `picture`

**`completeLogin(json)`** (L136-142): `Session.setToken(json.token)`, then applyIdentity, `preferred_lang`, `ui_theme`.

**Logout** (L163-173):
- `dropPushSubscription`: raw `fetch POST {BASE}/push/unsubscribe` with `Authorization: Bearer`, body `{endpoint, keys}`, then `sub.unsubscribe()` (L145-161).
- `Session.clear()`, reset all state, `activeTab = 'dashboard'`.

**Global window listeners** (L199-228):

| Event | Action |
|---|---|
| `credits-depleted` | Open `PaywallPopup` |
| `credits-updated` | Set aiCredits / teamCredits if finite |
| `refresh-credits` | `refreshBalance()` = `GET /credits/balance` → `ai_credits`, `team_credits` (only if a token exists) |
| window `focus` | Same as `refresh-credits` |
| `session-expired` | `logout()` and toast. AR "انتهت الجلسة، سجّل الدخول مرة أخرى." EN "Your session ended. Please sign in again." |
| `profile-updated` | Merge detail (`name`, `picture`) into the header profile |

**Service-worker message `open-url`** (L231-246):
- If the URL query has `support=1` or `panel=support` → dispatch `open-support {userId}`.
- Otherwise, a `tab` param → `setActiveTab(tab)`.

**Language** (L52, L86-87, L249-253, L302-305):
- Default `lang = "ar"`; `isRTL = lang === 'ar'`.
- `toggleLang` flips en/ar and, when signed in, calls `PUT /profile/update {preferred_lang}` (fire-and-forget).
- It sets `document.documentElement.dir` and `.lang`. The HTTP wrapper reads `.lang` for `Accept-Language`.

**Theme:** `chooseTheme(id)` → `PUT /profile/update {ui_theme: id}` when signed in (L296-300).

**Global data** (L308-327): runs when token and userId exist, and again on the `farms-changed` event:
- `GET /profile/` → header profile.
- `GET /user-hierarchy/{currentUserId}` → uses `farms`, `crops`, `trees`.

**Active farm** (L282-293): pick order is:
1. the previous value, if still valid
2. `loadActiveFarmId(userId)`
3. `default_farm_id`
4. the first farm

Changes are published through `publishActiveFarmId`.

**Leaflet zoom labels** are localized and re-applied after 1500 ms (L268-279).

**Document title:** `GeoNutria AI | ${t.common.slogan}` (L352).

### 0.3 Active farm (`services/activeFarm.js`)

- localStorage key `gn_active_farm_${userId||'anon'}` (L9).
- `publishActiveFarmId` writes the key and, on change, dispatches `active-farm-changed` with detail = farmId (L24-30).
- `getActiveFarmId()` returns the module-level current value.

### 0.4 localStorage keys (complete for the files covered)

| Key | Where set | Purpose |
|---|---|---|
| `gn_token`, `access_token` | apiService | Session token (the second is a legacy mirror) |
| `gn_theme`, `gn_theme_light`, `gn_theme_dark`, `theme` | themes.js | Current theme, last theme per mode, legacy mode |
| `gn_active_farm_{userId}` | activeFarm.js | Active farm per user |
| `geonutria_global_context` | GlobalContextBar.js:15 | JSON of the context bar values |
| `gn_last_device_{userId}` | IoTView.js:432, 1272 | Last selected IoT device |

### 0.5 Window events bus

| Event | Emitted by | Listeners |
|---|---|---|
| `credits-updated` | apiService | App |
| `credits-depleted` | apiService (on 402) | App → paywall |
| `refresh-credits` | apiService, IoTView, ControlAutomation | App → `GET /credits/balance` |
| `session-expired` | apiService (on 401) | App → logout |
| `profile-updated` | ProfileView | App |
| `farms-changed` | ProfileView (via `onFarmsChanged`) | App |
| `active-farm-changed` | activeFarm | GlobalContextBar |
| `context-changed` | GlobalContextBar, ProfileView | GlobalContextBar |
| `automation-changed` | ControlAutomationView | useAutomationStatus |
| `open-support` | App, NotificationBell | SupportChatWidget (not covered) |

### 0.6 Error-text mapping for auth (`components/auth/authContent.js:137-161`, `authErrorText(err, lang)`)

The server answers in English; this maps the message to farmer-facing text. Rules are checked in this order:

- **status 0:** return the message as-is.
- **status 429:** extract `(\d+)\s*minute`. AR: `محاولات كثيرة. انتظر ${m} دقيقة ثم حاول مرة أخرى.` or `محاولات كثيرة. انتظر قليلاً ثم حاول مرة أخرى.` EN: the server message, or "Too many attempts. Please wait and try again."
- Regex table:

| Server message matches | AR | EN |
|---|---|---|
| `/already registered/` and `/mobile/` | رقم الموبايل مسجّل من قبل... | This phone number is already registered. Try signing in. |
| `/already registered/` | هذا البريد مسجّل من قبل... | This e-mail is already registered. Try signing in. |
| `/invalid or expired/` | — | That code is wrong or has expired. Ask for a new one. |
| `/at least 8 characters/` | — | The password must be at least 8 characters. |
| `/letters and numbers/` | — | The password must contain letters and numbers. |
| `/date of birth/` | — | The date of birth is not valid. |
| `/google/i` | — | This account uses Google sign-in. Use "Continue with Google". |

- **Fallback:** AR returns the message if it contains Arabic characters, else 'حدث خطأ. حاول مرة أخرى.' EN returns the message or 'Something went wrong. Please try again.'

### 0.7 Polling, timers and debounce (summary)

| What | Interval | File:line |
|---|---|---|
| Notifications | 45 s, plus on window focus | NotificationBell.js:65-67 |
| IoT live snapshot | 10 s; only when the tab is visible, the view is shown (`offsetParent !== null`), mode is live and a device is selected | IoTView.js:402-422 |
| Actuator states | 5 s | ControlAutomationView.js:504-508 |
| Automation status | 20 s poll + 1 s local tick; reloads on `automation-changed` | AutomationTimer.js:24-31 |
| Context bar save | 700 ms debounce | GlobalContextBar.js:263-283 |
| Login feature rotation | every 4200 ms; holds 14000 ms after a pick; paused when `document.hidden` | LoginView.js:16-17, 177-183 |
| OTP resend cooldown | 60 s | LoginView.js:224-240 |
| Copy-feedback reset | 2000 ms | PaymentCheckout.jsx:93 |
| External weather/geocode timeout | 6 s | IoTView.js:482-486 |
| Esri imagery timeout | 15 s | IoTView.js:203 |
| Geolocation | timeout 12000 ms, maximumAge 60000 ms, high accuracy | MapLocationPicker.jsx:81 |

### 0.8 Translations (`services/translationService.js`)

**Structure:** a single `TRANSLATIONS = { en: {...}, ar: {...} }` object (L1-1581).

Namespaces in `en` (start lines; `ar` mirrors them at L794+): `titles` (3), `common` (15, includes `units` and `selectFarm/selectCrop/selectTree/yourProfile/slogan/export/logout`), `exportModal` (40), `dashboard` (72), `iot` (99), `crops` (156), `leaf` (197), `satellite` (258), `consultant` (334), `yield` (361), `profile` (399), `nav` (405), `header` (412), `new_ai` (421), `globalContext` (452), `diagnostics` (548), `control` (568), `admin` (661), `accounting` (742).

`globalContext` also holds the option tables (L470-544):
- `analysisDepthOptions`: executive / standard / comprehensive
- `crops`: 17 crops
- `varieties[crop]`
- `locations`: upperEgypt, lowerEgypt, canalZone, sinai, newValley
- `seasons`: winter, spring, summer, autumn
- `irrigationTypes`: drip, sprinkler, flood, pivot
- `soilTypes`: clay, sandy, calcareous, saline, silty

**Methods:**
- `getTranslation(lang)` returns `translations[lang] || translations.en` (L1588).
- `translateText(text, targetLang)` (L1592-1610) splits on `\n` and calls the **Google Translate public endpoint** for each non-empty line: `GET https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl={lang}&dt=t&q={chunk}`. It joins `json[0][*][0]`, normalizes `** x **` to `**x**`, and returns the original text on error.

**RTL:**
- Arabic is the only RTL language (`isRTL = lang === 'ar'`).
- Many components also keep their own inline `TXT = {ar, en}` dictionaries instead of using `t`.
- Numbers and dates use the locale `ar-EG-u-nu-latn` (Arabic words with Western digits).

### 0.9 External (non-API) calls

| Service | Request | Purpose |
|---|---|---|
| Open-Meteo | `https://api.open-meteo.com/v1/forecast?latitude&longitude&current=temperature_2m,relative_humidity_2m,precipitation,rain,cloud_cover,wind_speed_10m,shortwave_radiation` | IoTView live weather (L487) |
| Nominatim | `https://nominatim.openstreetmap.org/reverse?format=json&accept-language={ar|en}&lat&lon` | IoTView place name (L490) |
| Esri map export | `https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/export?bbox=..&bboxSR=4326&imageSR=3857&size=1024,1024&format=jpg&transparent=false&f=image` | IoTView report imagery (L190-227) |
| Esri tiles | `https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}` | Every map |
| Google Translate | see 0.8 | translateText |
| ui-avatars | `https://ui-avatars.com/api/?name=` | ProfileView team avatars without a picture (L634) |
| Google OAuth | clientId `934884489582-4logkq2nh414npcv1tkvtrs8cplnonlb.apps.googleusercontent.com` | `index.js:16`, implicit flow via `useGoogleLogin` |

---

## 1. App shell / navigation (`App.js`)

**Before sign-in:**
- When `t` is missing: a "Loading GeoNutria..." spinner (L427-434).
- When a token is being restored: a spinner (L436-442).
- No token: `LoginView` (L444-465).

**Desktop sidebar** (lg+, L472-564):
- Hover-expanding: 88 px collapsed, 260 px expanded. It auto-collapses when the tab is `accounting` (L90-94).
- **Order:** dashboard (IoT), control, irrigation, crops, yield, satellite, pesticide, advanced_ai, billing, accounting, vermicompost, admin (only when `isAdmin`). `consultant` is commented out (L513-527).
- **Footer:** Export (opens `ExportReportModal`), language toggle, logout.

**Header** (L568-698):
- Avatar: the picture via `assetUrl`, or initials from the first two words; on error it falls back to initials. Tap → `profile` tab.
- Name (md+).
- `FarmPlantSelector` (only `farm_id` changes are used, to set the active farm).
- Help button (phones only), `NotificationBell`, light/dark quick toggle (lg), `ThemePicker` (lg).
- **Team Credits chip:** shown only when `teamCredits > 0` (md+).
- **AI credits button:** opens billing; rose styling when the balance is 0.
- **Refresh credits button:** disabled while refreshing or with no user (lg).
- **Top Up button** (lg): label `t.header.topUpEmpty` when both balances are 0, else `t.header.topUp`; rose styling when both are 0.

**Content** (L702-745): every tab stays mounted and hidden with CSS. Exceptions: `vermicompost` mounts only while active, and `admin` is rendered only when `isAdmin`.
- Tabs: dashboard → IoTView, control → ControlAutomationView, irrigation, leaf, crops, yield, satellite, consultant, advanced_ai, pesticide, profile → ProfileView, billing → PaymentCheckout, admin → AdminDashboardView, vermicompost, accounting.

**Global overlays:**
- `ExportReportModal`, `SupportChatWidget`, `PaywallPopup` (its onTopUp closes the popup and goes to billing).
- Desktop floating "!" help button, `HelpGuideModal(activeTab)`, `MobileNav`.

**Shared report state:** `reportData` (L330-348) is a shared object (`iot_*`, `weather_data`, `iot_history`, `device_imagery`, `control_automation`, `control_ai_text`, `module_runs`, …). Views write into it with `commitModule(setReportData, moduleId, fields, ok, error)` (`utils/reportMarkers.js:44`), which merges the fields and sets `module_runs[moduleId] = {ran: true, ran_at, ok, error}`.

### 1.1 MobileNav (`components/MobileNav.jsx`), shown below 1024 px

**Bottom bar** (5 columns): dashboard, control, irrigation, advanced_ai, plus **More** (L34-39, L91-94). "More" is highlighted when the active tab is not one of the primary four.

**"More" bottom sheet** (L97-187):
- Header: user name, credits (`aiCredits`, plus `+teamCredits` if > 0), Top up (→ billing), close.
- **Grid order:** satellite, crops, yield, pesticide, accounting, vermicompost, billing, profile, admin (`adminOnly`) (L41-51).
- **List:** Export, Support (only if the `onSupport` prop is passed), Theme light/dark segmented control (calls `onToggleMode` only when the mode differs), "More colours" expander showing `ThemeGrid`, Language, Install app (only if `canInstall() && !isStandalone()`), Logout.
- Escape closes the sheet.

Labels come from the inline `TXT` (L15-32).

### 1.2 Themes (`theme/themes.js`, `components/ThemePicker.js`)

**THEMES** (L13-22):

| id | mode | swatch |
|---|---|---|
| sand | light | #F4EFEA, #1B263B, #C47A2C, #6B8F71 |
| meadow | light | #ECF4EE, #163828, #2F855A, #6E8E42 |
| sky | light | #EDF3F9, #14304F, #2B6CB0, #3E8E7E |
| clay | light | #F8EFE8, #3B2A22, #B4532F, #7C8C4E |
| midnight | dark | #0A0F1E, #1B263B, #C47A2C, #6B8F71 |
| forest | dark | #07110C, #173024, #2F9466, #5E8C3E |
| graphite | dark | #0E0F11, #202226, #D9652B, #5F8F6A |
| ocean | dark | #04121D, #0F2D42, #1D8AB3, #2F8C78 |

- Names are in AR and EN.
- Defaults: `{light: 'sand', dark: 'midnight'}`.
- Theme ids are validated server-side (`ALLOWED_THEMES`).

**Functions:**
- `initialThemeId`: `gn_theme`, else the legacy `theme === 'dark'`.
- `lastThemeFor(mode)`: reads `gn_theme_{mode}`.
- `applyTheme`: sets `data-theme`, the `dark` class, `colorScheme`, the `meta[theme-color]` = swatch[0], and persists the keys (L54-67).
- The palettes themselves are CSS variables `--gn-*` defined in index.css.

**ThemePicker:** a popover with a Light/Dark segmented control (each jumps to the last theme used in that mode) and a `ThemeGrid` grouped by mode. It closes on outside click or Escape. Each preview tile draws `[canvas, ink, accent, leaf]`. Labels: AR المظهر/فاتح/داكن/ثيمات فاتحة/ثيمات داكنة.

---

## 2. LoginView (`views/LoginView.js`) and auth components

**State machine:** `view = wizard (isRegister || isGoogleOnboarding) | otp (isVerifyOTP) | mode ('login' | 'forgot' | 'reset')` (L242-243). On phones (< 1024 px), any view other than login hides the hero and scrolls to the top (L246-249).

**Top bar:** language toggle, light/dark toggle (`setTheme('light'|'dark')`), and `ThemePicker` (calls `onThemeChange`, which saves to the account only when signed in, so it does not persist pre-login).

**Hero:**
- `Logo3D`: tilt, plus a spin when clicked.
- Headline and sub-text.
- `FarmScene`: an isometric SVG with tilt. It takes `active` = feature id and `spotlight` (a sample chip). Fixed chips: crop health "Excellent", soil moisture 45%, irrigation countdown starting at 12:30 and resetting to 20:00. These are decorative, not live data.
- 8 `AUTH_FEATURES` (authContent.js:14-60): sensors, irrigation, leaf, satellite, advisor, crops, pesticide, accounts. Each has a hue, AR/EN title and description, and optionally a `spot`.
- Phones: one caption plus dots. Desktop: a 2×4 tile grid.

**Login card** (L334-373):

| Element | Spec |
|---|---|
| Email | `type=text`, inputMode email, `required` |
| Password | `required`, show/hide toggle |
| "Forgot?" | pre-fills the reset email if the username contains `@`, then switches to `forgot` |
| Submit | calls `App.handleLogin` |
| Google button | calls `loginWithGoogle()` |
| Create account | `setIsRegister(true)` |
| Gift note | static text |

**API calls (App.js):**

| Call | Body | Behavior |
|---|---|---|
| `POST /login` | `{username: username.trim(), password}` | Success: `completeLogin` (uses `token, user_id, is_admin, role, ai_credits, team_credits, default_farm_id, name, picture, preferred_lang, ui_theme`), clear password. Error: message contains "Account not verified" → `regData = {email: username}`, go to the OTP view. status 429, status 0, or message contains "Google" → `authErrorText`. Anything else → AR 'البريد الإلكتروني أو كلمة المرور غير صحيحة' / EN 'Incorrect email or password' (L355-374). |
| `POST /google-login` | `{token: tokenResponse.access_token}` | Response `status === "requires_onboarding"` → `googleUserDetails = json` (uses `given_name, family_name, email, google_token`) and opens the wizard in Google mode. Otherwise `completeLogin`. Error: 429/0 → authErrorText, else AR 'تعذّر الدخول بحساب Google. حاول مرة أخرى.' / EN 'Google sign-in failed. Please try again.' OAuth onError: 'Google sign-in was not completed.' (L96-119) |
| `POST /register` | wizard payload + `preferred_lang` | If `json.message` matches `/could not be sent/i`, show the error toast "Account created, but the confirmation e-mail could not be sent…"; otherwise the success toast. Then `regData = payload`, go to OTP (L384-402). |
| `POST /google-register` | wizard payload + `google_token` + `preferred_lang` | `completeLogin` (L379-383) |
| `POST /verify-otp` | `{email: regData.email, otp_code}` | Toast "Your account is active. You can sign in now.", pre-fill the username, back to login (L410-425) |

**OTP view:**
- 6 digit boxes (`OtpBoxes` L70-122): digits only; typing, Backspace, arrow keys and paste move between boxes. Max 6.
- `autoComplete=one-time-code` on the first box.
- Resend: `POST /resend-otp {email: regData.email || username}`. 60 s cooldown, which starts automatically only when `regData.first_name` exists (i.e. right after registration) (L224-240).
- Toast `T.resent`. "Back to sign in" → `onCancelOtp`.

**Forgot / reset:**
- `POST /forgot-password {email: resetEmail.trim()}` → toast `resetSent`, go to reset (L201-210). The email field is `type=email`, required.
- `POST /reset-password {email, otp_code: resetCode, new_password: resetPass}`:
  - Blocked client-side while `resetCode.length < 6` (L213).
  - The password field has `required minLength=8` and shows `PasswordRules`.
  - Success: toast `resetDone`, pre-fill the username, back to login.

**`InstallApp`:**
- If the browser can install the PWA: a button → `promptInstall()`.
- iOS: the Share-menu hint text.
- Hidden when running standalone. Not shown in the wizard.

**Password rule** (`components/auth/PasswordRules.jsx:6-9`): `passwordOk = len >= 8 && /\p{L}/u && /\p{Nd}/u` (any script's letters and digits count). The live ticks use the keys `ruleLength`, `ruleLetter` and `ruleDigit`.

### 2.1 OnboardingWizard (`components/OnboardingWizard.jsx`), 3 steps

Initial values: `first_name, last_name, email` from `initialData`; `entity_type='Individual'`; `gender='Male'`; `farms=[newFarm()]` (L90-102).

**Step 1:**

| Field | Rules |
|---|---|
| first_name | required |
| last_name | required |
| email | `type=email`, required, readOnly in Google mode |
| password | non-Google only: required, `minLength=8`, plus a custom validity check (`passwordOk`) showing "ruleLength · ruleLetter · ruleDigit" |
| phone_number | `type=tel`, required, placeholder `01xxxxxxxxx`, no format check |
| address | required |

**Step 2:**
- `entity_type`: Individual or Company (segmented control).
- `company_name`: required when Company. `nextStep` returns silently when it is empty (L181).
- `date_of_birth`: `type=date`, required, min 1900-01-01, max today. Shows the age via `computeAge`.
- `gender`: Male or Female.

**Step 3 (optional):** multiple farms. Each farm has:
- `farm_name`, `area` (number ≥ 0)
- crops `[{crop_name, planted_area, is_tree, trees: [{tree_name, tree_code}]}]`
- `context` via `FarmContextFields`
- latitude and longitude via `MapLocationPicker`

**Validation:** `nextStep` uses the HTML form's `checkValidity()`/`reportValidity()` (L170-184).

**Payload cleanup on submit** (L188-216):
- Keep farms with a trimmed `farm_name` or a non-null latitude.
- `area = parseFloat || 0.0`.
- Keep crops with a non-empty name; trim it; `planted_area = parseFloat || 0.0`; `is_tree` boolean.
- Trees only when `is_tree`, filtered by non-empty name, both fields trimmed.
- `context` keeps only non-empty values and is deleted when empty.
- No farms left → `farms = null`.

**Buttons:** Back (step > 1) or Cancel ("I have an account"), Next, Finish (shows a busy spinner while `loggingIn`).

### 2.2 FarmContextFields (`components/FarmContextFields.js`)

- **Options source:** `GET /context/options`, cached in memory. The response is accepted only if `o.en` exists. It has the shape `{en: {crops, varieties, locations, irrigationTypes, soilTypes}, ar: {...}}`. The fallback is the translation tables (L26-46).
- **Fields:** selects for cropType, cropVariety (shown only if the crop has varieties), location, irrigationType, soilType; a number input `waterQuantity` (min 0).
- All fields are optional. Changing `cropType` clears `cropVariety` (L52-56).

### 2.3 MapLocationPicker (`components/ui/MapLocationPicker.jsx`)

- Esri imagery map. Default center Cairo [30.0444, 31.2357], zoom 5; zoom 13 when a position exists.
- Tapping the map sets the position.
- "My location" uses geolocation, rounds to 6 decimals, recenters at zoom ≥ 15. Error text `denied`.
- Lat and lng number inputs: `parseFloat || 0`. The map recenters on blur.

---

## 3. NotificationBell (`components/NotificationBell.js`)

**API calls:**

| Call | Details |
|---|---|
| `GET /notifications?limit=25` | Response → `items[]`, `unread`. Polled every 45 s and on window focus (L55-69). |
| `GET /notifications/prefs` | When the panel opens → `{sensor_alerts, automation_events}` (L85) |
| `PUT /notifications/prefs` | Full prefs object, optimistic update, reverts on error (L114-118) |
| `POST /notifications/{id}/read` | When an unread item is opened, fire-and-forget (L122) |
| `POST /notifications/read-all` | "Mark all read" (L141) |
| `GET /push/vapid-public-key` | → `public_key`, then `pushManager.subscribe` (userVisibleOnly) |
| `POST /push/subscribe` | `{endpoint, keys}` (L91-112). Service worker file: `${PUBLIC_URL}/sw.js` |

**Item fields used:** `id, is_read, category ('automation' → Zap icon), severity (warning|critical|success|info), title_ar/title_en, body_ar/body_en, created_at, data.url, data.user_id`.

**Opening an item:** if `data.url` has `support=1` or `panel=support` → `open-support`. Otherwise `tab=` → `onNavigate(tab)` (L120-138).

**UI details:**
- Badge `99+`.
- `timeAgo`: <60 s now, <1 h `Xm`, <1 d `Xh`, else the date.
- Push state: `unknown | on | off | blocked | unsupported`, each with its own message.
- Message keys: `title, empty, readAll, enablePush, pushOn, pushBlocked, pushUnsupported, pushFailed, sensors, automation`.

---

## 4. FarmPlantSelector (`components/FarmPlantSelector.jsx`)

Three cascading selects:
1. **Farm:** `farms[].id/name`.
2. **Crop:** md+ only; disabled until a farm is selected; filtered by `crop.farm_id`.
3. **Tree:** shown only when the selected crop has `is_tree`; filtered by `tree.crop_id`; label `tree_name (tree_code)`.

Choosing a farm resets crop and tree; choosing a crop resets tree. It calls `onSelect(key, value)` for `farm_id`, `crop_id` and `tree_id`, and follows the `farmId` prop (L5-46).

Placeholders: `t.common.selectFarm/selectCrop/selectTree`.

---

## 5. GlobalContextBar (`components/GlobalContextBar.js`)

**Collapsible panel:** a filled-count badge `n/8` and 8 fields:

| # | Field | Notes |
|---|---|---|
| 1 | cropType | searchable combobox, allows custom values |
| 2 | cropVariety | disabled until a crop is chosen; custom allowed |
| 3 | location | custom allowed |
| 4 | season | |
| 5 | irrigationType | |
| 6 | waterQuantity | number, min 0, step 0.5, unit `gc.waterUnit` |
| 7 | soilType | |
| 8 | analysisDepth | |

`hideCropFields` hides fields 1 and 2.

**Combobox:** search (case-insensitive label match), arrow/Enter/Escape keys, "Create: …" row when custom is allowed, clear (X) button.

**Business rules:**
- Changing the crop clears the variety.
- Changing the irrigation type auto-fills water from `WATER_BASELINES` (m³/feddan/week): drip 25, sprinkler 35, flood 50, pivot 30 (L8-13, L290-297).
- Local persistence: key `geonutria_global_context` on every change (L258).

**Load:** `GET /context/me?lang={ar|en}[&farm_id={activeFarmId}]`.
- Uses `res.effective.{cropType, cropVariety, location, irrigationType, waterQuantity, soilType, season, analysisDepth}`.
- Identical in-flight requests are shared between bar instances.
- Reloads on `active-farm-changed` and `context-changed`, ignoring events whose `detail.source` is its own instance (L220-247).

**Save** (700 ms debounce; only after a server load; not when the change came from the server) (L256-285):
- If a farm key changed and an active farm exists: `PUT /context/farm/{farmId}` with body `{context: {non-empty FARM_KEYS}}`.
- Prefs: `PUT /context/prefs` with:
  - `analysisDepth` (default `'standard'` if empty) when it changed
  - season: `{seasonMode: 'manual', season}` or `{seasonMode: 'auto'}`
- On success, dispatches `context-changed {source: instanceId}`.

---

## 6. ProfileView (`views/ProfileView.js`)

**On mount** (when userId is set): `fetchProfileData`, `fetchFarms`, `GET /context/me` → `default_farm_id` (L148-154).

Two sub-tabs: **profile** and **assets**.

### Profile tab

**Header:**
- Avatar: picture or initials.
- `subscription_plan` (default "Free plan"), email, a "Google" chip if `is_google`.
- Change and remove photo.

**API calls:**

| Call | Details |
|---|---|
| `GET /profile/` | Uses `given_name, family_name, name, mobile ('0000' treated as empty), date_of_birth, sex (default 'Other'), address, company_name, user_type, picture, email, subscription_plan, is_google, has_password` (L156-180) |
| `GET /profile/team` | Errors become `[]`. Fields `member_id, name, email, picture, shared_credits` |
| `PUT /profile/update` | `{given_name, family_name, mobile, date_of_birth (null if empty), sex, address, company_name, user_type}`. Response `res.profile` → dispatch `profile-updated {name, picture}`. Blocked while `mobileError` is set (L211-230) |
| `POST /profile/password` | Body `{old_password, new_password}` if `has_password`, else `{new_password}`. Response `res.token` → `Session.setToken` (other sessions are signed out) (L232-252) |
| `POST /profile/team/add` | `{member_email, shared_credits: parseInt or null}`. Empty means share the whole balance (L254-265) |
| `DELETE /profile/team/remove/{memberId}` | L267-272 |
| `POST /profile/picture` | multipart, field `file`. Response `picture` or `picture_url`. Accept `image/png,image/jpeg,image/webp,image/gif`. No size check on the client (L274-293, L466) |
| `DELETE /profile/picture` | L295-306 |

**Validation:**
- `given_name`: required.
- `mobile`: on every change, `sanitizeMobile` strips everything except `0-9 + - space ( )`, then `validateMobile`:
  - digit count 7-15, else `SMART_RANGES.mobile.errorMsg{En,Ar}` = 'Mobile number must be 7-15 digits.' / 'يجب أن يكون رقم الهاتف من 7 إلى 15 رقمًا.'
  - any letter (`/[a-zA-Zا-ي]/`) → 'Phone number must contain digits only.' / 'رقم الهاتف يجب أن يحتوي على أرقام فقط.'
  - empty is valid
  - (validationRules.js:126-199)
- `date_of_birth`: max today; shows the age via `computeAge` (validationRules.js:218-229).
- `sex`: Male, Female or Other. `user_type`: Individual or Company.
- **Password:** client rule `len >= 8 && /[A-Za-z]/ && /\d/` (ASCII only, unlike `PasswordRules`). Error text `L.pwRules`. `old_password` is required when `has_password`.
- Team: `member_email` is `type=email`, required. `shared_credits` is a number.

Appearance card: `ThemeGrid`, 4 columns.

Notices: `saved` / `saveFailed` / `pwDone` / `photoSaved` / `error`.

### Assets tab (3 columns: Farms → Crops → Trees)

On narrow screens (< 1280 px) the view scrolls the next list into view after a selection.

| Call | Details |
|---|---|
| `GET /assets/farms` | Fields `id, farm_name, address, total_area, context` |
| `GET /assets/crops?farm_id={id}` | Fields `id, crop_name, planted_area, crop_category, yield_capacity, age, health_status` |
| `GET /assets/trees?crop_id={id}` | Fields `id, tree_name, tree_code, latitude, longitude, yield_capacity, age, health_status` |
| `GET /assets/media?entity_type={Farm|Crop|Tree}&entity_id={id}` | Fields `file_url` or `file_path` |
| `POST /assets/farms` | `{farm_name (required), address (required), total_area: parseFloat||0, latitude, longitude}`. Default coordinates 30.0444 / 31.2357, chosen by map click or number inputs. Then `onFarmsChanged` → `farms-changed` |
| `POST /assets/crops` | `{farm_id, crop_name (required), crop_category (fixed 'Cereal', no UI), planted_area, age: parseInt||0, water_consumption (no UI, 0), health_status, yield_capacity}` |
| `POST /assets/trees` | `{crop_id, tree_name (required), tree_code (required), area (no UI, 0), latitude, longitude, age (no UI), water_consumption (no UI), health_status, yield_capacity}` |
| `DELETE /assets/{farms|crops|trees}/{id}` | After `window.confirm` "{confirmDelete} ({entity})" |
| `POST /assets/upload-media` | multipart: `entity_type`, `entity_id`, multiple `files`. Accept png/jpeg/webp/gif |
| `PUT /context/farm/{farmId}` | `{context: farmContextDraft}`. Response `res.context`. Dispatches `context-changed` |
| `PUT /context/prefs` | `{default_farm_id}` ("make default", star icon). Dispatches `context-changed` |

- `health_status` values: `Healthy`, `Stress Detected`, `Diseased` (displayed localized).
- Errors from asset operations use `alert(e.message || L.error)`.
- The media gallery is a modal (bottom sheet on phones) with an upload button.

---

## 7. IoTView (dashboard tab, `views/IoTView.js`)

**Modes:** `live` | `manual` (segmented control).

In live mode:
- Device select. Its change saves `gn_last_device_{userId}`.
- "Sync now": `GET /iot/refresh/{deviceId}`, then `fetchData`.
- Freshness dot: `last_seen_seconds < 120` → green. Text: "No live readings yet" or `Live · last reading {Xs|Xm|Xh} ago`.

**Main action button:**
- Manual mode: `handleManualSubmit()`, then `runRAGDiagnosis()`.
- Live mode: `fetchData()` and `runRAGDiagnosis()`.
- Disabled while `manualLoading`, or while `loading || ragStreaming`.

**API calls:**

| Call | Details |
|---|---|
| `GET /devices?user_id={userId}` | On mount. Auto-selects the device saved under `gn_last_device_{userId}`, else the first. Fields `id, device_name, installed_location, latitude, longitude, mqtt_topics` (a JSON string or array; `"WEATHER_API_FALLBACK"` flag) (L424-444) |
| `GET /iot-status?user_id={userId}&device_id={id ?? 1}` | Then dispatches `refresh-credits`. Fields `sensors{}, visible_keys[], last_seen_seconds, mqtt_status, dashboard_url, ai_diagnosis{status, probabilities}` (L337-397). Then refetches `GET /devices?user_id=` |
| `GET /iot/live/{deviceId}` | 10 s poll (see 0.7). Merges `sensors, visible_keys, last_seen_seconds, mqtt_status` (L402-422) |
| `GET /iot-history/{deviceId}?limit={48 if Hours else 50}&interval={Live|Hours|Days|Weeks|Months|Years}` | Response `{status: 'success', data: [{timestamp, moisture, soil_temp, temperature, humidity, ph, nitrogen, phosphorus, potassium, ec, salinity, tds, epsilon}]}`. Data is reversed to chronological order; `ec` is divided by 1000; the time label depends on the interval (L474-609) |
| `POST /manual-diagnosis` | `{user_id, moisture, ambient_temp, soil_temp, humidity, ph, nitrogen, phosphorus, potassium, ec}` (numbers; empty → 0). Then `refresh-credits`. Uses `res.ai_diagnosis`. On error: `alert("Failed to submit manual diagnosis")` (L670-718) |
| `POST {BASE}/v1/rag-diagnosis` (raw fetch, SSE) | Body `{sensor_data, weather_data, context: globalContext, data_source: 'manual'|'live', lang}`. Non-ok response → error "API Error ({status})" (L725-874) |

**SSE parsing (RAG):**
- Buffer and split on `\n\n`; strip `data: `; skip `[DONE]`.
- `parsed.error` → show error.
- Tokens come from `choices[0].delta.content`/`reasoning` or `message.content`.
- `reasoning` and text inside `<think>...</think>` go to the "thinking" pane.
- When complete: `commitModule('iot', {iot_rag_text})`.
- On language change after completion, the result is re-translated via Google (L288-304).

**Weather fallback rule:** if the device topics include `WEATHER_API_FALLBACK` and the latest history point has temperature = 0 and humidity = 0, that point is replaced with the Open-Meteo values (L571-578).

**Manual default values:**

| Sensor | Default |
|---|---|
| Soil_Moisture | 50 |
| Ambient_Temperature | 25 |
| Soil_Temperature | 22 |
| Humidity | 60 |
| Soil_pH | 6.5 |
| Nitrogen_Level | 100 |
| Phosphorus_Level | 50 |
| Potassium_Level | 150 |
| Electrochemical_Signal | 600 |
| Salinity | 800 |
| TDS | 700 |
| Epsilon | 30 |

(L249-254)

**Sensor definitions** (12 sensors, L889-1014). Each has a key, history key, color logic and ranges:

| Sensor | historyKey | Logic | Ranges |
|---|---|---|---|
| Soil_Moisture | moisture | bell | redLow 20, yellowLow 40, green 70, yellowHigh 85, redHigh 100 |
| Ambient_Temperature | temperature | bell | 10 / 18 / 30 / 38 / 50 |
| Soil_Temperature | soil_temp | bell | 10 / 18 / 30 / 38 / 50 |
| Humidity | humidity | bell | 20 / 40 / 70 / 85 / 100 |
| Soil_pH | ph | bell | 4.5 / 5.5 / 7.5 / 8.5 / 14 |
| Nitrogen_Level | nitrogen | lowToHigh | red 50, yellow 120, green 300 |
| Phosphorus_Level | phosphorus | lowToHigh | 30 / 80 / 200 |
| Potassium_Level | potassium | lowToHigh | 80 / 180 / 400 |
| Electrochemical_Signal | ec | highToLow | green 0.5, yellow 2.0, red 3.0; value divided by 1000, unit mS/cm |
| Salinity | salinity | highToLow | 600 / 1200 / 3000 |
| TDS | tds | highToLow | 500 / 1000 / 2500 |
| Epsilon | epsilon | lowToHigh | 15 / 35 / 80 |

**Which sensors are shown** (L1016-1049):
- Manual mode: all 12.
- Live mode with `visible_keys`: only keys in `visible_keys` with a non-null value, excluding a 0 for keys in `ZERO_MEANS_ABSENT`.
- Otherwise: values that are not 0.

**Presence rules for the report payload** (`buildIotData` L53-66):
- Rename `Electrochemical_Signal` or `EC` to `Soil_Salinity`.
- Drop `Light_Intensity`, `Chlorophyll_Content`, `Chlorophyll`.
- Drop null and non-finite values.
- Drop a 0 for `Soil_pH, Electrochemical_Signal, Soil_Salinity, Salinity, TDS, Epsilon, Ambient_Temperature, Humidity`.

**Confidence:** `probabilities[{Healthy: 'Healthy', 'Moderate Stress': 'Moderate', 'High Stress': 'High'}[status]] * 100` (L70-77).

**History payload** (`buildIotHistory` L134-187): capped at 24 points, at most 8 metrics, `trend` computed from the first third vs the last third (±5%).

**Device imagery:** an Esri export at zoom 17, 1024 px, capped at 1024 px edge and 500 000 bytes, at most 4 devices kept (L189-227, L626-668).

**Report modules written:** `iot`, `weather` (`weather_data` with keys `location_name, latitude, longitude, temperature_c, relative_humidity_pct, precipitation_mm, rain_mm, cloud_cover_pct, wind_speed_kmh, solar_radiation_wm2, captured_at, source: 'open-meteo'`), `history`, `device_map`.

**Sections, in order:**
1. "Telemetry offline" chip (manual mode, no data)
2. `GlobalContextBar`
3. Empty states: no devices (live mode) → `hardwareIntegrationReq`/`noRegisteredSensors`; no device selected → `awaitingNodeSelection`
4. `DiagnosticsPanel`
5. Horizontal row of `SensorCard`s
6. Macro weather cards: temperature, humidity, rainfall, cloud cover, wind, solar
7. Historical charts per active sensor (AreaChart), interval select Live/Hours/Days/Weeks/Months/Years
8. `MacroWeatherChart`
9. `IoTMap`

### 7.1 SensorCard (`components/ui/SensorCard.js`) and GaugeChart (`components/ui/GaugeChart.js`)

**SensorCard:**
- The color class is derived from the sensor's logic and ranges; grey when NaN (L7-45).
- Manual mode: gauge + number input with −/+ buttons.
- Step per sensor: pH 0.1; EC 10; N, P, K 5; Salinity 10; TDS 10; everything else 1.
- Values are clamped at ≥ 0 except Ambient_Temperature and Soil_Temperature (L59-94).
- An empty input becomes '0' on blur.
- Live mode: gauge, plus a ping dot on Soil_Moisture when live.

**GaugeChart:**
- 180° arc with colored zones normalized to the max (green for lowToHigh, red for highToLow, redHigh for bell).
- Needle animated with easeOutCubic over 1000 ms.
- Tick labels need at least 18° spacing.
- Value shown with 2 decimals plus the unit.

### 7.2 MacroWeatherChart (`components/MacroWeatherChart.js`)

- **API:** `GET /weather-charts/{deviceId}?interval={Days|Weeks|Months}`. Response `{status: 'success', data: [{label, is_forecast, source: 'db'|'api', temperature_c, relative_humidity, precipitation_mm, cloud_cover_pct, wind_speed_kmh, solar_radiation_wm2}]}` (L80-100).
- **Errors:** 'No data returned from server.' / 'Failed to fetch weather data.'
- **Series:** 6 toggleable series; at least one must stay on (L104-111).
- **Chart:** forecast region shaded from the first `is_forecast` label; dashed "Now" line at the last historical point.
- **Arabic labels:** "Today", "Nov 06", "W/C Nov 06", "Nov 2026" are rendered in Arabic (L21-31).

### 7.3 IoTMap (`components/ui/IoTMap.js`)

- Esri tiles, fits bounds to devices that have coordinates (padding 50, maxZoom 18).
- SVG pin colored by index parity (accent / leaf).
- Permanent tooltip `device_name || "Sensor Node {id}"`.
- With no devices: the `t.iot.noDeviceLocation` placeholder.

### 7.4 DiagnosticsPanel (`components/DiagnosticsPanel.js`)

**Props:** `isStreaming, streamContent, thinkingContent, isThinking, isComplete, hasError, errorMessage, onRetry, onNewAnalysis, t, isRTL`. Labels come from `t.diagnostics.*`.

**Status:**
- `error` when `hasError`.
- When complete: `stress` if the text contains any of `stress, إجهاد, خطر, danger, warning, تحذير, مشكلة, problem, disease, مرض, deficiency, نقص`; otherwise `healthy`.
- `analyzing` while running.

(L91-98)

**UI:**
- Collapsible body; markdown rendering (`MarkdownText`).
- Thinking accordion: auto-expands while live, auto-scrolls unless the user scrolls up.
- Typing cursor while streaming.
- Retry and "New analysis" buttons.

---

## 8. ControlAutomationView (control tab, `views/ControlAutomationView.js`)

**Panels:** `manual` | `automation`. The header has a "Smart irrigation (ET₀)" button that opens `IrrigationPlanModal` (not covered).

**API calls:**

| Call | Details |
|---|---|
| `GET /control/actuators?user_id={userId}` | Fields `id, device_name, device_type (Pump|LED|RGB|Valve|Fan|Other), installed_location, state{power, r, g, b, brightness}, updated_at` (L473-478) |
| `GET /control/actuators/states/all?user_id={userId}` | → `states{[id]: {mqtt_feedback}}`. Polled every 5 s (L480-508) |
| `GET /control/schedules?user_id={userId}` | Fields `id, schedule_name, actuator_name, actuator_type/device_type, trigger_type (cron|threshold|ai), cron_expression, threshold_config (JSON string or object {sensor, operator, value, device_id}), action_payload (JSON string or object {action, duration_minutes}), is_active, ai_explanation` |
| `POST /control/actuators/{id}/command` | `{user_id, action: 'on'|'off'}`, or `{action: 'set_rgb', value: {r, g, b, brightness}}`, or `{action: 'set_brightness', value: 0-100}`. Then refetch states after 500 ms and actuators after 1000 ms, and dispatch `automation-changed`. The toggle updates optimistically and reverts on error (L567-581, L178-204) |
| `POST /control/schedules/{id}/toggle?user_id={userId}` | L584-590 |
| `DELETE /control/schedules/{id}?user_id={userId}` | No confirm dialog (L592-598) |
| `POST {BASE}/control/suggest-automation-stream` (raw fetch, SSE) | Headers `Content-Type: application/json`, `Authorization: Bearer ${localStorage.access_token}`. Body `{user_id, lang: isRTL ? 'ar' : 'en'}`. Dispatches `refresh-credits` before the request. Non-ok → "Failed to connect to AI engine" (L606-746) |
| `POST /control/schedules` (apply all AI suggestions) | Sequentially, for each rule: `{user_id, actuator_id, schedule_name || 'AI Schedule', trigger_type || 'cron', cron_expression || null, threshold_config || null, action_payload, is_active: true, ai_explanation: explanation.substring(0, 500)}` (L769-794) |
| `POST /control/schedules` or `PUT /control/schedules/{id}` | Builder modal save, payload + `user_id` (L796-811). Errors are shown in `suggestionError` |

**Suggestion SSE parsing:**
- Split each chunk by lines; handle `data: ...`; `[DONE]` stops.
- `delta.reasoning` → thinking.
- `<think>` / `</think>` handling as in IoTView.
- After the stream, parse JSON from a ```json fenced block, or a `{...}` containing `"machine_schedule"`, or the whole text. Expected keys: `machine_schedule[]` and `explanation`. Unparseable output → the whole text becomes the explanation.
- The explanation is shown translated via `translateText` on language change (L753-767).

**Actuator card:**
- ON when `state.power` is on/ON, or the MQTT feedback is `ON`, `1` or `on`.
- RGB actuators: R/G/B sliders 0-255 plus brightness 0-100, with Apply.
- LED actuators: brightness 0-100 with Apply.
- `ActuatorTimer` strip.

**Schedule list item:**
- Readable trigger text: cron → `⏰ HH:MM · days` (or "every day" for all 7); threshold → `📊 {metric label} {op} {value}`; anything else → `🤖 aiSuggested`.
- Action chip; duration chip; type chip.
- `ScheduleCountdown`.
- `ai_explanation`, clamped to 2 lines.
- Active switch, Edit (Clock icon), Delete.

**Report:**
- `control_automation` holds up to 20 actuators and 20 schedules; it is written only when the content signature changes.
- `ai_suggestions` holds at most 10.
- `control_ai_text` has `<think>` blocks and code fences stripped.

**Gating:** the Generate button is disabled while generating or when there are no actuators.

### 8.1 AutomationTimer (`components/AutomationTimer.js`)

**API:** `GET /control/automation-status`. Response:
- `server_time` (used to compute clock skew)
- `schedules[]`: `{id, actuator_id, trigger_type, is_active, next_run_at, action, last_status, last_error, threshold{sensor, label_ar, label_en, current, unit, operator, value, closeness 0..1, state: met|near|far|no_data}}`
- `actuators{[id]: {pending_off{at}, next_event{at, action, name}}}`

Polled every 20 s, ticks every 1 s, reloads on `automation-changed` (L11-39).

**`formatDuration`:** `Xd Xh` / `Xh Xm` / `MM:SS` (Arabic: `يوم`/`س`/`د`) (L41-52).

**ActuatorTimer:**
1. A pending OFF shows "Running - OFF in".
2. Otherwise the next event shows "Turns ON/OFF in" plus the name.
3. Plus the threshold rule with the highest closeness.

**RuleProximity:** progress bar `max(4, pct)%`; colors met = emerald, near = amber.

### 8.2 ScheduleBuilderModal (`components/ui/ScheduleBuilderModal.js`)

On open: `GET /control/sensor-devices?user_id={userId}` → `[{id, device_name, metrics[]}]` (L106-116).

**Fields:**

| Field | Rules |
|---|---|
| actuator | select, required (default: the first actuator) |
| schedule name | required (placeholder "e.g. Morning Watering") |
| trigger type | Time Schedule (`cron`) or Sensor Trigger (`threshold`) |

**Time schedule:**
- Frequency `once` | `recurring`. Choosing `once` clears the days.
- Day chips Mon…Sun.
- Hour: number, min 0, max 23. Minute: number, min 0, max 59. Defaults 8:00.

**Sensor trigger:**
- Source device: required.
- Metric: required; disabled until a device is chosen; auto-selects the device's first metric.
- Operator: `<`, `>`, `<=`, `>=`, `==`.
- Threshold: number, required, step 0.1.

**Execution profile:** action on/off; duration minutes (number, min 1, default 10).

**Metric labels** (EN/AR) for `soil_moisture, soil_temp, soil_ph, nitrogen_n, phosphorus_p, potassium_k, salinity, ec, ambient_temp, ambient_humidity` (L45-68). The language is taken from `document.documentElement.lang`.

**`compileCron`** (L9-22):
- once → `"{m} {h} * * *"`. This is daily; the server is expected to deactivate the rule after the first run.
- recurring → `"{m} {h} * * {sorted dow (Sun=0) joined by ','} or *"`.
- `parseCron` reverses it: a dow of `*` is read as `once`.

**Submit payload:**
- `{actuator_id: parseInt, schedule_name || "{triggerType} Rule", trigger_type, is_active: true, action_payload: {action, duration_minutes?: parseInt}}`
- plus `cron_expression`, or `threshold_config {sensor, operator, value: parseFloat, device_id: parseInt | null}`.

The modal closes on Escape. On phones it is a bottom sheet.

---

## 9. PaymentCheckout (billing tab, `components/PaymentCheckout.jsx`)

**API calls:**

| Call | Details |
|---|---|
| `GET /app-config` | → `instapay.phone` (default `+20 111 611 4118`) and `instapay.handle` (L82-86) |
| `GET /admin/payments/mine` | History: `[{id, amount, method, status: Pending|Approved|Rejected, date}]` (L80) |
| `POST /admin/payments/upload?amount={value}&method={InstaPay|BankTransfer}&sender_number={..}&reference_number={..}` | multipart field `file` (L98-119) |

**Method toggle:**
- `wallet`: InstaPay / Vodafone Cash. Shows the merchant number and handle with copy buttons; copying strips whitespace.
- `bank`: hard-coded bank details: NBE, account `1234567890123456`, recipient "GeoNutria Agricultural Solutions", IBAN `EG12 0003 0004 0000 1234 5678 901`.

**Step 2 fields:**
- Amount (EGP, number, min 1). The credits preview is `floor(amount * 10)` (`CREDITS_PER_EGP = 10`).
- Sender number (tel, placeholder `01xxxxxxxxx`).
- Reference (optional).
- Drag-and-drop file picker: accept `image/png, image/jpeg, image/webp, application/pdf`. The help text says "up to 8 MB", but the client does not check the size.

**Validation:**
- No file → `needFile`.
- `parseFloat(amount with non-digits stripped) <= 0` → `needAmount` (L99-101).

**Image shrink before upload** (L48-63): images (not GIF) larger than 900 KB are resized to a maximum edge of 1800 px and re-encoded as JPEG at quality 0.85.

**Status messages:** `sent` on success; on error, `e.message`.

---

## 10. AdminDashboardView (`views/AdminDashboardView.js`) and `components/admin/*`

**Visibility:** only when `isAdmin` (App.js:525, 726). `adminId = currentUserId`. Many endpoints pass `admin_id`/`user_id` as query or body in addition to the bearer token.

**Tabs, in order** (L1154-1163): overview, users, iot, actuators, approvals, tutorials, sponsored, aiSettings.

### Overview

`GET /admin/analytics?user_id={adminId}` → `total_users, revenue (shown as "$"), total_ai_runs`. Has a Refresh button.

### Users

**Directory:**
- `GET /admin/users?admin_id={adminId}` → `[{id, name, email, role ('Admin'|'Normal User'), ai_credits, is_verified, created_at}]`.
- Client-side search on name + email.
- Clicking a row: `GET /admin/users/{userId}/profile?admin_id={adminId}` → `{profile{id, name, email, mobile, role, created_at, subscription_plan, ai_credits, permissions}, logs[{id, action_type, created_at, feature_used, inputs_json, outputs_json}], files}`.

**Drill-down:**
- `PUT /admin/users/{id}/credits {admin_id, ai_credits}`. The input uses `parseInt || 0`.
- `PUT /admin/users/{id}/features {admin_id, features: permissions}`.
  - 12 features: "IoT Device Readings", "AI General Diagnosis", "Global Active Context", "Leaf Doctor", "Soil Analysis", "Crop Recommendation Engine", "Crop Yield Estimator", "Satellite Farm Analysis", "Aerial Palm Counting", "AI Consultant Smart Assistant", "Export Report", "Technical Support".
  - Each feature is `{state: 'credit_based'|'unlimited'|'blocked', cost}`. Defaults: `credit_based`, cost 5. The cost input is shown only for `credit_based` and is `parseInt || 0`, min 0 (L616-634, L707-736).
- Activity timeline: JSON inputs and outputs are rendered with image extraction. Image URLs are detected by `data:image`, an http(s) image extension, or `/static/uploads|outputs|satellite_plots/`. Images are rewritten to `https://geonutria.ai{path}` (L502-602).
- Drill-down strings are hard-coded English.

### IoT fleet (iot tab)

**Loading:** `GET /devices?user_id={adminId}` and `GET /admin/users?admin_id={adminId}`.

**Map:** Esri tiles, center [26.8206, 30.8025], zoom 6. Colored dot markers, colors indexed by `id % 6`. Clicking a marker while not editing: `GET /iot-history/{deviceId}` → `data` reversed, shown as a temperature/humidity line chart.

**Edit:**
- `GET /admin/devices/{id}/readings?admin_id={adminId}` → catalog `{config{topics{[topic]: {label, readings}}, alerts, alerts_enabled}, topics[{topic, live{key: val}}], known_readings[{key, ar, en}]}`.
- Save: `PUT /admin/devices/{id}` (existing) or `POST /admin/devices` (new). Payload `{admin_id, user_ids[] (multi-select of users), farm_id: parseInt, device_name, installed_location, latitude, longitude (set by map click only; the inputs are read-only), mqtt_topics[], sensor_config}`.
- Delete: `DELETE /admin/devices/{id}` with JSON body `{admin_id}`, after a confirm.
- Test: `POST /admin/test-mqtt {topics: [...], admin_id}` → `{status, results[{topic, payload}], message}`. An empty result list shows "No payloads arrived in 2.5s window."

**New-device defaults:** name "New Node" / "جهاز جديد", coordinates 30.095 / 31.315, `user_ids: [1]`, `farm_id: 1`.

**DeviceTopicsEditor** (`components/admin/DeviceTopicsEditor.js`):
- At most 3 topics (`MAX_TOPICS`).
- Each topic has `{topic (trimmed), label (max 60 chars), readings: null (= show all) | string[]}`.
- "Weather fallback" checkbox → adds `WEATHER_API_FALLBACK` to `mqtt_topics`.
- Reading choices: the live keys if any, else `known_readings`, else 14 defaults (L28-36).
- `topicsPayload` keeps the saved `alerts` and `alerts_enabled` (default true). An empty readings pick becomes `null` (L138-149).

### Actuators

| Call | Details |
|---|---|
| `GET /admin/actuators?admin_id={adminId}` | Fields `id, device_name, device_type, mqtt_publish_topic, latitude, longitude, assigned_user_ids` |
| `POST /admin/actuators` | `{admin_id, device_name (required), device_type (Pump|Valve|LED|RGB|Fan|Other), mqtt_publish_topic, mqtt_subscribe_topic, user_ids: [parseInt(user_id)] (required; alert pickUser), latitude/longitude parseFloat or null, installed_location}`. Response `{status: 'success', actuator_id}` → prepended to the list (L960-998) |
| `DELETE /admin/actuators/{id}?admin_id={adminId}` | After confirm |

Location can be set by map picker or manual entry.

### Approvals

| Call | Details |
|---|---|
| `GET /admin/payments/pending?admin_id={adminId}` | Fields `id, user{name, email}, amount, credits_requested, payment_method, sender_number, reference_number, payment_date, transfer_screenshot_path` |
| `PUT /admin/payments/{id}/status` | `{admin_id, status: 'Approved'|'Rejected'}`. Reject asks for confirmation first. The item is removed from the list on success |

**ReceiptViewer** (`components/admin/ReceiptViewer.js`): raw `fetch GET {BASE}/admin/payments/{id}/receipt` (the token is added by the wrapper) → blob → object URL. PDFs render in an iframe, everything else as an image. Has a download link. 404 → "Receipt not found."

### Content managers (`components/admin/AdminContentManagers.js`)

**TutorialsManager:**

| Call | Details |
|---|---|
| `GET /tutorials` | List |
| `POST /tutorials` / `PUT /tutorials/{id}` | Body `{screen_key, title_ar, title_en, summary_ar, summary_en, steps_ar, steps_en, video_url (trimmed or null), is_active, sort_order: Number||0}` |
| `POST /tutorials/{id}/video` | multipart `file`; accept `video/mp4,video/webm`; label says "80 MB"; allowed only after the first save; response `video_url` |
| `DELETE /tutorials/{id}` | After confirm |

- `screen_key` options: dashboard, control, irrigation, crops, yield, satellite, pesticide, advanced_ai, billing, accounting, profile, vermicompost, export, admin.
- Steps are edited one per line. The list response arrives as arrays and is joined with `\n` for editing.
- Save is disabled unless both titles are non-empty.
- A video preview is shown only for `/static/` URLs.

**SponsoredManager:**

| Call | Details |
|---|---|
| `GET /admin/sponsored` | List |
| `POST` / `PUT /admin/sponsored/{id}` | `{name_ar, name_en, brand, category, description_ar, description_en, keywords, link_url (trimmed or null), priority: Number||0, is_active}` |
| `POST /admin/sponsored/{id}/image` | multipart `file`, accept png/jpeg/webp |
| `DELETE /admin/sponsored/{id}` | After confirm |

- Categories: fertilizer, pesticide, seeds, irrigation, equipment, other.
- Save requires both names.
- The "Open link" button appears only when the link matches `^https://`.

**AISettingsPanel:**
- `GET /admin/ai-settings` and `PUT /admin/ai-settings`.
- Fields: `premium_ai_enabled`, `premium_ai_model`, `premium_ai_cost: Number||0` (min 0), `instapay_handle`, `instapay_phone`.
- The response replaces the form.

---

## 11. ValidatedInput and the smart ranges (`components/ui/ValidatedInput.js`, `utils/validationRules.js`)

**ValidatedInput:**
- Validates on value change once touched or non-empty, using `validateField(name, value, lang)`.
- Border and icon by status: error = rose, warning = amber, valid + touched = emerald.
- Number inputs block the keys `e`, `E`, `+`, `-` (L72-77).

**`SMART_RANGES`** (validationRules.js:9-85). Each entry has `{min, max, warnLow, warnHigh, unit}` plus en/ar error and warning messages:

| Range | min / max | warnLow / warnHigh | Unit |
|---|---|---|---|
| pH | 0 / 14 | 3 / 10 | |
| temperature | −10 / 60 | 0 / 50 | °C |
| humidity | 0 / 100 | 5 / 98 | % |
| nitrogen, phosphorus, potassium | 0 / 800 | – / 600 | mg/kg |
| soilMoisture | 0 / 100 | 5 / 95 | % |
| ec | 0 / 20 | – / 10 | dS/m |
| rainfall | 0 / 5000 | – / 3000 | mm |
| duration | 1 / 1440 | – / 720 | min |
| mobile | length 7-15 | | |

**`FIELD_TO_RANGE`** (L88-102) maps field keys to ranges: `N/P/K`, `temp/Temperature`, `hum/Humidity`, `ph/pH`, `Rainfall/rainfall`, `moisture/Soil_Moisture`, `ec/Electrochemical_Signal`, `ambient_temp/Ambient_Temperature`, `soil_temp/Soil_Temperature`, `nitrogen/Nitrogen_Level`, and so on, plus `duration_minutes`.

**`validateField`** (L138-176):
- Unknown key or empty value → valid.
- NaN → 'Please enter a valid number.' / 'يجب إدخال رقم صالح.'
- Out of range → the error message.
- Below warnLow or above warnHigh → the warning message.

**Other helpers:** `sanitizeNumeric` (keeps `0-9 . -`), `isFormValid` (no field in error), `computeAge`.

---

## 12. Defects worth knowing before porting (do not copy blindly)

1. **Wrong Tooltip in the admin fleet map:** `AdminDashboardView.js:8` imports `Tooltip` from recharts, but L277 uses `<Tooltip permanent>` inside a leaflet `Marker`. The intended permanent device label most likely does not render.
2. **Missing labels in the control diagnostics panel:** `ControlAutomationView.js:994` passes `t={tc}` (= `t.control`) to `DiagnosticsPanel`, which reads `t.diagnostics.*`, so its labels are probably empty unless `control.diagnostics` exists. The grep showed no such key.
3. **Two password rules:** `ProfileView.js:237` uses ASCII `/[A-Za-z]/` and `/\d/`, while sign-up and reset use Unicode `\p{L}` and `\p{Nd}`. Arabic-letter passwords pass on sign-up but are rejected when changing the password in the profile.
4. **Confidence key mismatch:** IoTView's on-screen confidence uses `probabilities[status]` (L1062), but the report uses the mapped key (L70-77). For "Moderate Stress" and "High Stress" the on-screen value shows 0.
5. **Silent block on company name:** OnboardingWizard returns with no message when Company is chosen and the company name is empty (L181). In practice the HTML `required` attribute catches it first.
6. **"Once" is daily:** ScheduleBuilderModal compiles "once" to a daily cron. It relies on the server to deactivate the rule. `parseCron` reads any `*` day-of-week as "once".
7. **Bearer header from the legacy key:** ControlAutomation's SSE call reads `localStorage.access_token` explicitly. The wrapper does not override a non-empty Bearer header.
8. **Leftover default IDs:** `fetchData` in IoTView falls back to device id 1. AdminDashboardView defaults `adminId = 1`, and the device form defaults to `user_ids [1]` and `farm_id 1`.
9. **Client-side file limits are not enforced:** the profile photo, media upload and receipt upload have no size checks (the receipt UI claims 8 MB; tutorials claim 80 MB).
10. **Profile fields with no UI:** `crop_category` is always `'Cereal'`; `water_consumption` and tree `area`/`age` are sent as 0.
11. **Hard-coded production host:** the admin timeline rewrites image URLs to `https://geonutria.ai` (L510-530).
12. **Raw fetches rely on the global wrapper:** the RAG stream, the suggestion stream, ReceiptViewer and push-unsubscribe call `fetch` directly. In Flutter, the same Authorization, Accept-Language, credits-header and 401/402 handling must cover these calls too, including SSE.

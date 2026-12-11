# Shared contract for the parity work

Read this before changing any feature. The goal is a 1:1 port of `server-frontend/app/src` (React), with `server-backend/` as the API contract. **Never edit anything outside `mobile/`.** Specs for each screen are in `web-spec-A-core.md` and `web-spec-B-ai.md`. When a spec and the web source disagree, the **web source wins**: read `D:\work\app.geonutria.ai\server-frontend\app\src\...` directly. Check request and response shapes against `D:\work\app.geonutria.ai\server-backend\routers\*.py` and `schemas.py`.

## Foundation (already built; use it, don't duplicate it)
- **HTTP: `ApiClient`** (`lib/core/network/api_client.dart`)
  - Methods: `get/post/put/patch/delete(path, body:, query:)`, `upload(path, files:, fields:, query:)`, `uploadMany(...)` (repeated `files` fields), `getBytes`, `postPdf`.
  - **`streamSse(path, body:)`** → `Stream<SseEvent>` with `content`, `reasoning`, `meta` (the `geonutria` object), `error`, and `<think>` splitting (web `readSSE`). `streamChatTokens` is a thin adapter over it.
  - The client already attaches `Authorization: Bearer` and `Accept-Language`. It turns `X-Credits-*` headers into credit updates, signs the user out on 401 and opens the paywall on 402 (throwing `InsufficientCreditsException`).
  - **Never deduct credits on the client**: no `onCreditsSpent` guesses. Balances refresh automatically from response headers, and after every SSE stream.
  - Keep sending `user_id` where the web does. The server checks it against the token.
  - `api.wsUrl('/support/ws/$uid')` builds the WebSocket URL with `?token=`. `api.authHeaders` gives headers for raw image loads.
- **Events: `AppEvents`** (`lib/core/network/app_events.dart`). Use `AppEvents.emit(...)` and `AppEvents.on<T>(...)` for `CreditsUpdated`, `RefreshCredits`, `SessionExpired`, `ActiveFarmChanged`, `ContextChanged`, `AutomationChanged`, `FarmsChanged`, `ProfileUpdated`, `OpenSupport`, `NavigateTab`.
- **Strings:**
  - Exact web text in both languages: `context.wt('section.key')` and `context.wtMap('section.map')` (`lib/core/localization/web_t.dart`). The source is the web `translationService.js`, exported verbatim to `assets/data/web_translations.json`.
  - Strings the web keeps inline in a component (`TXT = {ar, en}`): `context.l('English', 'عربي')`, copying the web wording.
  - **Do not edit `app_strings.dart` or `ui_labels.dart`** (shared; edits from several agents would conflict).
  - `context.isArabic` gives the current language. `AppLang.current` (`'ar'`/`'en'`) is the value to send as `lang` in AI requests.
- **Validation** (`lib/core/validation/validation_rules.dart`), ported verbatim from `validationRules.js`:
  - `validateField`, `isFormValid`, `validateMobile`, `sanitizeMobile`, `computeAge`
  - `passwordOk`, `profilePasswordOk`, `isEmail`, `authErrorText`
  - `parseNum` / `normalizeDigits` (accept Arabic digits)
- **Widgets** (`lib/core/widgets/`):
  - `ValidatedNumberField(fieldKey:, controller:, label:)` and `PasswordRulesView(value:)`
  - `DiagnosticsPanel(...)`: the streamed result card
  - `GlobalContextBar(hideCropFields:)`: the farm context bar
  - Existing: `AppMap`, `MapLocationPicker`, `pickImage`, `PickedImage`, `DataUriImage`, `LoadingView` / `ErrorView` / `EmptyView`
- **Farm context: `FarmContextCubit`** (`lib/core/context/farm_context.dart`), provided by the shell.
  - `state.values`, `state.v(key)`, `state.asRequestContext` (send as `context` to AI endpoints), `state.activeFarmId`, `setActiveFarm`, `setValue`, `setDefaultFarm`, `reload`.
  - `ContextOptions.load(api)` for option labels.
  - The old `AnalysisContextStore` and `features/farm_context/global_context_bar.dart` are **deprecated**: migrate your feature off them.
- **Other utilities:**
  - `AppConfig.load(api)` (`/app-config`: premium AI flag and costs, satellite AI cost, InstaPay)
  - `TextTranslator.translate(text, lang)`: re-translate AI answers when the language changes, as the web does
  - `image_guards.dart`: `capDataUrl`, `capBytes`, `compressImage` (1 MB / 1600 px), `shrinkReceipt`, `sniffImageMime`
  - `stripThink` (in `sse.dart`)
- **Theme:** `Theme.of(context).colorScheme` plus `context.palette` (`accent`, `leaf`, `accentSoft`…). Don't hard-code `0xFFC47A2C`.
- **Auth:** `context.read<AuthCubit>().state` has `userId`, `isAdmin`, `aiCredits`, `teamCredits`, `name`, `picture`, `defaultFarmId`, `hasPassword`, `isGoogle`.
- **Report data:** `context.read<ApiClient>().reports` (`ReportStore`). Keep writing the same module data the web writes through `commitModule` (see spec §0.3) if the existing store already supports that section.

## Screen contract (the shell imports these exact names; keep constructors parameterless)
| Tab id | File | Class |
|---|---|---|
| dashboard | `features/dashboard/ui/dashboard_screen.dart` | `DashboardScreen` |
| control | `features/control/ui/control_screen.dart` | `ControlScreen` |
| irrigation | `features/water_irrigation/water_irrigation_screen.dart` | `WaterIrrigationScreen` |
| crops | `features/crop_advisor/crop_advisor_screen.dart` | `CropAdvisorScreen` |
| yield | `features/yield_predict/yield_screen.dart` | `YieldScreen` |
| satellite | `features/satellite/satellite_screen.dart` | `SatelliteScreen` |
| pesticide | `features/pesticide/pesticide_screen.dart` | `PesticideScreen` |
| advanced_ai | `features/advanced_ai/advanced_ai_screen.dart` | `AdvancedAiScreen` |
| billing | `features/billing/billing_screen.dart` | `BillingScreen` |
| accounting | `features/accounting/ui/accounting_screen.dart` | `AccountingScreen` |
| vermicompost | `features/vermicompost/vermicompost_screen.dart` | `VermicompostScreen` |
| admin | `features/admin/ui/admin_screen.dart` | `AdminScreen` |
| profile | `features/profile/ui/profile_screen.dart` | `ProfileScreen` |
| leaf | `features/leaf_doctor/leaf_doctor_screen.dart` | `LeafDoctorScreen` |
| consultant | `features/consultant/consultant_screen.dart` | `ConsultantScreen` |
| my_devices | `features/devices/ui/my_devices_screen.dart` | `MyDevicesScreen` (kept; shown under More) |

Overlays the shell calls:
- `showExportReportSheet(BuildContext context)` in `features/report/export_report_sheet.dart`
- `openSupportChat(BuildContext context, {String? mode, int? userId})` in `features/support/support_chat.dart`
- `showHelpGuide(BuildContext context, String tabId)` in `features/help/help_guide_sheet.dart`
- `PaywallPopup` (existing)

Screens are shown inside the shell's `Scaffold` body, so **they must not add their own `AppBar`**. A `Scaffold` without an app bar is fine. Each screen is created once and kept alive.

## Verification
Run `flutter analyze lib/features/<your folders>` from `D:\work\app.geonutria.ai\mobile`, with `export DART_VM_OPTIONS="--old_gen_heap_size=2048"` (bash) first. Fix every **error** and warning. Pure style "info" lines can stay. **Do not** run `flutter build`, `flutter run` or `pub upgrade`, and do not add dependencies; available packages are listed in `pubspec.yaml`. If the analyzer fails with an out-of-memory error, wait a minute and retry.

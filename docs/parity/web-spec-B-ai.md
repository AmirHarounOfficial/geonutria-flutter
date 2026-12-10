# GeoNutria web: spec of the AI views and shared components for the Flutter port

All paths below are relative to `D:\work\app.geonutria.ai\server-frontend\app\src\`. Line numbers are `file:line`. Nothing was edited.

---

## 0. Behaviour shared by every screen

### 0.1 API layer (`services/apiService.js`)
- **Base URL:** `API_BASE = process.env.REACT_APP_API_URL || "/api"` (apiService.js:14). Every path below is relative to this base.
- **Token:**
  - The token is stored in localStorage under `gn_token`, and mirrored to `access_token` (16, 25-33).
  - A global fetch wrapper (`installAuthFetch`, 121-144) adds `Authorization: Bearer <token>` to every API request. It also adds `Accept-Language` when the request has none: `en` if `<html lang="en">`, otherwise `ar` (47, 132).
  - Raw `fetch()` calls in the views therefore also get auth, even when they don't set it.
- **Response meta (`publishResponseMeta`, 61-85):**
  - Headers `X-Credits-Remaining` and `X-Team-Credits` → event `credits-updated {ai_credits, team_credits, charged=X-Credits-Charged}`.
  - **401** (when a token exists) → event `session-expired`. App logs the user out and shows the toast "Your session ended. Please sign in again." (App.js:208-211).
  - **402** → event `credits-depleted`. App opens `PaywallPopup` (App.js:200). This fires globally for every API call, raw fetch included.
- **Streamed charges (`watchChargedStream`, 90-119):** if the response is `text/event-stream` and `X-Credits-Charged` is non-zero, `refresh-credits` fires 300 ms after `[DONE]` or the end of the stream. App re-fetches the balance on `refresh-credits` and on window focus (App.js:207, 218).
- **`ApiService.request` (190-217):**
  - JSON body gets `Content-Type: application/json`. FormData is sent raw (`isFormData=true`).
  - Network failure throws an error with status 0. Messages: AR "تعذر الاتصال بالخادم. تأكد من الإنترنت وحاول مرة أخرى." / EN "Could not reach the server. Check your connection and try again."
  - A non-OK response throws `errorFromResponse`:
    - `detail` string → that string.
    - `detail` array → the `msg` values joined with "; ".
    - otherwise `message`, or the first 300 chars of the body, or "Request failed (HTTP n)".
  - 204 → `null`. JSON content-type → parsed JSON. Anything else → text.
- **`assetUrl(path)`** (172-176): returns `path` unchanged when it starts with http/data/blob; otherwise `BASE_URL + path`.
- **`wsUrl(path)`** (179-185): `ws(s)://host/<base>/<path>?token=<urlencoded token>`.
- **`postPdf(endpoint, data)`** (302-325):
  - POST with headers `Content-Type: application/json` and `Accept: application/pdf`.
  - Fails unless the response is OK with content-type `application/pdf`. The failure message comes from `describePdfFailure` (234-300):
    - JSON `detail` string → "The server could not build the PDF (HTTP s): …"
    - JSON `detail` array → "The server rejected the report data (HTTP s): loc: msg; …" (up to 5 entries)
    - JSON with OK status → "server returned report data instead of a PDF…"
    - HTML → "returned an HTML page…" if OK, otherwise "returned an error page (HTTP s)…"
  - An empty blob throws "The server returned an empty PDF file. Please try again."
- **Active farm (`services/activeFarm.js`):**
  - `getActiveFarmId()` returns the in-memory value. It is persisted in localStorage as `gn_active_farm_<userId|anon>`.
  - Each change dispatches `active-farm-changed`.
- **Text translation (`TranslationService.translateText`, translationService.js:1592-1610):**
  - Splits the text on `\n`. Each non-empty line goes to a public, unauthenticated Google endpoint: `GET https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=<lang>&dt=t&q=<urlencoded line>`.
  - Result is `json[0].map(i=>i[0]).join('')`, then `** x **` is normalised to `**x**`.
  - On any error the original text is returned.
  - `getTranslation(lang)` falls back to `en`.

### 0.2 Global events (window CustomEvents)
| Event | Effect |
|---|---|
| `refresh-credits` | Refetch the credit balance. |
| `credits-updated` | Update the balance from headers. |
| `credits-depleted` | Open the paywall. |
| `session-expired` | Log out. |
| `active-farm-changed` | GlobalContextBar and NewAIView reload context. |
| `context-changed` | Same as above. Its `detail.source` is the bar instance id. |
| `automation-changed` | AutomationTimer reloads. |
| `open-support` | `detail.mode='bot'`, or `detail.userId` for admins. |
| `profile-updated` | Merge into the profile. |

### 0.3 Report data contract (`utils/reportMarkers.js`)
- `commitModule(setReportData, moduleId, fields, ok=true, error=null)` (44-54) merges `fields` into the global `reportData`. In the same state update it sets `module_runs[moduleId] = {ran:true, ran_at: ISO now, ok:Boolean(ok), error: error||null}`.
- `markRun` (23-32) writes the marker only.
- `hasRun` (57-60).
- Module IDs used:

| Module ID | Producer |
|---|---|
| `consultant` | AIConsultantView |
| `advanced_ai` | NewAIView |
| `satellite` | SatelliteView |
| `leaf` | LeafDoctorView |
| `soil`, `crop` | CropRecommendView |
| `yield` | YieldPredictionView |
| `accounting` | AccountingView |
| `iot`, `weather`, `history`, `device_map`, `control` | IoTView / ControlAutomationView (other agent) |

### 0.4 Shared utils

**`utils/sseStream.js` — `readSSE(response, onEvent)` (16-103)**
- Throws "Response has no readable body" when there is no body.
- Decodes UTF-8 with `stream:true` and buffers. It splits on `\n\n` and keeps the trailing partial block (92-94).
- In each block, lines are trimmed. Empty lines and lines starting with `:` are skipped, as are lines not starting with `data:`. The payload is `line.slice(5).trim()` (78-85).
- Payload handling (45-76):
  - `[DONE]` → `{done:true}`
  - non-JSON → ignored
  - `obj.error` → `{error: obj.error.message || String(obj.error)}`
  - `obj.geonutria` → `{meta: obj.geonutria}`
  - `choices[0].delta.reasoning` → `{reasoning}`
  - `choices[0].delta.content` → routed through the think-splitter
  - `choices[0].message.content` → think-splitter
  - top-level `obj.content` string → think-splitter
- Think-splitter (26-43): a stateful `inThink` flag that survives across tokens. Text inside `<think>…</think>` is emitted as `{reasoning}`; everything else as `{content}`.
- After the stream ends it flushes the remaining buffer, then dispatches `refresh-credits` (98-102).

**`utils/aiParsers.js`**
- `stripThink(text)` (14-21) removes `<think>…</think>`, an unterminated `<think>…` running to the end, and fenced ``` blocks, then trims.
- `parseCropRecommendations(md)` (62-100) returns at most 5 `{crop, confidence}` items:
  - Table rows `|…|` use the first cell; the separator row `^[-: ]+$` is skipped.
  - List lines match `^\s*(\d+[.)]|[-+•])\s+`.
  - `cleanName` (24-38) strips `** __ * _ \` |`, a leading `1.`/`1)`, a leading bullet, everything after `:` or `：`, a trailing `(…digit…)`, and trailing confidence forms such as "- 88%", "with 88% confidence", "87/100", or the Arabic "ثقة".
  - A name is rejected if it is empty, longer than 40 chars, more than 4 words, or exactly one of `crop|recommendation|name|confidence|rank|suitability` (case-insensitive). Duplicates are removed case-insensitively.
  - `extractConfidence` (41-55) tries `(87%)`, then `87 %`, then `87/100`. The value must be 0–100 and is rounded to 2 decimals; otherwise 0.
- `parseYieldRange(md)` (106-151) returns `{low, high, unit}` or `null`:
  - Number pattern: `(?:\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.\d+)?`.
  - Unit words: `kg/acre | kg/hectare | kg/ha | kg | كجم | كيلو`.
  - Range: `num (-|–|—|to|إلى) num unit` → low = min, high = max. Otherwise a single scalar `num unit` → low = high = value.
  - Unit normalisation: contains `acre` → `kg/acre`; contains `hectare` or `ha` → `kg/ha`; else `kg`.

**`utils/imageGuards.js`**
- Constants (11-17):

| Constant | Value | Applies to |
|---|---|---|
| `MAX_IMAGE_EDGE_PX` | 1280 | photos |
| `MAX_IMAGE_BYTES` | 700000 | decoded bytes per photo |
| `MAX_SAT_IMAGE_EDGE_PX` | 900 | satellite bands |
| `MAX_SAT_IMAGE_BYTES` | 400000 | per satellite band |
| `MAX_MAP_IMAGE_EDGE_PX` | 1024 | device map tiles |
| `MAX_MAP_IMAGE_BYTES` | 500000 | per device map tile |
| `MAX_TOTAL_IMAGE_BYTES` | 12000000 | whole payload |

- `dataUrlBytes` (20-30): `floor(len*3/4) - padding`.
- `capDataUrl(dataUrl, {maxEdge=1280, maxBytes=700000, mime='image/jpeg'})` (48-95):
  - Returns null unless the input starts with `data:image`.
  - Returns the input unchanged if its longest edge ≤ maxEdge and its bytes ≤ maxBytes.
  - Otherwise scale = min(1, maxEdge/longest). It tries JPEG quality 0.72, 0.60, 0.50, 0.42; a 5th attempt multiplies scale by 0.75 at q 0.42.
  - Fills white before drawing (JPEG). Returns the first result under maxBytes, else null.
- `enforceImageBudget(payload)` (117-176):
  - While the total exceeds 12,000,000 bytes, it drops images in this order:
    1. `old_*` non-RGB satellite maps
    2. device_imagery index ≥ 1
    3. advanced_ai attachments
    4. `old_*` RGB maps
    5. `new_*` non-RGB maps
  - A dropped satellite entry becomes `{…, map:null, unavailable:true}`; a dropped device becomes `{…, image_base64:null, unavailable:true}`; attachments are set to null, then filtered out.
  - Never dropped: the leaf photo, the soil photo, `new_rgb`, and device[0].
  - Returns `{payload, dropped: ["satellite:key" | "device_imagery:i" | "advanced_ai.attachment:i"]}`.

**`utils/helpers.js`**
- `fileToBase64` (2-7): FileReader → data URL.
- `openImageInNewTab(e, b64)` (10-29): converts a data URI to a blob URL and opens it.
- `compressImageToCanvas(file, maxSizeMB=1)` (32-74):
  - If file.size ≤ maxSizeMB×1024×1024, returns the raw base64.
  - Otherwise resizes so the longest side ≤ 1600 px (aspect kept) and returns JPEG at quality 0.8.

**`utils/validationRules.js`** (used by `ValidatedInput`)
- `SMART_RANGES` (9-85):

| Range | min | max | warnLow | warnHigh |
|---|---|---|---|---|
| pH | 0 | 14 | 3 | 10 |
| temperature | -10 | 60 | 0 | 50 |
| humidity | 0 | 100 | 5 | 98 |
| nitrogen / phosphorus / potassium | 0 | 800 | — | 600 |
| soilMoisture | 0 | 100 | 5 | 95 |
| ec | 0 | 20 | — | 10 |
| rainfall | 0 | 5000 | — | 3000 |
| duration | 1 | 1440 | — | 720 |
| mobile | 7 digits | 15 digits | — | — |

  Each range carries `errorMsgEn/Ar` and `warnMsgEn/Ar` strings, verbatim in the file.
- `FIELD_TO_RANGE` (88-102):
  - N/P/K → nitrogen/phosphorus/potassium
  - temp, Temperature, ambient_temp, soil_temp, … → temperature
  - hum, Humidity → humidity
  - ph, pH → pH
  - Rainfall, rainfall → rainfall
  - moisture, Soil_Moisture → soilMoisture
  - ec, Electrochemical_Signal → ec
  - duration_minutes → duration
- `validateField(key, value, lang)` (138-176):
  - Empty → valid.
  - NaN → error, EN "Please enter a valid number." / AR "يجب إدخال رقم صالح."
  - Outside min/max → error. Below warnLow or above warnHigh → warning.
- `components/ui/ValidatedInput.js`:
  - Runs `validateField(name, value)` whenever the field has been touched or is non-empty.
  - Border colour by status: rose for error, amber for warning, emerald for valid-and-touched. The message is shown under the field.
  - Blocks typing `e E + -` in number inputs (72-77).
  - **Validation is display-only: no screen blocks submit on an error.** `isFormValid` is used only in ProfileView.

### 0.5 `components/DiagnosticsPanel.js` (result card used by Crop, Soil, Yield)
- **Props:** `isStreaming, streamContent, thinkingContent, isThinking, isComplete, hasError, errorMessage, onRetry, onNewAnalysis, t, isRTL`. Strings come from `t.diagnostics`.
- **Header:** title `dt.title`. Sub-label `dt.liveStreaming` while streaming, `dt.analysisComplete` when complete, else `dt.statusAnalyzing`.
- **Status badge (90-98):**
  - `hasError` → error.
  - Complete and the lower-cased text contains any of `stress, إجهاد, خطر, danger, warning, تحذير, مشكلة, problem, disease, مرض, deficiency, نقص` → `stress` (`dt.statusStress`).
  - Otherwise `healthy` (`dt.statusHealthy`). While running: `analyzing`.
- **Buttons:** "New analysis" (`dt.newAnalysis`) shown only when complete; an expand/collapse chevron (default expanded).
- **Error state:** `dt.errorTitle`, then `errorMessage || dt.errorDesc`, and a Retry button (`dt.retryBtn`) that calls `onRetry`.
- **Body:**
  - Thinking accordion: auto-expands while live; label `dt.thinkingLive` / `dt.thinkingDone`; max height 60 (240px); auto-scrolls unless the user scrolled up more than 15px from the bottom.
  - Markdown body (MarkdownText), max height 70vh, auto-scrolls while streaming, with a blinking cursor.
  - Footer `dt.poweredBy` when complete.
- Known EN values: statusHealthy "Normal — No Stress", statusStress "Stress Detected", errorDesc "Could not connect to the AI diagnostic service. Please try again.", retryBtn "Retry Analysis" (translationService.js:550-566).

### 0.6 `components/GlobalContextBar.js` (farm context bar used by Crop, Yield, Pesticide)
- **Fields (EMPTY, 18):** cropType, cropVariety, location, season, irrigationType, waterQuantity, soilType, analysisDepth.
  - `FARM_KEYS` (saved per farm on the server): cropType, cropVariety, location, irrigationType, waterQuantity, soilType.
- **Local storage:** key `geonutria_global_context`. Saved on every change (36-40, 258). Initial state is read from it (210-213).
- **Load (220-247):**
  - `GET /context/me?lang=<ar|en>[&farm_id=<activeFarmId>]`. Identical in-flight URLs are de-duplicated (21-28).
  - From `res.effective` it takes the FARM_KEYS, plus `season` and `analysisDepth`.
  - Reloads on `active-farm-changed` and on `context-changed`, ignoring events whose `detail.source` is its own instance id.
- **Save, debounced 700 ms (257-285).** Skipped if the change came from the server or nothing has loaded yet.
  - If there is an active farm and a FARM_KEY changed: `PUT /context/farm/{farmId}` with body `{context: {<non-empty FARM_KEYS>}}`.
  - If analysisDepth changed: `PUT /context/prefs` with `{analysisDepth: value || 'standard'}`.
  - If season changed: `PUT /context/prefs` with `{seasonMode:'manual', season}` when a season is set, or `{seasonMode:'auto'}` when cleared.
  - After all jobs succeed it dispatches `context-changed {source}`.
- **Rules (290-297):**
  - Changing cropType clears cropVariety.
  - Choosing irrigationType sets waterQuantity from `WATER_BASELINES`: drip 25, sprinkler 35, flood 50, pivot 30 (m³/feddan/week).
- **Options:** taken from `t.globalContext` dictionaries — crops, `varieties[crop]`, locations, seasons, irrigationTypes, soilTypes, analysisDepthOptions.
  - These comboboxes allow free-text entry ("Create:" / "إضافة:"): crop, variety, location.
  - Variety is disabled until a crop is chosen.
  - Water quantity is a number input, min 0, step 0.5, with unit `gc.waterUnit`.
- **Toggle row:** collapsed by default. The badge shows `filledCount/8`. Prop `hideCropFields` hides crop and variety (CropRecommend uses it).

---

## 1. AIConsultantView (`views/AIConsultantView.js`) — "AI Command Center"
**Props:** t, isRTL, reportData, lang, setReportData. Strings come from `t.consultant.*`.

### 1.1 UI
- **Full-screen loading overlay** (255-276) while loading with an empty history.
  - If `customLoadingText` is set: title "High Traffic Alert" plus that text.
  - Otherwise `t.consultant.loadingTitle`, `analyzing`, `connecting`.
- **Header** (279-309): title and subtitle; a Retry button (RefreshCw, disabled while loading) that calls `startAnalysis`; a "Working" pill (`processing`) while loading.
- **Setup screen** (shown when history is empty and not loading, 313-466):
  - A banner.
  - Toggle `includeUserInfo` ("User Profile"). Toggle `includeMacroWeather` ("Macro Weather").
  - Selects, each with a "None" option and items `{id, name}` from the options endpoint: devices ("IoT Sensors"), soil_scans, leaf_scans, crop_recs, yield_preds, satellites, aerial_palms.
  - Button `t.consultant.startBtn` ("Analyze Life & Sensors").
- **Chat** (468-495):
  - The first user message (index 0) is replaced in the UI by "Data parameters selected. Requesting comprehensive synthesis..." / AR "تم سحب الـبيانات وتجهيزها للتحليل..".
  - An assistant message whose content is exactly "The server is currently experiencing high traffic. Please try again later." renders as a red alert box.
  - Otherwise assistant messages render as markdown.
- **Typing dots** while loading with a non-empty history.
- **Bottom command bar** when the history is non-empty: text input (Enter sends) and a Send button (disabled while loading or when the input is empty). Placeholder `t.consultant.placeholder`.
- **Toasts:** auto-dismiss after 4 s (61-65).

### 1.2 API
1. `GET /ai-consultant/options` on mount (42). Reads `devices, leaf_scans, soil_scans, crop_recs, yield_preds, satellites, aerial_palms` (each `[{id, name}]`). Errors are swallowed.
2. `POST /ai-consultant/start` (141). Body:
   ```
   {history:[{role,content}], lang: lang || (isRTL?'ar':'en'),
    include_user_info, include_macro_weather,
    selected_device_ids:[Number]|[], selected_leaf_scans:[], selected_soil_scans:[], selected_crop_recs:[],
    selected_yield_preds:[], selected_satellites:[], selected_aerial_palms:[]}
   ```
   Each `selected_*` array holds at most one id. If the response has no `task_id` it throws "Failed to start AI task". After a successful start it dispatches `refresh-credits`.
3. **Polling** `GET /ai-consultant/status/{task_id}` (163):
   - Every 3000 ms, up to 60 attempts (180 s).
   - `status === "completed"` → return `answer`. `"failed"` → throw `error || "AI Task Failed"`. Anything else keeps polling.
   - At attempt 5 it sets the custom loading text: EN "The AI servers are processing your complex data. This may take up to a minute..." / AR "جاري المعالجة. يرجى الانتظار بينما نقوم بالتحليل في الخلفية...".
   - On timeout it returns the sentinel `"AI_ERROR_TIMEOUT"`.
4. Assistant messages are re-translated with `TranslationService.translateText` when the language changes (87-113). Each message keeps `originalContent`/`originalLang`; the original is restored when switching back.

### 1.3 Rules and error messages
- The first prompt is fixed (115-122): EN "Please analyze my selected farm data and provide a detailed report." / AR "يرجى تحليل بيانات مزرعتي المحددة وتقديم تقرير مفصل."
- `fetchWithAutoRetry` (184-193) on any error:
  - Toast EN "Servers are under high load or an error occurred. Please try again." / AR "الخوادم عليها ضغط حالياً. يرجى المحاولة مرة أخرى."
  - Returns the string "AI Connection Error. Please try again."
- `startAnalysis` (195-218): if the answer is the timeout sentinel, the connection-error string, or contains "high traffic", it shows the toast "Connection failed after multiple retries. Please try again later." / AR "فشل الاتصال بالخادم بعد المحاولات. يرجى المحاولة لاحقاً." and clears the history.
- `sendMessage` (225-251):
  - Requires a non-blank input.
  - Sends the whole history (the server does not keep it).
  - On the timeout sentinel it shows the toast "Connection failed after 1 minute of retries…" and restores the previous history and input. The connection-error string is appended as an assistant message.
- **Report:** `commitModule('consultant', {ai_consultant_text})` (72-81). The text excludes message index 0. User turns are prefixed "Farmer: ". Turns are joined with "\n\n".
- **No explicit 402 handling** here; the global handler opens the paywall.

---

## 2. NewAIView (`views/NewAIView.js`) — Advanced AI chat ("advanced_ai" tab)
**Props:** theme, isRTL, lang, setReportData, userId. Strings come from `TranslationService.getTranslation(lang).new_ai` plus the local `ADVISOR_TXT` (14-31).

### 2.1 Local storage
| Key | Content |
|---|---|
| `geonutria_chat_history` (37) | Array of `{id, preview, messages, updatedAt}`, newest first, at most 30 sessions (62-74). On a quota error it drops old sessions one by one, and as a last resort removes the key. |
| `gn_ai_answer_now` | `'1'`/`'0'` flag. |
| `gn_ai_premium` | `'1'`/`'0'` flag. |
| `geonutria_global_context` | Read only: `{location, season, cropType}` (83-94). |

- Persisted message fields (48-57): role; content (string; for array content, the text part); thinking; fileName; notAgri; premiumUsed; sponsored (at most 3). Not persisted: image, dataUri, apiContent.
- Session preview: the first user message, first 60 chars, or "New chat" (264-266).

### 2.2 UI
- **History sidebar** (slides in from the start edge). Title `t.chatHistory`; empty text `t.noHistory`. Each row shows the session preview; tapping loads that session (324-329).
- **Header:**
  - History button; title `t.title`; subtitle `t.subtitle`.
  - Context pill (hidden on small screens):
    - `ctxSummary` non-empty → "Using your farm data" / "يستخدم بيانات مزرعتك".
    - empty → "Add your farm details in your profile for sharper advice" (dashed style).
    - `null` → pill hidden.
  - Online/Offline badge (`t.online` / `t.offline`).
  - New-chat button (`t.newChat`): stops the stream, clears messages, input and attachment, and starts a new sessionId (`Date.now()`).
- **Empty state:** `t.welcomeTitle`, `t.welcomeDesc`, plus 3 quick prompts that send directly (`L.quick`, 21/29).
- **Suggestion pills** (only when there are no messages, 808-818):
  - `t.exportCompliance` → sends `t.exportComplianceDesc` with prefix `[SYSTEM INSTRUCTION: Focus response on European Export Compliance standards]`.
  - `t.deepDiagnosis` → sends `t.deepDiagnosisDesc` with prefix `[SYSTEM INSTRUCTION: Perform a deep-dive diagnosis]`.
  - The prefix is sent to the API as `prefix\n\ntext`; only the text is displayed.
- **Message bubbles:**
  - User: gradient bubble; image preview (max-w-xs) or a file chip `📎 fileName`.
  - Assistant: amber styling if `notAgri`.
  - Badge row: "Outside agriculture" / "خارج نطاق الزراعة"; ⚡ "Advanced" / "متقدم" if `premiumUsed`.
  - Thinking accordion (`t.thinkingLive` / `t.thinking`).
  - Markdown body.
  - Sponsored products block (917-956):
    - Header "Suggested products" with the tag "Sponsored" / "منتجات مقترحة" / "إعلان".
    - Per product: name (`name_ar`/`name_en` with fallback to the other), brand, description (2 lines), image via `assetUrl(image_url)` or a Sprout placeholder.
    - "Details" link, shown only when `link_url` matches `^https?://`; opens externally with rel "sponsored".
  - Copy button: copies `stripThink(content)`; shows ✓ for 1.5 s. Hidden for the message currently streaming.
- **Typing dots** while typing and the last message has no content and no thinking.
- **Attachment:**
  - Paperclip input with `accept="image/*,video/*,audio/*,.pdf,.doc,.docx,.txt,.csv"` (856).
  - Ctrl+V paste of an image (294-305).
  - **There is no size, type or dimension validation for attachments in this view.**
  - The preview chip shows a thumbnail for images or a paperclip icon, the file name, and a remove button.
- **Textarea:** Enter sends; Shift+Enter inserts a newline; `max-h-32`.
- **Send / Stop:** Stop is shown while typing (aborts the request). Send is disabled when the text is blank and there is no file.
- **Options row:**
  - Checkbox "Answer now with what I gave" / "جاوب على طول باللي كتبته". Tooltip `answerNowHint`.
  - Premium toggle "Advanced model · {cost}", shown only if `premiumCfg.enabled`. Tooltip "Smarter and more precise, {cost} credits per message".

### 2.3 API
1. `GET /app-config` (176) → `premium_ai_enabled` (bool), `premium_ai_cost` (number).
2. `GET /context/me?lang=<ar|en>[&farm_id=<id>]` (186) → `summary` (string). Only runs when userId is set. Reloads on `active-farm-changed` and `context-changed`. On error `ctxSummary = null`.
3. **Health:** `GET {BASE}/v1/health` raw fetch, on mount and every 30000 ms (209-218). `res.ok` → online.
4. **Chat:** `POST {BASE}/v1/openrouter-chat`, raw fetch, header `Content-Type: application/json`, with an AbortController (402-416). Body:
   ```
   {messages: [...history.map(m=>({role, content: m.apiContent || m.content})), {role:'user', content: userContentPayload}],
    stream: true, lang: lang || (isRTL?'ar':'en'), reasoning:{effort:"high"},
    answer_now: bool, premium: !!(usePremium && premiumCfg.enabled), farm_id: getActiveFarmId(),
    context: {location, season, cropType}}
   ```
   - With an attachment, `userContentPayload` is `[{type:'text', text}, {type:'image_url', image_url:{url:<dataURI>}}]`. The data URI is sent for any file type. Without an attachment it is a plain string.
   - **Non-OK response (418-422):** reads JSON `detail`. **402** → "Not enough credits. Top up and try again." / AR "رصيدك غير كافٍ. اشحن رصيدك ثم حاول مرة أخرى.". Otherwise `detail` or "API Error (status)".
   - **Own SSE parser (424-559)**, not `readSSE`:
     - Splits on `\n\n` with a buffer; strips the `data: ` prefix; skips `[DONE]`; skips JSON parse failures.
     - `data.geonutria` (meta) → `not_agri`, `premium_used`, `sponsored[]` (first 3) are set on the last message.
     - `data.error` → content becomes `**Error**: <msg>`.
     - `choices[0].delta.content` / `.reasoning`, or `data.message.content`.
     - Reasoning tokens append to `thinking` and set `isThinking`. `<think>` and `</think>` inside content toggle thinking; content tokens otherwise end thinking.
     - The raw content accumulates in `assistantText`, which is passed through `stripThink` at capture time.
   - **Errors:** non-abort → append assistant `**{t.error||'Error'}**: msg`. Abort → keep the partial answer.
   - `finally` → `refresh-credits`.
5. The language-change effect re-translates assistant messages client-side (220-245), skipped while streaming.

### 2.4 Report
- `captureTurn` (378-399):
  - If the stripped answer is empty: `markRun('advanced_ai', false, err)` only for failures.
  - Otherwise `commitModule('advanced_ai', {advanced_ai: buildAdvancedAi(...)}, ok, err[:200])`.
- `buildAdvancedAi` (101-140) produces:
  ```
  {session_id:`s_${sessionId}`, session_date: ISO, model:'openrouter',
   context:{location, season, cropType},
   turns: last 6 {question, answer},
   attachments: last 2 user data:image URIs, capped with capDataUrl (1280 px / 700 KB) → {name, mime, image_base64}}
  ```

---

## 3. SatelliteView (`views/SatelliteView.js`) + SatelliteAIInsight

**Props:** t, userId, isActive, setReportData, lang='ar', isRTL=true. Strings come from `t.satellite.*`.

### 3.1 UI
- **Full-bleed Leaflet map** (220-226):
  - Tiles: `https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}`.
  - Initial center [29.5, 34.5], zoom 6.
  - Shows the polygon when there are points (colour `rgb(var(--gn-leaf))`, weight 4, fill 0.4); otherwise a marker at lat/lon.
  - `MapFocus` (28-41) flies to the target at zoom 14. On wide screens it pads for the panel: 682 px at ≥1024 wide, 532 px at ≥768 wide.
- **Mode toggle:** `indices` ("Soil & Crop Indices") / `count` ("Aerial Palm Counting").
- **Indices mode — "Draw farm boundary" / "Finish drawing" toggle** (253-258). Entering draw mode clears the polygon.
- **Map click** (75-98):
  - In draw mode: append `[lat, lng]`, at most 5 points. A 6th click alerts EN "Maximum 5 points allowed for this demo." / AR "أقصى عدد نقاط للحدود 5 نقاط."
  - Otherwise: set lat/lon rounded to 4 decimals and clear the polygon.
- **Right panel, indices mode:**
  - "Target area" with a "My Location" button (geolocation options `enableHighAccuracy:true, timeout:10000, maximumAge:60000`). Error messages:
    - unsupported → `t.satellite.locationUnsupported` ("Geolocation is not supported by your browser.")
    - code 1 → `locationDenied` ("Location access was denied. Please enable it in browser settings.")
    - code 2 → `locationUnavailable` ("Could not determine your location. Try again or select manually.")
    - other → `locationTimeout` ("Location request timed out. Please try again.")
    - These show in an amber box.
  - Lat / Lon number inputs; `parseFloat || 0`.
  - Timeline:
    - `compare_value`: number, min 1, `parseInt`, default 3.
    - `compare_unit` select: weeks / months / years, default months.
    - Target date (`end_date`): default today.
  - Scan radius slider: 1–5.0, step 0.1, default 1.0. Disabled while a polygon exists.
  - Run button (`t.satellite.run` / `loading`).
- **Results** (381-475; scrolls into view 150 ms after results arrive):
  - Measured-area card: `meta.area_km2.toFixed(2)` km².
  - `<SatelliteAIInsight>`.
  - RGB card: current (`rgb.current_url`, `meta.date_current`) and, if present, past (`rgb.past_url`, `meta.date_past`).
  - Index cards in the order `['ndvi','ndmi','ndwi','ndre','gndvi','savi']`, each only if present:
    - Title `idxKey - t.satellite[idxKey]`.
    - Current: `current_url`, `current_val.toFixed(2)` or '-', insight badge `t.satellite[current_insight]` or `insight.replace('_',' ')`; hidden when the insight is `'no_data'`.
    - Past: the same with the `past_*` fields.
    - Images use the `SatelliteImage` component.
- **Count mode** (480-576):
  - Multi-file picker, `accept="image/*"`, no size check.
  - Items are queued as `{file, preview(objectURL), status:'pending', count:0, annotatedImage:null}`.
  - Run button (`t.satellite.run`), disabled when nothing is pending.
  - "Clear Gallery" (hard-coded English).
  - Per item header:
    - success → `t.satellite.palmsDetected` and the count
    - error → `analysisFailed`
    - otherwise → `waitingScan`
  - Annotated image, or `errorProcessing`, or a spinner with `processingImage`; then the original upload (`originalUpload`).
- **Loading veil** while loading. On phones it renders in a portal; text `t.satellite.loading`.

### 3.2 API
1. **`POST /satellite-analysis`** (161):
   - Body:
     ```
     {lat, lon, start_date, end_date, radius_km, max_cloud_cover:10, compare_value, compare_unit,
      polygon_coords:[[lat,lon],...], user_id}
     ```
     `start_date` and `end_date` are overwritten per attempt.
   - **Retry window loop (140-196):**
     - `chunkSizeDays = 35`, `maxAttempts = 3`.
     - For attempt i: `chunkEnd = end_date − i×35 days`, `chunkStart = chunkEnd − 35 days`, both formatted `YYYY-MM-DD`.
     - Stops at the first `json.status === "success"`. Thrown errors are caught and the loop continues.
   - Response fields used:
     - `rgb.{current_url, past_url}`
     - `indices[k].{current_url, past_url, current_val, past_val, current_insight, past_insight}`
     - `meta.{area_km2, date_current, date_past}`
   - On success: `commitModule('satellite', {satellite_data:{rgb, ...indices}, sat_date_current: meta.date_current||"N/A", sat_date_past: meta.date_past||"N/A", satellite_area: Number(meta.area_km2)||0}, true)`.
   - On total failure: `commitModule('satellite', {}, false, 'No cloud-free satellite imagery found for this area in the last 3 months.')` and an alert in Arabic only: "لم يتم العثور على صور واضحة (خالية من السحب) لهذه المنطقة خلال الـ 3 شهور الماضية."
2. **`POST /count-palm-trees`** (multipart, 501-504):
   - Fields: `file`, and `user_id` if set. Images are processed sequentially.
   - When `json.status==='success'` → `palm_count`, `annotated_image` (URL or data URI). A thrown error → status `error`.

### 3.3 Validation (polygon mode only, 109-135)
- Fewer than 3 points → alert EN "Please select at least 3 points for the polygon." / AR "حدد 3 نقاط على الأقل لحدود الأرض."
- Area check: spherical shoelace, R = 6371 km, `Σ (lon2−lon1)·(sin lat1 + sin lat2)/2`, absolute value × R². If < 1.0 km², it alerts in Arabic only: "صوره القمر اقل مساحه لها للصوره الواحده الواضحه لازم تكون 1 كيلو، كبر مساحه الشكل الي مختاره" and aborts (no credits spent).

### 3.4 SatelliteAIInsight (`components/SatelliteAIInsight.js`)
- **Strings:** local `TXT`, ar/en (14-25).
  - title "AI reading of the images"; hint
  - run "Analyze with AI"; again "New analysis"; stop "Stop"; credits "credits"; working "Analyzing..."
  - noCredits "Not enough credits. Top up and try again."; failed "The analysis failed, please try again."
- **State:** `idle | loading | done | error`. A new `results` value aborts any run and resets to idle (43-46). Unmount aborts.
- **API:**
  1. `GET /app-config` → `satellite_ai_cost`. The button suffix shows "· {cost} credits".
  2. `POST {BASE}/satellite-ai-insight`, raw fetch, JSON, abortable (57-70). Body:
     ```
     {lang:'en'|'ar', farm_id: activeFarmId, meta: results.meta||{}, indices: results.indices||{},
      rgb_url: results.rgb?.current_url||null, ndvi_url: results.indices?.ndvi?.current_url||null,
      context: JSON(localStorage 'geonutria_global_context')||{}}
     ```
     - Non-OK: 402 → noCredits; else `detail` or failed.
     - Streamed via `readSSE`: content is appended to the text; an error event sets the error.
     - At the end: status `done` if the text is non-empty; otherwise `error` with the failed message.
     - Abort → `done` if partial text exists, else `idle`.
     - `finally` → `refresh-credits`.
- **UI:** busy shows a Stop button. Otherwise the button label is "New analysis" when done, "Analyze with AI" when not. The spinner shows "Analyzing..." until the first text arrives. Markdown result; error in rose.

---

## 4. LeafDoctorView (`views/LeafDoctorView.js`)
**Props:** t, userId, onDiagnose (unused), setReportData. Strings come from `t.leaf.*`.

### 4.1 UI
- **Header:** `t.leaf.uploadTitle` ("AI Leaf Doctor"). Hard-coded EN subtitle "Upload leaf images for deep segmentation and disease diagnosis."
- **Plant type pill:** `general` (default, `t.leaf.typeGeneral`) / `palm` (`t.leaf.typePalm`).
- **Left pane** "Input Imagery":
  - Drop zone, multi-file, `accept="image/*"`, text `t.leaf.dropText`.
  - Hint "Supports JPG, PNG up to 10MB" is text only; **no size or type check is enforced.**
  - When items exist: Clear (`t.leaf.cancel`) and Analyze (`t.leaf.btnAnalyze` / `processing`).
- **Right pane:**
  - Empty skeleton with "Upload an image to see the diagnosis results here."
  - Per item:
    - Scanning laser effect while processing.
    - Header: success → `result.diagnosis` (raw, not translated in the UI) and `{t.leaf.confidence}: {result.confidence}%`; error → `errorMsg` with whitespace pre-line; processing → "Deep Scanning..."; pending → `t.leaf.pending`.
    - Input image | arrow / spinner / X | mask image (glow over a 20%-opacity grayscale input; tapping opens it via `openImageInNewTab`), or "No Output" / "Awaiting Output".
- `getTranslatedDisease` (164-185) is defined but not used in the render. Its lookup chain: `t.leaf.diseases[raw]`, then the "re-snaked" key (`" - "` → `"___"`, spaces → `_`), then spaces → `_`, then raw.

### 4.2 API (sequential per pending item; multipart fields `file`, plus `user_id` if set)
- **palm:** `POST /diagnose-palm-disease` (118).
  - `json.status === "error"` → throw `(json.not_agri && plainText(json.message)) || t.leaf.noLeaves`. `plainText` strips `**`.
  - Result `{diagnosis: json.diagnosis, confidence: json.diagnosis_confidence}`; mask `json.isolated_mask_image`.
- **general:**
  1. `POST /segment-general-leaf` (127). An error status uses the same throw rule. Uses `isolated_mask_image` and `leaves_detected` (as a number).
  2. `POST /diagnose-leaf` (136), with the same FormData. Response `{diagnosis, confidence, status?, not_agri?, message?}`; `status==='error'` uses the same throw rule.
- `t.leaf.noLeaves` EN: "AI didn't see any leaves. Try uploading more images in different angles or light conditions." (translationService.js:210).

### 4.3 Report (`commitLeafReport`, 42-90)
- Chooses the first successful outcome, otherwise the first one.
- The input image is re-read from the File and capped to 1280 px / 700 KB. The mask is capped the same way.
- Writes:
  ```
  commitModule('leaf', {leaf_diagnosis:{diagnosis, confidence: round2, leaves_detected, mask_image_base64}, leaf_input_image_base64},
               ok, ok ? null : error[:200])
  ```

---

## 5. CropRecommendView (`views/CropRecommendView.js`)
**Props:** t, userId, isRTL, setReportData, selectedDevice. Strings come from `t.crops.*`.

### 5.1 UI
- **Header:** `t.crops.title`, plus a hard-coded bilingual subtitle.
- **GlobalContextBar** with `hideCropFields`.
- **Step 1 — soil image** (`t.crops.step1`):
  - Single-file picker. **No `accept` attribute and no validation.**
  - The preview has a "Clear" button.
  - "Identify Soil" (`t.crops.detectBtn`) is shown while `soilType` is empty.
  - Scanning overlay `t.crops.scanning`.
  - Detected bar: `t.crops.detected` with `t.crops.soil_types[soilType] || soilType`, shown when there is no stream content.
  - A soil DiagnosticsPanel appears once stream or thinking content exists. Its Retry button re-runs the upload; "New analysis" clears the stream.
- **Step 2 — environment** (`t.crops.step2`):
  - Auto-fill button (`t.crops.autoFill`).
  - Six ValidatedInputs (408-415) with labels `t.crops.inputs.{n,p,k,temp,hum,ph}`. Names: N, P, K, temp, hum, ph (ph uses step 0.1). The validation ranges are those in §0.4.
  - Defaults (22-25): `water:"mod", N:0, P:0, K:0, temp:25, hum:50, ph:6.5`.
- **Get Recommendations** button (`t.crops.btn` / `processing`).
- **Right pane:**
  - Placeholder `t.crops.results`, or a DiagnosticsPanel (Retry → `handleRecommendation`).
  - `revealOnPhone` scrolls the result into view when the viewport is narrower than 1024px and the result's top is below 55% of the viewport (utils/revealOnPhone.js).

### 5.2 API
1. **Soil classification (stream):** `POST {BASE}/classify-soil`, raw fetch (87-94).
   - Headers: Content-Type JSON and `Authorization: Bearer <localStorage access_token>`.
   - Body: `{image_base64: compressImageToCanvas(file, 1MB), lang, stream:true, user_id?}`.
   - Non-OK → throw "Failed to connect to AI engine".
   - **Line-based SSE parser (106-166):** splits on `\n` with a buffer; handles `data: `; `[DONE]` ends the stream; `error` objects are skipped silently; `delta.reasoning` goes to thinking; `<think>` tags are split by a local flag.
2. **Soil classification (structured):** the same endpoint with `stream:false` (175-195).
   - Response `{soil_type, confidence}`. It is used only if `soil_type` is set and `confidence > 0` (HTTP 200 with confidence 0 means failure).
   - Fallback: `{soil_type: cleanContent.trim()[:160], confidence:0}`.
   - Report: `commitModule('soil', {soil_classification, soil_input_image_base64: capDataUrl(b64) (1280/700K), soil_ai_text}, Boolean(soil_type))`.
   - On a thrown error: `commitModule('soil', {}, false, msg)` and `alert("Error: "+msg)`.
3. **Auto-fill:** `GET /iot-history/{selectedDevice.id}?limit=1` (241).
   - On `status==='success'` with `data[0]`: N ← nitrogen, P ← phosphorus, K ← potassium, temp ← temperature, hum ← humidity, ph ← ph (falsy → 0).
   - No device → alert EN "Please select an IoT device from the Dashboard first" / AR "يرجى تحديد جهاز استشعار من لوحة القيادة أولاً".
   - No data → EN "No live data available for this device" / AR "لا توجد بيانات قراءة لهذا الجهاز".
4. **Recommendation:** `POST {BASE}/recommend-crops`, stream, same headers (290-297). It dispatches `refresh-credits` before the call. Body:
   ```
   {user_id, N, P, K, temperature: temp, humidity: hum, ph,
    rainfall: parseInt(globalContext.waterQuantity || 100),
    soil_type: soilType || globalContext.soilType || "Not specified",
    lang, stream:true, context: globalContext}
   ```
   The N/P/K/etc. values are sent as typed (they may be strings).
   - Same line-based SSE parser. Here `error` objects set `hasError`/`errorMessage` with `error.message`.
   - Report: `commitModule('crop', {crop_inputs: payload, crop_recommendations: parseCropRecommendations(fullText)[:5], crop_ai_text: fullText}, !streamErr && fullText non-empty, streamErr)`.
   - On a thrown error: `commitModule('crop', {crop_inputs}, false, msg)`.
5. **Language toggle** (46-64): after completion, the stream and thinking text are re-translated via Google.

---

## 6. YieldPredictionView (`views/YieldPredictionView.js`)
**Props:** t, userId, isRTL, setReportData, selectedDevice. Strings come from `t.yield.*`.

- **UI:**
  - Header `t.yield.title` and `yieldSubtitle`.
  - GlobalContextBar with crop fields shown.
  - Telemetry card (`t.yield.env`), auto-fill (`t.yield.autoFill`).
  - Six ValidatedInputs: N, P, K, Temperature (validated as `temperature`), Humidity (`humidity`), pH (step "1" is passed).
  - Defaults (20-29): `Crop:"rice", Rainfall:1200, N/P/K:0, Temperature:25, Humidity:50, pH:6.5`. Crop and Rainfall have no input of their own; they come from the context bar or these defaults.
  - Predict button (`t.yield.predictBtn`).
  - Right pane: placeholder `t.yield.ready` / `readyDesc`, or a DiagnosticsPanel.
- **Auto-fill:** `GET /iot-history/{id}?limit=1` (93).
  - N/P/K/Temperature/Humidity are rounded; defaults 25 for temperature and 50 for humidity; pH = `toFixed(1)` with default 6.5.
  - Same alerts as Crop. A thrown error alerts "Error fetching sensor data".
- **Predict:** `POST {BASE}/predict-yield`, raw fetch, Bearer from `access_token` (153-160). Body:
  ```
  {user_id, Crop: ctx.cropType || formData.Crop || "Unknown", Rainfall: parseInt(ctx.waterQuantity || formData.Rainfall || 100),
   N, P, K, Temperature, Humidity: parseInt each, pH: parseFloat, lang, stream:true, context: globalContext}
  ```
  - Non-OK → "Failed to connect to AI engine".
  - Parsed with `readSSE`. The first content token ends thinking.
- **Report (188-226):**
  - `range = parseYieldRange(fullText)`.
  - Conversion factor `ACRE_TO_HECTARE = 2.4710538`, applied unless the unit is `kg/ha` (bare `kg` is treated as acre).
  - Fields: `yield_prediction = {predicted_yield_kg_per_ha: round(mid×f), unit:'kg/ha', range_low_kg_per_ha, range_high_kg_per_ha, source_unit, source_low, source_high, parsed:true}`, or `{predicted_yield_kg_per_ha:null, unit:'kg/ha', parsed:false}`.
  - `commitModule('yield', {yield_inputs (the 8 keys), yield_prediction, yield_ai_text}, !streamError, …)`. On catch: ok=false.
- **Language toggle:** re-translates the result (45-63).

---

## 7. PesticideRecommenderView (`views/PesticideRecommenderView.js`)
**Props:** t, userId, isRTL. All labels are hard-coded bilingual (isRTL ternaries).

### 7.1 Data and constants
- `PESTICIDE_TYPES` (53-148): ids are Arabic strings that are sent to the server.
  - `'حشرى'` (Insecticide, orange)
  - `'فطرى'` (Fungicide, purple)
  - `'حشائش'` (Herbicide, green)
  - Each has a custom SVG icon.
- `FORMULATION_GROUPS` (151-158), id → codes sent:

| id | Codes |
|---|---|
| liquid 💧 | EC, SC, SL, EW, OD, AS, SE, ME, DC, FL, FS, SS, WSC, 'سائل (L)' |
| powder 🌫️ | SP, WP, DP, WS, 'مسحوق تعفير (D)', DF |
| granules 🔵 | WG, SG, GR, MG, 'محبب (G)', DG, EG |
| capsules 💊 | CS, 'كبسولات (CAP)', ZC |
| bait_gel 🧪 | 'طعم (Bait)', 'جل (GEL)', CB |
| tablets ⬡ | 'أقراص (TAB)' |

- `materialKey(s, aliases)` (16-19): lowercase; remove `(…)`; collapse runs of spaces and dashes to `-`; trim dashes; then map through `aliases`.
- `typeKey` (20): `ي` → `ى`; collapse spaces.
- `parseSuggestedMaterials` (24-50): splits on commas but re-joins up to 4 neighbouring pieces when that forms a known name (e.g. "1,3-Dichloropropene"). Mixtures split on `+ & -` each add their ingredients.
- Form defaults (334-341): `pesticide_types:['حشرى'], effective_materials:[], min_conc:0, max_conc:100, selectedGroups:[], user_case:''`. **min_conc and max_conc have no UI input.**

### 7.2 UI
- **Header:** "Smart Pesticide Advisor" / "استشاري المبيدات الذكي"; subtitle "4700+ registered pesticides • Specialized AI consultant". A "New Chat" button appears once the chat has started.
- **GlobalContextBar.**
- **Left form:**
  - Type cards (multi-select). The last selected type cannot be deselected (414-423). Selected types also appear as pills.
  - Problem description textarea (`user_case`, 3 rows).
  - Active ingredient box:
    - "Reset" (shown when materials or types exist): clears materials and types to `[]`.
    - "AI Pick Type + Material": disabled while loading, when user_case is blank, or while materials are loading.
    - The AI thinking line shows the last 200 chars.
    - Select dropdown: the pool is the union of materials of the selected types (all materials if none are selected), sorted A–Z, excluding already-picked materials by materialKey.
    - Removable "glowing" tags; newly added ones glow for 2.5 s.
  - Formulation group chips (optional, multi).
  - "Start Consultation" button: disabled while loading or when user_case is blank.
- **Right chat card** (min height 500, max 75vh):
  - Header "AgriBot", reset button, status dot.
  - Empty state text.
  - Bubbles:
    - Thinking accordion (open while streaming); custom markdown renderer with GFM tables.
    - Under each completed AI message: Translate button (flips the message between AR and EN based on Arabic vs Latin character counts).
    - "Regenerate" button on the last message only.
    - Suggested-action chips.
  - Follow-up textarea, shown when the chat has started and is not loading. Enter sends; Shift+Enter is a newline.
  - Auto-scroll pauses when the user is more than 50px from the bottom.

### 7.3 API (raw fetch; header Content-Type JSON; auth comes from the global wrapper)
1. **Materials:** `GET /v1/pesticide-materials` (365) → `materials: {<typeId>: [names]}`, `aliases: {key: canonicalKey}`.
2. **AI suggest:** `POST {BASE}/v1/pesticide-suggest` with `{user_case, context: globalContext, lang}` (454-462).
   - Non-OK → `Server error (status)`, logged only.
   - Parsed with `readSSE`; reasoning is shown live; the thinking line clears 800 ms after the end.
   - Parses the **last** `TYPES:\s*\[(...)\]` match: entries are typeKey-normalised and filtered to the valid type ids; if any remain they replace `pesticide_types`.
   - Parses the last `MATERIALS:\s*\[(...)\]` match: merges the found materials into `effective_materials` and marks them as glowing.
   - Errors are console-only.
3. **Consultation:** `POST {BASE}/v1/pesticide-recommend`, abortable (548-565). Body:
   ```
   {pesticide_types, pesticide_type: pesticide_types[0], effective_materials,
    min_conc: parseFloat||0, max_conc: parseFloat||100,
    target_formulations: flattened codes of the selected groups,
    user_case, lang, context: globalContext, conversation_history: []}
   ```
   - The stored assistant message gets the suggested action EN "Can you suggest an action plan using these pesticides?" / AR "هل يمكنك اقتراح خطة عمل (برنامج مكافحة متكامل) باستخدام هذه المبيدات؟"
4. **Follow-up:** `POST {BASE}/v1/pesticide-followup` with `{conversation_history:[{role,content}...], lang}` (568-572).
- **Shared runner** (505-545):
  - Aborts any previous run.
  - Non-OK → `Server error (status)`.
  - `readSSE`: an error event appends `\n\n❌ <err>`; reasoning goes to thinking; content to the answer.
  - On completion the assistant message `{content, thinking, …extra}` is pushed. A thrown non-abort error pushes `❌ msg`. An abort drops the partial answer.
- **Regenerate** (607-615): trims the chat to the last user message. If that is index 0 it re-runs the consultation with `[]`; otherwise it re-runs the follow-up.
- **Language toggle** (377-400): translates all assistant content and thinking. The result is discarded if the chat length changed meanwhile.
- **No credits UI and no 402 text** here; only the global paywall applies.

---

## 8. WaterIrrigationView (`views/WaterIrrigationView.js`) — "Advanced Smart Irrigation"
**Props:** lang, userId, theme. All labels are hard-coded bilingual.

### 8.1 State and defaults
- Form defaults (141-147), all strings:
  `t_min:'', t_max:'', t_mean:'', rh_mean:'50', wind_speed:'', rainfall:'', crop_type:'طماطم', kc:'0.8', soil_type:'رملية', irrigation_efficiency:'0.9', water_ec:'1.0', soil_ec:'2.0', crop_tolerance_ec:'3.0', soil_moisture:''`.
- Coordinates default `{lat:30.0444, lng:31.2357}`.
- **FAO crop table** (149-161), id: Kc / tolerance EC:

| Crop | Kc | EC |
|---|---|---|
| tomato | 1.15 | 2.5 |
| potato | 1.15 | 1.7 |
| wheat | 1.15 | 6.0 |
| corn | 1.20 | 1.7 |
| olive | 0.70 | 5.0 |
| date_palm | 0.95 | 4.0 |
| citrus | 0.75 | 1.7 |
| grapes | 0.85 | 1.5 |
| mango | 0.80 | 2.0 |
| onion | 1.05 | 1.2 |
| alfalfa | 1.05 | 2.0 |

  Selecting a crop sets `crop_type` (AR or EN name), `kc` and `crop_tolerance_ec`.

### 8.2 UI
- **Header** with a "Weather via Map" button that opens the GPS modal.
- **GPS modal (portal):**
  - Map tiles `https://{s}.google.com/vt/lyrs=s,h&x={x}&y={y}&z={z}`, subdomains mt0–mt3, zoom 13. Clicking sets the coordinates.
  - "Locate me" button: geolocation rounded to 6 decimals; failure alerts "Failed to get location."
  - Lat / Lng inputs.
  - "Confirm & Fetch Weather".
- **Smart Farm Connection card:**
  - Farm select (no empty option; defaults to the first farm).
  - IoT Sensor select (first option "No Sensor").
  - Planted Crop select (first option "Manual Entry").
  - "Analyze Farm & Prepare Data" button (`handleAutoFill`).
- **Collapsible "Technical Parameters"** (opened automatically after auto-fill or a weather fetch):
  - FAO crop select.
  - Min / Max / Mean temperature; Rainfall; Wind; Kc (step 0.1).
  - Soil type: `رملية` Sandy / `طينية` Clay / `طميية` Loam. The value is always the Arabic string.
  - Irrigation efficiency: 0.9 Drip / 0.75 Sprinkler / 0.6 Surface.
  - Water EC / Soil EC / Crop tolerance EC (step 0.1).
  - Soil moisture % (optional).
  - **No min/max validation anywhere.**
- **Results column:**
  - "Calculate Smart Irrigation" button; error text in red.
  - **Best-day card** (when forecast results exist):
    - The date; explanatory sentence (wind km/h, rain mm).
    - Wind warning when `wind_speed > 15`: "Warning: High wind expected, avoid sprinkler irrigation."
    - Water Required = `round(total_water_required_liters_per_hectare × 0.42)` L/Faddan.
    - Expected ETo (mm).
    - Button to open the chart modal.
  - **Main result:**
    - Total Water = `round(total_water_required_liters_per_hectare × 0.42)`, formatted en-US, unit Liters/Faddan.
    - Three GaugeCharts (size 170, `logic:'linearHighToLow'`):
      - ETo `eto_mm_day`: green 3 / yellow 7 / red 12
      - ETc `etc_mm_day`: 4 / 8 / 15
      - LR `leaching_requirement_fraction × 100` (%, 1 decimal): 10 / 25 / 50
    - Optimal time: `optimal_time_i18n[lang] || optimal_time`.
    - AI recommendation: `recommendation_i18n[lang] || recommendation`.
  - Empty state "Waiting for calculation signal...".
- **Chart modal (portal), Recharts ComposedChart, height 400:**
  - Bar `water_faddan = round(total_L/ha × 0.42)` on the left axis (k-formatter), drawn with an animated wave bar; the best day is highlighted with splash animation.
  - Lines on the right axis: `score_rounded` (AI Score), `wind_speed` (dashed red), `eto_mm_day` (yellow).
  - X axis: `date.substring(5)` (AR prefix "يوم ").
  - Legend bands: 80–100 Ideal; 50–79 Acceptable; below 50 Not suitable.

### 8.3 API
1. `GET {BASE}/water/context?user_id={userId}` (182), raw fetch. Response `farms[]`:
   ```
   {id, name, weather:{t_min,t_max,t_mean,rainfall,wind_speed,rh_mean},
    devices:[{id,name,latitude,longitude,readings:{soil_ec,soil_moisture}}],
    crops:[{id,name,estimated_kc}]}
   ```
2. **Auto-fill** (205-238, no API call):
   - From `farm.weather`: each value `.toFixed(1)` into t_min/t_max/t_mean/rainfall/wind_speed/rh_mean.
   - From the device readings: soil_ec (2 dp) if > 0; soil_moisture (1 dp) if > 0.
   - From the crop: crop_type = name; kc = `estimated_kc.toFixed(2)`.
3. **External weather** (no auth): `GET https://api.open-meteo.com/v1/forecast?latitude={lat}&longitude={lng}&daily=temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_sum,windspeed_10m_max&timezone=auto` (260).
   - Day 0 fills t_max/t_min/t_mean/rainfall/wind_speed.
   - Missing coordinates alert "Please select location on map first". Failure alerts "Failed to fetch weather data".
   - The forecast is cleared when the farm changes (203).
4. **Calculate:** `POST {BASE}/water/calculate`, raw fetch, JSON (314-339).
   - If no forecast is loaded, it first fetches Open-Meteo using the selected device's coordinates, else the first located device's, else the map coordinates.
   - Body (defaults applied with `parseFloat || default`):
     ```
     {t_min||0, t_max||0, t_mean||0, rh_mean||50, wind_speed||0, rainfall||0, crop_type, kc||0.8, soil_type,
      irrigation_efficiency||0.9, water_ec||1, soil_ec||2, crop_tolerance_ec||3, soil_moisture: value||null, lang}
     ```
   - Non-OK → "Failed to calculate water" / AR "فشل في حساب كمية المياه".
   - Response fields: `total_water_required_liters_per_hectare, eto_mm_day, etc_mm_day, leaching_requirement_fraction, optimal_time, optimal_time_i18n{ar,en}, recommendation, recommendation_i18n{ar,en}`.
   - **5-day forecast loop** (when the forecast has at least 5 days, 347-411):
     - Day 0 reuses the main result with the form's wind/rain.
     - Days 1–4 each re-POST `/water/calculate` with that day's temperatures, precipitation and wind (sequentially).
     - Score: start 100; wind > 20 → −50, else wind > 15 → −20; rainfall > `etc_mm_day` → +50; then − `total_L_per_ha / 1000`.
     - The best day is the maximum score (first one wins on ties).
- **No report commit, and no credits handling.**

---

## 9. IrrigationPlanModal (`components/IrrigationPlanModal.js`) — used by ControlAutomationView:1120
**Props:** isOpen, onClose, actuators[], lang, isRTL, onCreated. Esc closes. Strings come from the local `TXT` (15-38).

- **Form defaults:** `farm_id:'', crop:'', stage:'mid', area_feddan:'1', system:'drip', soil_type:'', flow_rate_m3h:'', start_time:'06:00'`.
- **Fields:**
  - Farm select ("— optional —" empty option).
  - Crop: options from `useContextOptions().crops`.
  - Stage: initial / mid / late.
  - Area: number, min 0.01.
  - System: drip / sprinkler / pivot / flood.
  - Soil: options `soilTypes`.
  - Pump flow m³/h: number, min 0.
  - Start time: time input.
- **On open:** `GET /context/me` (56).
  - farms = `ctx.farms`.
  - Default farm = the one matching `default_farm_id`, else `effective.farm_id`, else the first.
  - crop = `effective.cropType` or `farm.context.cropType`.
  - system = `effective.irrigationType` if it is one of the 4 systems.
  - soil = `effective.soilType`.
  - The actuator defaults to the first one.
- **Calculate:** `POST /control/irrigation-plan` (75-81). Body:
  ```
  {farm_id: Number|null, crop: crop||'other', stage, area_feddan: max(0.01, parseFloat||1), system,
   soil_type||null, flow_rate_m3h: parseFloat|null, start_time||'06:00', lang}
  ```
  - Response: `per_irrigation_m3, interval_days, run_minutes, summary, kc, efficiency, schedule.cron_expression, days[{date, et0, etc, rain, m3, estimated?}]`.
  - Errors show `e.message`.
- **Result display:**
  - Stats: per irrigation (m³); every (`interval_days === 1` → "daily", else "N days"); run time (`run_minutes` or "—").
  - The summary.
  - If `days[0].estimated`: "Monthly estimate (weather service unavailable)", and the table is hidden.
  - If `run_minutes` is empty: "Enter the pump flow to get the run time."
  - Day table: day formatted `weekday short, day numeric`; et0; etc; rain (blue when > 0); m3.
  - "How is it computed?" details block showing Kc and η = round(efficiency × 100)%.
- **Create schedule:**
  - With no actuators: "Add a pump or valve in the control panel first."
  - Otherwise: actuator select (`device_name`) and a button, disabled while busy or once created.
  - `POST /control/schedules` (93-102):
    ```
    {farm_id, actuator_id:Number, schedule_name: AR `ري ذكي ET₀ - <crop label>` | EN `Smart ET₀ irrigation - <crop label>`,
     trigger_type:'cron', cron_expression: plan.schedule.cron_expression,
     action_payload:{action:'on', duration_minutes: run_minutes||30}, is_active:true, ai_explanation: plan.summary}
    ```
  - Success → "Schedule created ✓", dispatches `automation-changed`, calls `onCreated()`.

---

## 10. VermicompostView (`views/VermicompostView.js`)
**Props:** lang, isRTL. Strings come from the local `T` (12-41). The guide content is in `GUIDE` (43-108): 6 sections × bullets, bilingual, static.

- **Tabs:** `guide` (default) / `beds` ("My beds"). The beds list loads when the beds tab is shown.
- **API:**
  - `GET /vermicompost/batches` → array of beds `{id, name, bed_area_m2, worm_kg, feed_kg_per_week, start_date, notes, status, last_moisture_pct, last_temp_c, harvested_kg}`.
  - Create: `POST /vermicompost/batches`. Edit: `PUT /vermicompost/batches/{id}`. Body:
    ```
    {name:trim, bed_area_m2:num|null, worm_kg, feed_kg_per_week, start_date||null, notes||null, status||'active'}
    ```
  - Delete: `DELETE /vermicompost/batches/{id}` after `window.confirm` "Delete this bed and its log?" / "حذف هذا الحوض وسجله؟". Errors are ignored; the list reloads.
  - Logs: `GET /vermicompost/batches/{id}/logs` when the card is expanded → `[{id, log_type, amount_kg, moisture_pct, temp_c, note, created_at}]`.
  - Add log: `POST /vermicompost/batches/{id}/logs` with `{log_type, amount_kg, moisture_pct, temp_c, note||null}`, then reload the logs and the beds.
  - Errors show `e.message || "Something went wrong, please try again."`.
- **Validation:**
  - Saving requires a non-blank `name`; otherwise it silently does nothing (147).
  - Number fields use min 0, step any. `num()` converts '' to null.
- **Bed form modal:** name (full width), area, worms kg, feed/week, start date. Status select (active / harvested / paused) is shown only when editing. Notes. Cancel / Save. Esc or backdrop closes.
- **Bed card:**
  - Status chip.
  - Edit and delete buttons.
  - Health (113-118):
    - unknown when there is no moisture or temperature reading.
    - good when moisture is in 60–85 (or missing) **and** temperature is in 15–30 (or missing).
    - otherwise warn.
    - Texts: "Conditions are good" / "Check moisture/temperature" / "Log a check to see bed health". Last moisture % and temperature ° are shown.
  - Stats:
    - suggested feed = `round(worm_kg × 0.5 × 7, 1 dp)` kg/week
    - expected harvest = start + 60 days – start + 90 days, formatted `day numeric, month short`
    - density = `worm_kg / bed_area_m2`, 1 dp, kg/m²
    - harvested kg
  - History accordion:
    - Log type chips: feeding / watering / check (default) / harvest / note.
    - Amount field for feeding, harvest and watering. Moisture and temperature fields for check and watering. Note field always.
    - "Log" button.
    - Log list: type label, `amount kg · moisture% · temp° · note`, date.

---

## 11. AccountingView (`views/AccountingView.js`)
**Props:** userId, t (uses `t.accounting`), isRTL, lang, theme, onClose, setReportData.

### 11.1 Data model and calculations
- **Node:**
  ```
  {id, parent_id, node_type:'revenue'|'expense', fiscal_year, category_id, category_name_en, category_name_ar,
   custom_name, total_amount, unit_price, quantity, frequency, is_expanded}
  ```
- **Totals:** a node with children sums its children recursively; a leaf uses its `total_amount` (541-552). `net = revenue − expenses`. Label `t.positive` / `t.negative` / `t.breakeven`.
- **`formatAmount`** (30-39): values ≥ 1M → `x.xM`; ≥ 1K → `x.xK`; else up to 2 decimals. Suffix `t.currencySymbol || '£E'`. Negative values get a `-` prefix.
- **Field edits** (193-209):
  - total_amount, unit_price and quantity are parsed with `parseFloat || 0`.
  - Changing unit_price sets `total = unit_price × quantity`. Changing quantity sets `total = unit_price × quantity`.
  - The save indicator shows saving → saved or error, for 1.5 s.

### 11.2 API
| Call | Line | Details |
|---|---|---|
| `GET /accounting/tree/{userId}?year={year}` | 525 | Returns `nodes[]`. Reloads when the year changes. |
| `GET /accounting/categories?q={urlencoded}&node_type={type}&lang={lang}` | 142 | Category autocomplete; ≥ 1 char; a 300 ms timeout per keystroke (not a cancelling debounce). Returns `[{id, name_en, name_ar}]`. |
| `POST /accounting/categories` | 176 | `{name_en: q, name_ar: q, node_type}` → `{id}`; then selects it. Triggered by the "+ {t.addNewCategory with {name}}" item when there are no results. |
| `PUT /accounting/node/{id}` | 626 | `{user_id, ...updates}`. Field updates are debounced 500 ms per node, with an optimistic local update. Category select sends `{user_id, category_id, custom_name:null}` immediately (691). Expand/collapse sends `{is_expanded}`. |
| `POST /accounting/node` | 646 | `{user_id, parent_id|null, node_type, fiscal_year, total_amount:0}` → returns the new node, which is appended. |
| `DELETE /accounting/node/{id}?user_id={userId}` | 669 | Optimistically removes all descendants; on error reloads the tree. The confirm popover shows `t.deleteConfirm`, `t.confirmYes` / `t.confirmNo`. |
| `POST {BASE}/accounting/ai-advisor` | 722-736 | Raw fetch, abortable. See below. |
| `POST /accounting/reports` | 850 | After the AI stream. See below. |
| `GET /accounting/reports/{userId}` | 873 | History modal → `[{id, fiscal_year, created_at, report_content}]`. |

- **AI advisor body:**
  ```
  {user_id, fiscal_year, tree_data: nodes with computed_total, calculated_total_revenue, calculated_total_expenses,
   calculated_net_profit, lang, length:'short'|'medium'|'full'}
  ```
  - Non-OK → error; the panel shows `t.aiError || 'AI analysis failed.'`.
  - Own SSE parser (split on `\n\n`): `data.error` appends `\n\n**Error**: msg`; delta content/reasoning; `<think>` tags split with a local `inThinking` flag.
- **Save report** (after the stream, if the text is non-empty): `{user_id, fiscal_year, report_content, word_count_preference: length}`. Before that: `commitModule('accounting', {accounting_ai_text})`.

### 11.3 Report (static, without AI, 564-621)
- Runs when not loading and nodes exist. Uses a signature to de-duplicate.
- Breakdowns cover root nodes only, sorted by amount descending; the top 8 are kept and the rest are merged into "Other" / "أخرى".
- Each row: `{name, amount, pct_of_revenue | pct_of_expenses (1 dp), pct_of_revenue}`.
- Summary:
  ```
  {fiscal_year, currency: ar 'ج.م' / en 'EGP', total_revenue, total_expenses, net_profit,
   profit_margin, expense_ratio (each % of revenue, 1 dp), revenue_item_count, expense_item_count,
   verdict:'profit'|'loss'|'breakeven'}
  ```
- `commitModule('accounting', {accounting_summary, accounting_revenue_breakdown, accounting_expense_breakdown}, true)`.

### 11.4 UI
- **Top bar:**
  - Year select: current year −3 to +3 (7 options).
  - History button.
  - "AI Advisor" toggle.
- **Empty state:** zero card, `t.emptyTree` / `t.emptyTreeDesc`, and buttons to add a revenue root or an expense root.
- **Tree layout (desktop):** columns are Expenses | Net | Revenues in LTR, mirrored in RTL. On phones the Net card is first, then Revenues, then Expenses. Each column header shows its total and an add-root button.
- **TreeNode:**
  - Name: tapping turns it into the autocomplete input.
  - Amount: child sum or own total.
  - Save indicator.
  - Details / add-sub-item / delete buttons.
  - Details section: unit price, quantity, frequency (daily, weekly, monthly, seasonally, yearly via `t.freq_*`). A total input is shown only for leaf nodes.
  - Min 0 and step 0.01 are HTML hints only.
- **AI panel:**
  - A bottom sheet on phones (backdrop closes it); docked at the bottom on desktop.
  - Length buttons: Short / Medium (default) / Full. On phones the label's parenthetical part is removed.
  - Analyze: disabled while streaming or when there are no nodes.
  - Thinking block; markdown result.
  - Empty text: `t.aiEmpty` or `t.aiAdvisorDesc`.
  - Closing aborts the stream.
- **History modal:** a list of reports with a year chip, `created_at.toLocaleString`, and markdown content.

---

## 12. ExportReportModal (`components/ExportReportModal.js`)
**Props:** isOpen, onClose, reportData, currentLang, t, isRTL, userFarms, userId, userName. Esc closes when not loading.

### 12.1 Form
- **On open (128-141):**
  - lang = currentLang.
  - reporterName = the previous value, or userName.
  - farmName = the previous value, or the single farm's `farm_name`/`name` if the user has exactly one farm.
  - Resets the preview and blob.
- **FarmNameCombo (62-106):** free text with a suggestion list built from the unique names in `farm_name || name || address`. The list filters by substring unless the input exactly matches a name. Placeholder "Pick one of your farms or type a name". Esc closes the list only.
- **Other fields:** Reporter name; Report language select (`en` "English (Professional)" / `ar` "العربية (رسمي)").
- **Section checkboxes:** 13 sections, all true by default.
  - Order: iot, weather, history, device_map, leaf, soil, crop, yield, advanced_ai, satellite, accounting, control, consultant.
  - Labels come from `t.exportModal.*`.
  - A section is disabled and shown at 50% with the tooltip `t.exportModal.noDataYet` when `hasData` is false.
  - Changing any field or section clears the cached PDF.
- **`hasData` gates (167-184):** `ran(id)` (meaning `module_runs[id].ran && ok !== false`) **or**:

| Section | Data check |
|---|---|
| iot | `iot_data` has keys |
| weather | `weather_data` has keys |
| history | `iot_history.points.length` |
| device_map | `device_imagery.length` |
| leaf | `leaf_diagnosis.diagnosis` |
| soil | `soil_classification.soil_type` |
| crop | `crop_recommendations.length` |
| yield | `yield_prediction.predicted_yield_kg_per_ha` is a number |
| advanced_ai | `advanced_ai.turns.length` |
| satellite | `satellite_data` has keys |
| accounting | `accounting_summary.total_revenue > 0` or `total_expenses > 0` |
| control | `control_automation.actuators.length` or `schedules.length` |
| consultant | `ai_consultant_text` |

### 12.2 PDF generation (`generatePdfBlob`, 204-534)
1. **Satellite** (when enabled and present):
   - Status `t.exportModal.statusSat`.
   - For keys rgb, ndvi, ndmi, ndwi, ndre, gndvi, savi (when present): fetch `current_url` and `past_url` (prefixed with BASE when the URL is not http), as a raw GET blob → data URL.
   - 15 s abort per attempt; 2 attempts; at most 3 concurrent.
   - Capped to 900 px / 400 KB.
   - Output `satellite_data` keys: `new_<k>` and `old_<k>` → `{map|null, unavailable, val: Number(val.toFixed(2))||0, insight: (rgb→"") tRep.satellite[insight]||insight||"N/A"}`.
2. **Images:**
   - Status `statusImages`.
   - Leaf input, leaf mask and soil input are capped to 1280 px / 700 KB.
   - device_imagery: first 4, each `image_base64` capped to 1024 px / 500 KB.
   - advanced_ai: last 6 turns; first 2 attachments capped; attachments with a null image are removed.
3. **Localisation** (with `tRep` = translations for the report language):
   - `iot_ai_status`: "Healthy" / "صحة جيدة" → `tRep.dashboard.healthy`; contains "Stress" or "إجهاد" → `tRep.dashboard.stress`.
   - Leaf diagnosis: `tRep.leaf.diseases[raw]` or the snaked key.
   - Soil: `tRep.crops.soil_types[x]`.
   - Crops: `tRep.crops.crop_names[c.crop]`, first 5.
   - `crop_inputs` is re-keyed by translated labels: `inputs.n, p, k, temp, hum, ph`, and `crops.waterLabel` = rainfall.
   - `yield_inputs` is re-keyed: `yield.inputs.crop` (value `tRep.yield.crops[Crop]`), `water`, `n, p, k, temp, hum, ph`.
   - `ai_consultant_text` is Google-translated only when the report language differs from the UI language (status `statusTranslate`).
4. **IoT sanitising** (32-44):
   - The key `Electrochemical_Signal` is renamed to `Soil_Salinity`.
   - Removed: `Light_Intensity`, `Chlorophyll_Content`, `Chlorophyll`; null values; non-finite values.
   - A value of 0 is removed for `Soil_pH, Electrochemical_Signal, Soil_Salinity, Salinity, TDS, Epsilon, Ambient_Temperature, Humidity`.
   - `iot_sensors_available` = the declared list filtered to the clean keys, or else all clean keys.
5. **Payload** sent to `POST /generate-report` via `postPdf` (404-494):
   ```
   options:{include_iot, include_weather, include_history, include_device_map, include_leaf_ai, include_soil_ai,
            include_crop_ai, include_yield_ai, include_advanced_ai, include_satellite, include_accounting,
            include_control, include_consultant, language}   // each = section checked && hasData
   farm_name: farmName || t.exportModal.defaultFarmName || ("مزرعة ذكية"|"Smart Farm")
   farmer_name: reporterName || defaultReporter || ("مدير النظام"|"Admin")
   logo_url:null, user_id, schema_version:2,
   iot_data, iot_sensors_available, iot_device, iot_ai_status, iot_ai_confidence:Number||0, iot_rag_text,
   weather_data, iot_history, device_imagery,
   leaf_diagnosis:{diagnosis, confidence, leaves_detected:number|null, mask_image_base64}, leaf_input_image_base64,
   soil_classification:{soil_type, confidence}, soil_input_image_base64, soil_ai_text,
   crop_inputs, crop_recommendations, crop_ai_text,
   yield_inputs, yield_prediction, yield_ai_text,
   advanced_ai,
   satellite_data, sat_date_current, sat_date_past, satellite_area,
   accounting_summary, accounting_revenue_breakdown[], accounting_expense_breakdown[], accounting_ai_text,
   control_automation, control_ai_text,
   ai_consultant_text, module_runs
   ```
   - `enforceImageBudget` runs before sending.
6. **Notices** (amber box):
   - "{n} satellite image(s) could not be downloaded."
   - "{n} image(s) were omitted because they could not be compressed."
   - `t.exportModal.sizeWarning` or "Some images were omitted to keep the report under the size limit."
   - Each has an AR equivalent.

### 12.3 Actions and credits
- **Preview** (desktop only, hidden below the lg breakpoint):
  - Reuses the cached blob; otherwise generates one.
  - The code comment says a regenerate costs "another 5 credits" (539-543). The server charges; there is no client-side cost display.
  - Shows an iframe `blobURL#toolbar=0`, and a "Close Preview" button.
- **Download:**
  - Uses the cached blob or generates one.
  - Filename `SmartFarm_Report_YYYY-MM-DD.pdf`. Closes the modal afterwards.
- **Errors:** `alert("{previewFailed|exportFailed}:\n\n{message}")`.
- **Status texts during generation:** `statusSat`, `statusImages`, `statusAssemble`, `statusTranslate`, `statusGen`.
- A 402 goes through the global paywall (postPdf uses raw fetch, so the wrapper still emits the event).

---

## 13. SupportChatWidget (`components/SupportChatWidget.js`)
**Props:** userId, isAdmin, isOpen, setIsOpen, quickReplies, setQuickReplies, isRTL, lang, activeTab. Strings come from the local `TXT` (16-37). Quick prompts per tab come from `QUICK` (39-54) with keys `_`, control, satellite, advanced_ai, billing.

### 13.1 Closed state
- A floating round button. On the `advanced_ai` tab it is hidden on phones.
- For admins it shows a waiting-count badge: threads with `awaiting_reply` and status not `'Resolved'`.

### 13.2 User mode
Two segments: **bot** (default) and **human**.

- **Bot:**
  - Greeting `botHello`.
  - `POST /help/ask` with body `{question, screen: activeTab, lang, history}`. `history` is the last 6 non-error messages as `{role, content}`, each content truncated to 1900 chars.
  - Response `answer`, `titles[]`. Titles show as "From the guide: a، b".
  - Error → bubble `botError` ("The assistant is unavailable right now. Try again or talk to a person.").
  - Handoff button "Need more help? Talk to a person": switches to human mode and pre-fills the input with the last user question.
  - Quick chips: the `quickReplies` prop if provided, else the tab's quick prompts plus the generic ones; at most 4; shown only before the first bot message.
- **Human:**
  - Greeting `humanHello`.
  - `GET /support/history` → `[{id, role, message, timestamp}]`.
  - WebSocket `ApiService.wsUrl('/support/ws/{userId}?lang=<en|ar>')`. Incoming frames are JSON `{role, message}`. Reconnects 4000 ms after a close. The header shows "Online" / "Offline".
  - Sending: optimistic `{role:'User'}`. If the socket is open: `ws.send(JSON.stringify({message}))`. Otherwise `POST /support/message` with `{message, lang}`; a response `ack` is shown as a System bubble.
  - Error → `sendFailed` ("Could not send, please try again.").
  - Roles: `User`, `Admin`/`Agent`, `System`.

### 13.3 Admin mode (inbox)
- `GET /support/admin/threads`, polled every 15000 ms while open and 60000 ms while closed. Response:
  ```
  [{conversation_id, user_id, name, email, preview, last_message, status:'Open'|'In Progress'|'Resolved', awaiting_reply, online}]
  ```
- **Thread view:** `GET /support/{userId}/history`, polled every 5000 ms.
- **Reply:** `POST /support/admin/reply` with `{user_id, message}`, then reload the threads.
- **Status:** `PUT /support/admin/conversations/{conversation_id}/status` with `{status:'Resolved'|'Open'}`. Buttons: Resolve / Reopen.
- A back button returns to the inbox.

### 13.4 Composer and events
- Input `maxLength=1000`; Enter submits.
- Send is disabled when the input is blank, or while the bot is busy.
- Submitting clears `quickReplies`.
- The `open-support` event opens the panel. For users it sets mode `bot` if `detail.mode === 'bot'`, otherwise `human`. For admins it opens the thread for `detail.userId`.
- Esc closes.

---

## 14. HelpGuideModal (`components/HelpGuideModal.js`)
**Props:** isOpen, onClose, activeTab, lang, isRTL.

- **API:** `GET /tutorials/screen/{encodeURIComponent(activeTab)}` → `[{id, title_en, title_ar, summary_en, summary_ar, steps_en[], steps_ar[], video_url}]`. Errors → `[]`.
- **Fallback content:** `GUIDE_CONTENT` (8-217), for the tabs dashboard, control, crops, yield, satellite, advanced_ai, billing, accounting. Each has an en/ar title, icon, 5 steps and a tip.
- **Display:**
  - If more than one tutorial exists, chips switch between them.
  - Video:
    - YouTube (`youtube.com?v=`, `/embed/`, `youtu.be`) is embedded via `https://www.youtube-nocookie.com/embed/{id}`.
    - Vimeo is embedded via `https://player.vimeo.com/video/{id}`. Embeds are only used for https URLs.
    - Otherwise a `<video controls>`; `/static/` URLs go through `assetUrl`.
  - A tutorial without a video shows "The video for this screen is coming soon."
  - Then the summary, numbered steps ("How to use"), and the tip (local guide only).
  - Empty state "No guide for this screen yet".
  - Loading "Loading the guide...".
- **Footer:** "Ask the assistant" closes the modal and dispatches `open-support {mode:'bot'}`. Backdrop click and Esc close.

---

## 15. PaywallPopup (`components/PaywallPopup.js`)
- **Props:** isOpen, onClose, onTopUp, lang.
- **Text:**
  - Title EN "Out of AI credits" / AR "رصيد الذكاء خلص".
  - Body EN "You do not have enough credits for this feature. Top up to keep using the smart farm assistant." / AR "رصيدك مش كفاية لتشغيل الميزة دي. اشحن رصيدك وكمّل استخدام مساعد المزرعة الذكي."
  - Buttons "Top up now" (`onTopUp`) and "Not now".
- Backdrop click and Esc close it. Opened by App on `credits-depleted`, i.e. any HTTP 402.

---

## 16. PaymentCheckout (`components/PaymentCheckout.jsx`) — billing screen
- **Constants:** `DEFAULT_PHONE = '+20 111 611 4118'`, `CREDITS_PER_EGP = 10`.
- **Method toggle:** `wallet` (InstaPay / Vodafone Cash) or `bank`.
  - Wallet: phone number and InstaPay handle from config, each with a copy button (copies with whitespace removed; "Copied" for 2 s).
  - Bank: hard-coded details — National Bank of Egypt (NBE), account 1234567890123456, recipient GeoNutria Agricultural Solutions, IBAN EG12 0003 0004 0000 1234 5678 901.
- **API:**
  - `GET /app-config` → `instapay.phone`, `instapay.handle`.
  - `GET /admin/payments/mine` → `[{id, amount, method, status:'Pending'|'Approved'|'Rejected', date}]`.
  - Upload: `POST /admin/payments/upload?amount={value}&method={'InstaPay'|'BankTransfer'}&sender_number={..}&reference_number={..}`. Multipart field `file`. Afterwards it reloads the history.
- **Validation:**
  - No file → "Choose the receipt image first." / AR "اختار صورة الإيصال الأول."
  - Amount = `parseFloat` after stripping non-digit, non-dot characters; ≤ 0 or NaN → "Enter the amount you sent." / AR "اكتب المبلغ اللي حوّلته."
  - File accept: `image/png, image/jpeg, image/webp, application/pdf`. The text says "up to 8 MB" but **size is not enforced client-side.**
  - `shrinkImage` (48-63): images (not GIF) of 900 KB or more are resized so the longest side ≤ 1800 px and re-encoded as JPEG 0.85, renamed `.jpg`. PDFs and small images are sent untouched.
- **Credits preview:** `floor(amount × 10)`, shown as "= N credits".
- **Messages:** success "Receipt uploaded! Credits are added once an admin approves it - you will get a notification." Error → `e.message`.
- **History statuses:** Pending → "Under review", Approved, Rejected.

---

## 17. Other components in scope

### 17.1 NotificationBell (`components/NotificationBell.js`)
- **API:**
  - `GET /notifications?limit=25` on mount, every 45000 ms, and on window focus → `items[{id, title_en, title_ar, body_en, body_ar, severity:'warning'|'critical'|'success'|'info', category, is_read, created_at, data:{url, user_id}}]`, `unread`.
  - `GET /notifications/prefs` when the panel opens → `{sensor_alerts, automation_events}`.
  - `PUT /notifications/prefs` with the whole prefs object (optimistic; reverted on error).
  - `POST /notifications/{id}/read` when an unread item is opened.
  - `POST /notifications/read-all`.
  - Push: `GET /push/vapid-public-key` → `public_key`; `POST /push/subscribe` with `{endpoint, keys}`.
- **Item tap:** parses the query string of `data.url`.
  - `support=1` or `panel=support` → dispatch `open-support {userId: data.user_id}`.
  - Otherwise `tab=X` → `onNavigate(X)`.
- **Badge:** caps at "99+".
- **timeAgo:** "now", "Nm ago", "Nh ago", else a date (AR variants exist).
- **Push states:** unsupported, blocked, off, on. Messages: "Notifications are blocked in your browser settings.", "This browser does not support push alerts.", "Could not turn on alerts in this browser. Please try again.". Service worker at `/sw.js` (web-specific; Flutter would use FCM instead).

### 17.2 MacroWeatherChart (`components/MacroWeatherChart.js`, used in IoTView)
- **API:** `GET /weather-charts/{deviceId}?interval={Days|Weeks|Months}`.
  - On `status:'success'` with `data[]` points: `{label, is_forecast, source:'db'|'api', temperature_c, relative_humidity, precipitation_mm, cloud_cover_pct, wind_speed_kmh, solar_radiation_wm2}`.
  - Errors: "No data returned from server." / "Failed to fetch weather data." (hard-coded EN).
- **Series** (variable, colour, type):
  - temperature `#f97316` line
  - humidity `#06b6d4` line
  - rain `#3b82f6` bar
  - cloud `#94a3b8` area
  - wind `#10b981` line
  - solar `#f59e0b` area
- **Toggles:** at least one series must stay on.
- **Forecast shading:** from the first `is_forecast` label to the last label. A "Now" reference line sits at the last non-forecast label.
- **Arabic label translation** (`arabicLabel`, 24-31): "Today" → "اليوم"; "Nov 06" → "6 نوفمبر"; "W/C Nov 06" → "أسبوع 6 نوفمبر"; "Nov 2026" → "نوفمبر 2026".
- **hasData:** true when any point has temperature, humidity or wind.
- Strings come from `t.iot.*`.

### 17.3 AutomationTimer (`components/AutomationTimer.js`, used in ControlAutomationView)
- `useAutomationStatus`: `GET /control/automation-status`, polled every 20000 ms, ticking every 1 s, and reloaded on `automation-changed`. Clock skew is taken from `server_time`.
- `formatDuration`:
  - ≥ 1 day → `Nd Nh` (AR `N يوم N س`)
  - ≥ 1 hour → `Nh Nm`
  - otherwise `MM:SS`
- `ActuatorTimer`: shows `info.pending_off.at` ("Running - OFF in") or `info.next_event {action, at, name}`, plus the rule with the highest `threshold.closeness`.
- `RuleProximity`: `threshold{label_en, label_ar, sensor, current, unit, operator, value, closeness 0..1, state:'met'|'near'|'far'|'no_data'}`. The bar is `max(4, pct)%` wide.
- `ScheduleCountdown`: uses `item.next_run_at`, `action`, `last_status === 'failed'` together with `last_error`.

### 17.4 FarmContextFields (`components/FarmContextFields.js`)
- `useContextOptions`: `GET /context/options` once, cached module-wide → `{en:{crops, varieties, locations, irrigationTypes, soilTypes}, ar:{…}}`. Falls back to `t.globalContext` from translations.
- Fields: cropType, cropVariety (only when the crop has varieties), location, irrigationType, soilType, waterQuantity (number, min 0). All optional. Changing the crop clears the variety.

### 17.5 OnboardingWizard (`components/OnboardingWizard.jsx`, used in LoginView)
- Three steps, using HTML5 validation (`form.checkValidity`).
- **Step 1:**
  - first_name and last_name: required.
  - email: required, type email; read-only in Google mode.
  - password: required, minLength 8, and `passwordOk` (8+ chars, letters, digits); custom validity message `ruleLength · ruleLetter · ruleDigit`; hidden in Google mode.
  - phone_number: required, tel.
  - address: required.
- **Step 2:**
  - entity_type Individual/Company (default Individual).
  - company_name: required when Company.
  - date_of_birth: required, min 1900-01-01, max today; shows the age.
  - gender Male/Female (default Male).
- **Step 3 (optional):** farms
  - `farm_name`, `area` (feddan), crops `[{crop_name, planted_area, is_tree, trees:[{tree_name, tree_code}]}]`, `context` (FarmContextFields), lat/lng (MapLocationPicker).
- **Submit cleanup (188-216):**
  - Keeps farms with a name or a latitude.
  - area → float or 0.
  - Keeps crops with a non-blank name; planted_area float or 0; trees only when is_tree, and only those with a name.
  - Context: only non-empty keys; the key is removed if nothing remains.
  - No farms → `farms: null`.
  - Calls `onSubmit(payload)`. The API call is made by LoginView (other agent).

### 17.6 Other files
- **FarmPlantSelector (`components/FarmPlantSelector.jsx`, in the App header):** cascading Farm → Crop (≥ md) → Tree (only if the crop `is_tree`). Calls `onSelect('farm_id'|'crop_id'|'tree_id', value)`; selecting a parent resets its children. The prop `farmId` syncs with the active farm. Labels `t.common.selectFarm/selectCrop/selectTree`. Trees show as `tree_name (tree_code)`.
- **MobileNav (`components/MobileNav.jsx`), shown below 1024px:**
  - Bottom bar: dashboard, control, irrigation, advanced_ai, plus "More".
  - The More sheet shows the user name, credits (rose when ≤ 0) plus team credits, a Top up button (goes to billing), and a grid: satellite, crops, yield, pesticide, accounting, vermicompost, billing, profile, admin (admin only).
  - Actions: Export, Support, Theme light/dark plus a ThemeGrid, Language toggle, Install PWA, Logout.
- **ThemePicker / ThemeGrid (`components/ThemePicker.js`):** reads THEMES from `theme/themes` (`id, mode, swatch[4], name{en,ar}`). The light/dark switch picks `lastThemeFor(mode)`.
- **Tooltips.jsx — `FeatureGuidelines`:** a react-joyride tour with 2 static steps (`.farm-selector`, `.leaf-camera-btn`). **It is not imported anywhere** (dead code).
- **revealOnPhone / useIsPhone:** the phone breakpoint is a width under 1024px.

---

## 18. Gaps and quirks to replicate or decide on
1. **Credits and 402:**
   - Only NewAIView and SatelliteAIInsight map 402 to their own text ("Not enough credits. Top up and try again.").
   - Everything else relies on the global 402 → `credits-depleted` → PaywallPopup.
   - Per-feature costs on the client come only from `/app-config`: `premium_ai_cost`, `satellite_ai_cost`, `premium_ai_enabled`.
   - No other screen shows a cost. The PDF regenerate cost of 5 appears only in a code comment.
2. **Image guards:**
   - Real limits apply only to report imagery (§0.4), the soil upload (compressed to ≤ 1 MB, ≤ 1600 px), and payment receipts (shrunk at ≥ 900 KB to 1800 px).
   - There are no type or size checks on the Leaf Doctor, palm-count or NewAIView attachments; the "10MB" and "8 MB" hints are text only.
3. **SSE parsing differs by screen:**
   - `readSSE`: Yield, Pesticide, SatelliteAIInsight.
   - `\n\n`-block parsers: NewAIView, Accounting.
   - `\n`-line parsers: Crop and Soil.
   - All of them handle `<think>` splitting and the `reasoning` delta.
   - For Flutter one robust parser (equivalent to `readSSE` plus the `geonutria` meta) covers every case.
4. **Polling intervals:**

| Where | Interval |
|---|---|
| AI consultant status | 3 s × 60 |
| Health check | 30 s |
| Notifications | 45 s |
| Support threads (admin) | 15 s open / 60 s closed |
| Support thread history (admin) | 5 s |
| Automation status | 20 s |
| Support WebSocket reconnect | 4 s |

5. **Some alerts are Arabic-only:**
   - The satellite polygon-area alert (SatelliteView:132).
   - The satellite no-imagery alert (SatelliteView:203).
   - "Clear Gallery" is English-only; "Error: …" in the soil step is English.
6. Some screens add Bearer from `localStorage.access_token` themselves (Crop/Soil, Yield); others rely on the global wrapper. The Flutter client should attach the token to every call.
7. Language-switch re-translation uses the unauthenticated `translate.googleapis.com` endpoint (AIConsultant, NewAI, Crop, Yield, Pesticide, and Export for the consultant text).

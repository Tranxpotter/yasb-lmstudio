# Notes

Why the widget is built the way it is. Behaviour lives in the code and in README.md.

## Target: YASB 3 (QML widget)

YASB 3 widgets are QML folders in the config dir, reload on save, and provide the pieces this
widget needs: `Process`, `BackdropPopup`, `Environment`, `GpuMonitor`, theme-bound controls.
YASB 2.1.0 has no user-widget hook, so the widget targets YASB 3.

## Data sources

- **Live state comes only from `lms ps --json`.** No HTTP endpoint exposes processing state:
  `/api/v1/models` has no runtime counters; `/api/v1/status`, `/api/v1/metrics`, `/api/v0/events`
  and `/openapi.json` return 404. `ps` rows carry `status` (`idle | processingPrompt | generating |
  computingEmbedding`), `queued`, `contextLength`, `parallel`, `ttlMs`, `lastUsedTime`.
  Needs LM Studio >= 0.3.27; the `/api/v1` REST surface needs 0.4.0.
- **Catalog and actions come over REST**: `GET /api/v1/models` (downloaded models +
  `loaded_instances`), `POST /api/v1/models/load` (`{model, context_length?}`),
  `POST /api/v1/models/unload` (`{instance_id}` = the `lms ps` identifier, so multiple instances
  unload individually). The loaded set is the union of `lms ps` rows and REST `loaded_instances`:
  each source alone can miss instances (no CLI, remote server without `lmsHost`, stale `ps`), so
  `ps` supplies live state/TTL and REST covers the rest; REST-only rows show as `loaded`.
  Available = catalog minus loaded minus pending.
- Load progress exists only on the caller's own `/api/v1/chat` stream, so Load has no percentage:
  the row shows a spinner + elapsed seconds until the response arrives. The load request has no
  timeout; unload and catalog requests do.

## REST through `curl.exe` (Process)

- `Process` + `curl.exe` gives deterministic failure (exit codes), a hard timeout kill, and
  matches YASB's documented pattern. XMLHttpRequest requests to a dead port stayed open past
  `xhr.timeout` under Wine and later XHRs to a live server never completed.
- `-w "\n%{http_code}"` keeps the JSON error body readable while making HTTP errors (401, 4xx)
  visible.
- Trade-off: the token is on curl's command line while the call runs.

## Offline detection

`online = REST ok || ps ok`. Both fail when the server is down; because `catalogTimeout` is 4 s
and a `ps` failure triggers an immediate catalog check, the offline banner appears within a few
seconds instead of after the 15 s catalog interval. When the catalog fails while `ps` works (bad
API key), a separate note explains it and Loaded still shows live rows.

## Popup layout

- `BackdropPopup` (blur, Escape/click-outside, placement). Sections are accordions; **Available is
  collapsed by default** so a large model list never fills the screen, Loaded is expanded.
- The inner `ColumnLayout` is top-anchored and content-sized so the popup's `height` binding
  cannot squeeze the layout; the list area is capped by `min(maxListHeight, maxHeight - 240)` and
  scrolls as one Flickable.
- Collapse changes height instantly: a height animation fights the popup height binding and the
  first-open frame; the chevron still animates.
- `syncPopupWindow()` re-applies `window.frame` one tick after `open()`: the popup window is
  mapped at (0,0) before the window manager applies geometry in some sessions.
- Row detail order is `ctx · TTL · size · quant`: the least critical part elides first when a wide
  badge (`processing prompt`) or queue badge narrows the middle column.
- `+N queued` shows `queued - 1` (LM Studio counts the current request in `queued`).

## Pending actions

Rows are shown optimistically and kept until the polls confirm: a loading row stays in Loaded with
"Loading… Ns" and becomes a normal row when `ps`/REST lists it (5 s grace if it never shows); an
unloading row shows "Unloading…" until it leaves the list. This keeps the row from blinking out
between POST completion and the next poll.

## GPU

`GpuMonitor` (`import Yasb`) gives card-level utilization, VRAM, temperature, power, so per-model
VRAM attribution is unavailable; model size (`sizeBytes`, shown in the rows) is the proxy. Under
Wine the GPU counters don't exist, so `test/harness` renders the same `LmStudioPopup.qml` with an
injected GPU object to check the strip and bar suffix.

## Test bed (Wine container)

- `YASB_CONFIG_HOME` keeps the whole test config inside `config/`; `run-yasb.sh` launches YASB
  from `$YASB_SRC/src` with `WINEPATH` pointing at `test/bin`.
- `lms.exe` and `curl.exe` in `test/bin` are small WinHTTP stand-ins serving the same JSON
  contracts as the real CLI/curl; `lms.exe` reads the mock's `/_test/ps`.
- `pdh.dll` stub: Wine aborts on `PdhGetFormattedCounterArrayW` when `GpuMonitor` starts; every
  PDH call fails so YASB runs with `GpuMonitor.available == false` and the widget hides the GPU
  parts. Installed in the Wine prefix, not part of the widget.
- `mock_lmstudio.py` is the single control point for statuses, queue, latency, auth, failures and
  offline (start/stop), with a catalog fixture in `test/fixtures/catalog.json`.
- Qt's QML `Process.data` arrives as a `QVariantList`, so `toArray()` normalizes it.
- The desktop can stay black for the first seconds after a restart; screenshots are taken ≥ 1 s
  after opening the popup.

## Limitations

- No per-model GPU memory (GpuMonitor is card-level), no load progress percentage, no model
  download/cancel (LM Studio has download endpoints; out of scope).
- Addon packaging (`manifest.json`, yasb-addons) is not set up; the widget folder is
  self-contained.
- The Windows-only paths (`lms.exe`, `curl.exe`, `GpuMonitor`) are verified against LM Studio's
  documented contracts and the test doubles here, not a native Windows LM Studio host.

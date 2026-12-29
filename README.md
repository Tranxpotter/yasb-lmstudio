# LM Studio widget for YASB 3

A YASB 3 status-bar widget for LM Studio: which models are loaded, what they are doing
(idle / processing prompt / generating / embedding, with queue depth), GPU use, and
loading / unloading models from the bar.

## Quick start

1. Copy `widget/LmStudio` into `%USERPROFILE%\.config\yasb\widgets\LmStudio`.
2. Put the widget on a bar in `%USERPROFILE%\.config\yasb\config.yaml`:

   ```yaml
   bars:
     yasb-bar:
       widgets:
         right:
           - LmStudio
   ```

3. If the LM Studio server uses auth, add the token to `%USERPROFILE%\.config\yasb\.env`:

   ```
   LM_API_KEY=your-token
   ```

4. Reload YASB (tray icon → Reload YASB).

Remote server and CLI options are under [Configuration](#configuration).

## Requirements

- YASB 3 (the QML rewrite, docs under `docs.yasb.dev/preview`) on Windows 10/11 — `curl.exe` ships with Windows.
- LM Studio 0.4+ with the local server running (REST `/api/v1`).
- The `lms` CLI on `PATH` (ships with LM Studio 0.3.27+) for live status and TTL. Without it the
  widget still works from REST only: loaded models show as `loaded`, without live state or TTL.
- Optional: a GPU YASB's `GpuMonitor` can read (NVIDIA/AMD on Windows); otherwise the GPU strip is hidden.

## Configuration

Environment variables (in YASB's `.env`):

| Variable | Meaning |
| --- | --- |
| `LMSTUDIO_API_BASE` | server URL; default `http://localhost:1234`. A remote server: `http://192.168.1.50:1234` |
| `LMSTUDIO_API_KEY` / `LM_API_KEY` | bearer token |
| `LMSTUDIO_LMS_COMMAND` | overrides `lmsCommand`; `off` = REST only |
| `LMSTUDIO_LMS_HOST` | overrides `lmsHost` |

All other options are in the `Settings` component at the top of `widget/LmStudio/LmStudio.qml`.

| Option | Default | Meaning |
| --- | --- | --- |
| `apiBase` | `LMSTUDIO_API_BASE` or `http://localhost:1234` | LM Studio server |
| `apiKey` | `LMSTUDIO_API_KEY` or `LM_API_KEY` | bearer token; `""` = no auth |
| `lmsCommand` | `"lms"` | name, full path or argv list; `"off"` (via env) disables live status |
| `lmsHost` | `""` | host passed to the CLI (`lms ps --host`), for a remote LM Studio |
| `curlCommand` | `"curl.exe"` | name, path or argv list for the REST calls |
| `statusInterval` / `statusIntervalOpen` | 2000 / 1000 ms | `lms ps` polling closed / popup open |
| `catalogInterval` | 15000 ms | REST catalog refresh |
| `catalogTimeout` / `requestTimeout` / `statusTimeout` | 4000 / 8000 / 5000 ms | give-up times |
| `loadContextLength` | 0 | context length sent on Load; 0 = LM Studio default |
| `gpuIndex` / `gpuInterval` | 0 / 2000 | GpuMonitor card and refresh |
| `icon`, `iconSize`, `tooltip`, `hotkey` | | bar options |
| `showGpu` | `true` | show GPU usage: bar label suffix and popup GPU strip |
| `label` / `alternateLabel` | `"{loaded} {state}"` / `"{loaded}/{total} · {stateText}"` | placeholders: `{loaded} {state} {stateText} {queued} {total} {gpu} {vram} {vramPct} {temp} {power}` |
| `popupWidth`, `maxListHeight` | 480, 440 | popup geometry |
| colors, fonts, radii | theme | follow `bar.theme` |

## Using it

- Bar: chip icon + loaded count + aggregate state (`gen`, `prompt`, `embed`, `loading`, `unloading`,
  `offline`; plain count when idle) + `· GPU%` when a GPU is readable. Color follows the state.
- Left click: popup.
  - Header: `N loaded · M available` (or `Offline`).
  - GPU strip: utilization, VRAM used/total, temperature, power (hidden when no GPU is readable).
  - **Loaded** (open by default): each instance with status badge, `+N queued` badge when more
    requests wait, context length, live TTL countdown, size, quantization, and **Unload**.
  - **Available** (collapsed by default; scrolls when long): downloaded models with quantization,
    size, max context, type and **Load**.
  - Footer: **Refresh** and last update time.
- While a load runs the row shows a spinner with elapsed seconds; it stays until the polls see the
  model. Unload shows `Unloading…` until it disappears. Errors show a dismissible banner.
- Right click: toggle the alternate bar label (`{loaded}/{total} · {stateText}`).
- Hover: tooltip. Offline: red banner, Load buttons disabled, bar shows `offline`.

## Files

```
widget/LmStudio/LmStudio.qml        widget: bar item, data model, polling, actions
widget/LmStudio/LmStudioPopup.qml   popup (BackdropPopup)
config/                             YASB config home used for development and testing
test/                               mock LM Studio, fake lms/curl, driver, harness
scripts/                            dev/test launchers
NOTES.md                            design decisions
```

## Development / testing

Developed and UI-tested in a Wine container: YASB 3 source (`$YASB_SRC`) run with
`YASB_CONFIG_HOME` pointing at `config/`. Needs Wine with a Windows Python, X display `:99`
(xdotool, scrot for the driver) and `x86_64-w64-mingw32-gcc` for the shims.

```bash
export YASB_SRC=~/src/yasb               # YASB 3 source checkout
scripts/build-shims.sh                   # fake lms.exe, fake curl.exe, pdh.dll -> test/bin + Wine prefix
python3 test/mock_lmstudio.py &          # mock LM Studio on 127.0.0.1:1234 (also: test/drive.py mock up)
scripts/sync-widget.sh                   # copy widget/ -> config/widgets/LmStudio
scripts/run-yasb.sh mock                 # start YASB against the mock + fake lms/curl
scripts/run-yasb.sh                      # or live: LMSTUDIO_API_BASE/LMSTUDIO_API_KEY from the env
python3 test/drive.py shot NAME | click X Y | rclick X Y | wheel X Y N | key KEYS | state JSON | reset
```

- `config/.env` holds the mock's token (`test-token`), so YASB picks it up automatically under
  `YASB_CONFIG_HOME=config`.
- `test/mock_lmstudio.py` serves the LM Studio REST surface the widget uses, the `lms ps --json`
  source (`/_test/ps`) and control endpoints (`/_test/state` for statuses, queue, latency, auth,
  failures; catalog from `test/fixtures/catalog.json`).
- `test/drive.py mock up|down` starts/stops the mock to test offline/recovery.
- `scripts/sync-harness.sh` builds `test/harness` as a widget: the real `LmStudioPopup.qml` with
  injected GPU data (Wine has no GPU counters). Replace `LmStudio` with `LmStudioHarness` in
  `config.yaml` to preview the GPU strip and bar GPU label.
- `test/shots/` (git-ignored) collects screenshots from `drive.py shot`.

#!/bin/bash
# Run YASB 3 under Wine against config/ in this repo.
#   run-yasb.sh        live: LMSTUDIO_API_BASE / LMSTUDIO_API_KEY from the environment
#   run-yasb.sh mock   mock LM Studio (127.0.0.1:1234) + fake lms/curl shims
ROOT=$(cd "$(dirname "$0")/.." && pwd)
YASB_SRC="${YASB_SRC:?set YASB_SRC to the YASB 3 source checkout}"
MODE="${1:-live}"
# wine aborts here with TMPDIR set
unset TMPDIR
pkill -f 'python.exe main.py' 2>/dev/null
sleep 1
cd "$YASB_SRC/src" || exit 1
WIN_ROOT="Z:$(printf '%s' "$ROOT" | sed 's#/#\\#g')"
export DISPLAY="${DISPLAY:-:99}" WINEDEBUG=-all QSG_RHI_BACKEND=software QT_QUICK_BACKEND=software WINEDLLOVERRIDES="mscms=n;pdh=n"
export YASB_CONFIG_HOME="$WIN_ROOT\\config"
export WINEPATH="$WIN_ROOT\\test\\bin"
if [ "$MODE" = "live" ]; then
  # REST only: the test bed has no lms.exe
  export LMSTUDIO_LMS_COMMAND=off
fi
nohup wine "${YASB_WIN_PYTHON:-C:\\Python315\\python.exe}" main.py > "$ROOT/test/yasb-run.log" 2>&1 &
echo "started pid $!"

#!/bin/zsh
# Launch build/iWM.app through LaunchServices (so TCC checks iWM's own grant) and log to logs/.
# Usage: scripts/run.sh [--hotkey-check | --state-check | --tile-check | --display-check | --width-check | --border-check | --mouse-check | --print-trust]
set -euo pipefail
cd "${0:A:h}/.."

if [[ ! -d build/iWM.app ]]; then
    echo "error: build/iWM.app is missing; run scripts/make-app.sh first." >&2
    exit 1
fi
if pgrep -x iwm >/dev/null; then
    echo "error: iWM is already running; quit it first." >&2
    exit 1
fi

mkdir -p logs
log="$PWD/logs/iwm-$(date +%Y%m%d-%H%M%S).log"
: > $log; : > $log.err

caffeinate -dimu -t 86400 &
caffeinate_pid=$!
tail_pid=
trap 'kill $caffeinate_pid ${tail_pid:+$tail_pid} 2>/dev/null || true' EXIT

tail -q -n +1 -F $log $log.err &
tail_pid=$!

open -W --stdout $log --stderr $log.err build/iWM.app --args "$@"

sleep 0.5
kill $tail_pid 2>/dev/null || true
[[ -s $log.err ]] || rm -f $log.err
echo "log: $log"
if [[ -e $log.err ]]; then echo "stderr: $log.err"; fi

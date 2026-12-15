#!/bin/zsh
# Launch build/iWM.app through LaunchServices (so TCC checks iWM's own grant) and log to logs/.
# Usage: scripts/run.sh [--hotkey-check | --state-check | --tile-check | --display-check | --width-check | --border-check | --mouse-check | --float-border-check | --space-check | --config-check | --print-trust]
set -euo pipefail
cd "${0:A:h}/.."
source scripts/lib/iwm-proc.zsh

if [[ ! -d build/iWM.app ]]; then
    echo "error: build/iWM.app is missing; run scripts/make-app.sh first." >&2
    exit 1
fi
relaunch_installed=
caffeinate_pid=
tail_pid=
# Restarts the installed copy only when no iWM runs by then: after Ctrl-C the dev copy may live on.
cleanup() {
    kill ${caffeinate_pid:+$caffeinate_pid} ${tail_pid:+$tail_pid} 2>/dev/null || true
    [[ -n $relaunch_installed ]] || return 0
    iwm_lookup
    [[ $iwm_path != $installed_app ]] || return 0
    if [[ -n $iwm_pid ]]; then
        echo "installed iWM not restarted: a dev copy is still running"
        return 0
    fi
    open $installed_app || true
}
trap cleanup EXIT

iwm_lookup
if [[ -n $iwm_pid && $iwm_path != $installed_app ]]; then
    iwm_refusal >&2
    exit 1
fi
if [[ -n $iwm_pid ]]; then
    echo "Quitting the installed iWM (pid $iwm_pid); it restarts when this run ends."
    relaunch_installed=1
    iwm_quit $iwm_pid || exit 1
fi

mkdir -p logs
config_flag=${@[(Ie)--config]}
if (( config_flag && config_flag < $# )); then
    args=("$@")
    args[config_flag+1]=${args[config_flag+1]:A}
    set -- "${args[@]}"
fi
if (( ${@[(Ie)--config-check]} )); then
    rm -f logs/config-check.toml
    set -- "$@" --config "$PWD/logs/config-check.toml"
fi
log="$PWD/logs/iwm-$(date +%Y%m%d-%H%M%S).log"
: > $log; : > $log.err

caffeinate -dimu -t 86400 &
caffeinate_pid=$!

tail -q -n +1 -F $log $log.err &
tail_pid=$!

open -W --stdout $log --stderr $log.err build/iWM.app --args "$@"

sleep 0.5
kill $tail_pid 2>/dev/null || true
[[ -s $log.err ]] || rm -f $log.err
echo "log: $log"
if [[ -e $log.err ]]; then echo "stderr: $log.err"; fi

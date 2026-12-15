# Shared by install.sh and run.sh: find the running iWM by bundle id and quit it.
# Source it; it defines functions only.

installed_app=/Applications/iWM.app

# lsappinfo prints `pid = N` and `bundle path="..."`, or [ NULL ] when no copy runs.
# Sets iwm_pid and iwm_path to the running iWM, or both empty when none runs. An iwm process without
# a bundle (swift run) has no bundle id, so lsappinfo misses it: pgrep finds it, with iwm_path=unbundled.
iwm_lookup() {
    iwm_pid=
    iwm_path=
    _iwm_lookup_bundle
    [[ -z $iwm_pid ]] || return 0
    local bare
    bare=$(pgrep -x iwm | head -n 1) || true
    [[ -z $bare ]] || { iwm_pid=$bare; iwm_path=unbundled; }
}

# The refusal message for any running copy that is not the installed one.
iwm_refusal() {
    if [[ $iwm_path == unbundled ]]; then
        echo "error: an iwm process (pid $iwm_pid) without a bundle is running; quit it first."
        return 0
    fi
    echo "error: a dev iWM is running from $iwm_path; quit it first."
}

_iwm_lookup_bundle() {
    local pid_out path_out
    pid_out=$(lsappinfo info -only pid -app dev.iwm.app 2>/dev/null) || return 0
    path_out=$(lsappinfo info -only bundlepath -app dev.iwm.app 2>/dev/null) || return 0
    [[ $pid_out =~ 'pid"? *= *([0-9]+)' ]] || return 0
    iwm_pid=$match[1]
    [[ $path_out =~ 'bundle ?path"? *= *"([^"]+)"' ]] || { iwm_pid=; return 0; }
    iwm_path=$match[1]
}

# Sends TERM to the given pid only, then waits up to 10 s for it to exit. Never kill -9.
iwm_quit() {
    local pid=$1 i
    kill -TERM $pid 2>/dev/null || return 0
    for i in {1..50}; do
        kill -0 $pid 2>/dev/null || return 0
        sleep 0.2
    done
    echo "error: iWM (pid $pid) did not quit within 10 s; quit it by hand and try again." >&2
    return 1
}

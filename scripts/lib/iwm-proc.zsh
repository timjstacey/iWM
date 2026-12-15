# Shared by install.sh and run.sh: find the running iWM copies and quit the installed one.
# Source it; it defines functions only.

installed_app=/Applications/iWM.app

# Finds every iwm process of this user (pgrep -x -U $UID iwm) and reads its executable with ps, so a bundled,
# an installed and an unbundled (swift run) copy are all seen.
# Sets installed_pid to the copy running from /Applications/iWM.app, and other_pid and other_path to
# the first other copy (other_path is its bundle path, or "unbundled"). Empty means none.
iwm_lookup() {
    installed_pid=
    other_pid=
    other_path=
    local pid exe suffix=/Contents/MacOS/iwm
    for pid in ${(f)"$(pgrep -x -U $UID iwm || true)"}; do
        exe=$(ps -o comm= -p $pid 2>/dev/null) || continue
        if [[ $exe == $installed_app$suffix ]]; then
            installed_pid=$pid
            continue
        fi
        [[ -z $other_pid ]] || continue
        other_pid=$pid
        other_path=unbundled
        [[ $exe == *$suffix ]] && other_path=${exe%$suffix}
    done
}

# The refusal message for a running copy that is not the installed one.
iwm_refusal() {
    if [[ $other_path == unbundled ]]; then
        echo "error: an iwm process (pid $other_pid) without a bundle is running; quit it first."
        return 0
    fi
    echo "error: a dev iWM is running from $other_path; quit it first."
}

# Sends TERM to the given pid only, then waits up to 10 s for it to exit. Never kill -9.
iwm_quit() {
    local pid=$1 i
    if ! kill -TERM $pid 2>/dev/null; then
        ps -p $pid >/dev/null 2>&1 || return 0
        echo "error: cannot signal iWM (pid $pid)." >&2
        return 1
    fi
    for i in {1..50}; do
        kill -0 $pid 2>/dev/null || return 0
        sleep 0.2
    done
    echo "error: iWM (pid $pid) did not quit within 10 s; quit it by hand and try again." >&2
    return 1
}

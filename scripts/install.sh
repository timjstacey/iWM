#!/bin/zsh
# Build iWM, copy it to /Applications/iWM.app, check its Accessibility grant and start it.
# Quits a running installed copy first; refuses while a dev copy runs. Safe to rerun.
# Usage: scripts/install.sh
set -euo pipefail
cd "${0:A:h}/.."
source scripts/lib/iwm-proc.zsh

refuse_if_dev_copy() {
    iwm_lookup
    if [[ -n $iwm_pid && $iwm_path != $installed_app ]]; then
        iwm_refusal >&2
        exit 1
    fi
}

# make-app.sh deletes build/iWM.app, so check first. The installed copy keeps running during the build.
refuse_if_dev_copy
scripts/make-app.sh

refuse_if_dev_copy
if [[ -n $iwm_pid ]]; then
    echo "Quitting the installed iWM (pid $iwm_pid)"
    iwm_quit $iwm_pid || exit 1
fi

rm -rf $installed_app.new
ditto build/iWM.app $installed_app.new
rm -rf $installed_app
mv $installed_app.new $installed_app
echo "Installed $installed_app"

trust_out=$(mktemp)
trust_err=$(mktemp)
trap 'rm -f $trust_out $trust_err' EXIT
open -W -n --stdout $trust_out --stderr $trust_err $installed_app --args --print-trust
trust=$(<$trust_out)
if [[ -z $trust ]]; then trust="no trust result: $(<$trust_err)"; fi
echo $trust
if [[ $trust != *axTrusted=true* ]]; then
    echo "iWM is not trusted for Accessibility. Grant it once:"
    echo "  System Settings ▸ Privacy & Security ▸ Accessibility: enable iWM."
    echo "If iWM is listed but still untrusted, remove it from the list and run scripts/install.sh again,"
    echo "or run: tccutil reset Accessibility dev.iwm.app"
fi

open $installed_app

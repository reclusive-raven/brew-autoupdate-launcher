#!/bin/bash
# Read-only. Report configuration separately from the outcome of the last run.
set -euo pipefail
cd "$(dirname "$0")"
source ./agent.sh

result=0
echo "launcher: $dest"
if [[ -x "$dest" ]] && codesign --verify "$dest" && hash=$(cdhash "$dest"); then
  echo "cdhash: $hash"
else
  echo "launcher missing or invalid"
  result=1
fi
if [[ ! -x "$script" ]]; then
  echo "updater missing or not executable: $script"
  result=1
fi
if [[ "$(plist_value Label)" == "$label" ]] && plist_wrapped; then
  echo "plist: wrapped ($plist)"
else
  echo "plist: missing or misconfigured ($plist)"
  result=1
fi
if job=$(launchctl print "$target" 2>/dev/null); then
  if job_wrapped "$job"; then
    echo "launchd: wrapped ($target)"
  else
    echo "launchd: unexpected program or arguments ($target)"
    result=1
  fi
  awk '
    /^\t(state|run interval|last exit code|last terminating signal) = / { print }
    /^\tlast (exit code = [1-9]|terminating signal = )/ { failed=1 }
    END { exit failed }
  ' <<< "$job" || result=1
else
  echo "launchd: job unavailable ($target)"
  result=1
fi

log=$(plist_value StandardOutPath) || log="$HOME/Library/Logs/$label/$label.out"
echo "log: $log"
if [[ -f "$log" && -r "$log" ]]; then
  echo "Recent errors (last 500 lines, may include earlier runs)"
  tail -n 500 "$log" | awk '/^Error:|^sudo:|Operation not permitted|^brew-autoupdate notifier:|^Warning: notifier/ && !seen[$0]++ {
    print
    found = 1
  }
  END { if (!found) print "none found" }' | tail -n 8
else
  echo "log unavailable"
fi
exit "$result"

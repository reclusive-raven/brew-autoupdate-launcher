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
  # The tap prints /bin/date before each run, then appends its buffered output.
  LC_ALL=C awk '
    /^(Mon|Tue|Wed|Thu|Fri|Sat|Sun) [A-Z][a-z]{2} +[0-9]{1,2} [0-9]{2}:[0-9]{2}:[0-9]{2} ([-+][0-9]{2}([0-9]{2})?|[A-Za-z]+) [0-9]{4}$/ {
      started = $0
      start_line = NR
      delete seen
      count = 0
      next
    }
    started && /^Error:|^sudo:|Operation not permitted|^brew-autoupdate notifier:|^Warning: notifier/ {
      if (!seen[$0]++) errors[++count] = $0
    }
    END {
      if (!started) {
        print "Latest run unavailable (no run timestamp)"
        exit
      }
      print "Latest run: " started
      if (NR == start_line) print "no output yet"
      else if (!count) print "Errors: none found"
      else {
        first = count > 8 ? count - 7 : 1
        for (i = first; i <= count; i++) print errors[i]
      }
    }
  ' "$log"
else
  echo "log unavailable"
fi
exit "$result"

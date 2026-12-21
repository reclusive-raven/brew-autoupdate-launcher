#!/bin/bash
# Restore the agent using the installed launcher, even after a toolchain update.
set -euo pipefail
cd "$(dirname "$0")"
source ./agent.sh

require_agent
if [[ ! -x "$dest" ]] || ! codesign --verify "$dest"; then
  echo "Missing or invalid launcher. Check ./status.sh and run ./install.sh." >&2
  exit 1
fi

job=$(launchctl print "$target" 2>/dev/null) || job=
wrapped=false
if plist_wrapped; then wrapped=true; fi
if [[ "$wrapped" == true ]] && job_wrapped "$job"; then
  echo "agent: already runs through the launcher"
  exit 0
fi
if grep -Eq '^[[:space:]]+(pid = [0-9]+|state = running)$' <<< "$job"; then
  echo "agent: update in progress. Run ./wrap.sh again after it finishes." >&2
  exit 1
fi

if [[ "$wrapped" == false ]]; then
  # Stage both keys before replacing the plist. Pass paths as strings, not JSON.
  tmp=$(mktemp "$plist.XXXXXXXX")
  trap 'rm -f "$tmp"' EXIT
  cp -p "$plist" "$tmp"
  plutil -replace Program -string "$dest" "$tmp"
  plutil -replace ProgramArguments -array "$tmp"
  plutil -insert ProgramArguments.0 -string "$dest" "$tmp"
  plutil -insert ProgramArguments.1 -string "$script" "$tmp"
  mv -f "$tmp" "$plist"
  trap - EXIT
fi

if [[ -n "$job" ]]; then
  launchctl bootout "$target"
fi
# launchd can briefly hold the old job after bootout.
for attempt in 1 2 3 4 5; do
  if error=$(launchctl bootstrap "$domain" "$plist" 2>&1); then
    if job=$(launchctl print "$target") && job_wrapped "$job"; then
      echo "agent: now runs through the launcher"
      exit 0
    fi
    echo "agent: could not verify the loaded launcher. Check ./status.sh." >&2
    exit 1
  fi
  if (( attempt < 5 )); then sleep 2; fi
done
echo "agent: bootstrap failed. $error Retry with ./wrap.sh." >&2
exit 1

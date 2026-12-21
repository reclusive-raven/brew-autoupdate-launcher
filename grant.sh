#!/bin/bash
# Run both probes under the installed launcher's identity. Only use interactively.
set -euo pipefail
cd "$(dirname "$0")"
source ./agent.sh

if [[ ! -x "$dest" ]] || ! codesign --verify "$dest"; then
  echo "Missing or invalid launcher. Run ./install.sh first." >&2
  exit 1
fi
if [[ ! -x build/disclaim || src/disclaim.c -nt build/disclaim ]]; then
  ./build.sh >/dev/null
fi

probe() { build/disclaim "$dest" "$@"; }

cache=$(brew --cache)
[[ -n "$cache" ]] || { echo "brew returned an empty cache path." >&2; exit 1; }
echo "Removable Volumes: click Allow if macOS asks about brew-autoupdate-launcher."
if ! probe /bin/ls "$cache" >/dev/null; then
  echo "Cannot read $cache. Check the mount, directory and Removable Volumes access." >&2
  exit 1
fi
echo "Cache access: ok"

app=$(find /Applications -maxdepth 1 -type d -name '*.app' -user "$(id -un)" -print -quit)
if [[ -z "$app" ]]; then
  echo "App Management untested. No user-owned app in /Applications." >&2
  exit 1
fi

# Create only our own file and remove it under the same identity.
if error=$(LC_ALL=C probe /bin/sh -c '
  file=$(/usr/bin/mktemp "$1/.brew-autoupdate.XXXXXXXX") || exit 1
  /bin/rm -f "$file"
' sh "$app" 2>&1); then
  echo "App Management: write test passed for $app"
  exit 0
fi

echo "$error" >&2
if [[ "$error" == *"Operation not permitted"* ]]; then
  echo "Check brew-autoupdate-launcher in App Management, then rerun ./grant.sh." >&2
  open "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles"
fi
exit 1

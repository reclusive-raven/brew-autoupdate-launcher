#!/bin/bash
# Build and install, then wrap the agent. For plist repairs alone use ./wrap.sh.
set -euo pipefail
cd "$(dirname "$0")"
source ./agent.sh

if (( $# > 1 )) || [[ $# == 1 && $1 != --replace ]]; then
  echo "usage: ./install.sh [--replace]" >&2
  exit 64
fi
require_agent
./build.sh >/dev/null
binary=build/brew-autoupdate-launcher
new=$(cdhash "$binary")
if [[ -e "$dest" || -L "$dest" ]]; then
  current=$(cdhash "$dest") || current=unknown
  if [[ "$current" == "$new" ]]; then
    echo "launcher: installed copy matches this build ($new), left in place"
    exec ./wrap.sh
  fi
  if [[ ${1:-} != --replace ]]; then
    echo "launcher: installed cdhash $current differs from this build's $new." >&2
    echo "Use ./wrap.sh to keep the installed copy. Replacing it drops its TCC grants." >&2
    echo "To replace deliberately, run ./install.sh --replace followed by ./grant.sh." >&2
    exit 1
  fi
fi

# Rename a new inode into place so an active process keeps its signed image.
mkdir -p "$dest_dir"
tmp=$(mktemp "$dest_dir/.launcher.XXXXXXXX")
trap 'rm -f "$tmp"' EXIT
cp -p "$binary" "$tmp"
mv -f "$tmp" "$dest"
trap - EXIT
echo "launcher: installed $new. Run ./grant.sh for this build."
exec ./wrap.sh

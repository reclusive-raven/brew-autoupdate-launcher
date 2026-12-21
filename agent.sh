# shellcheck shell=bash
# Shared by the installer, permission helper and agent commands.
label=com.github.domt4.homebrew-autoupdate
domain="gui/$(id -u)"
# shellcheck disable=SC2034 # Used by wrap.sh and status.sh.
target="$domain/$label"
dest_dir="$HOME/Library/Application Support/brew-autoupdate-launcher"
dest="$dest_dir/brew-autoupdate-launcher"
plist="$HOME/Library/LaunchAgents/$label.plist"
script="$HOME/Library/Application Support/$label/brew_autoupdate"

cdhash() {
  codesign -dvvv "$1" 2>&1 | awk -F= '/^CDHash=/ {print $2; found=1} END {exit !found}'
}

plist_value() {
  plutil -extract "$1" raw "$plist" 2>/dev/null
}

require_agent() {
  if [[ ! -x "$script" || "$(plist_value Label)" != "$label" ]]; then
    echo "Missing or invalid homebrew-autoupdate agent. Run brew autoupdate start first." >&2
    exit 1
  fi
}

plist_wrapped() {
  [[ "$(plist_value Program)" == "$dest" &&
     "$(plist_value ProgramArguments)" == 2 &&
     "$(plist_value ProgramArguments.0)" == "$dest" &&
     "$(plist_value ProgramArguments.1)" == "$script" ]]
}

# launchctl print includes the environment. Only inspect the job fields.
job_wrapped() {
  launcher="$dest" updater="$script" awk '
    { sub(/^[[:space:]]+/, "") }
    /^program = / { program = ($0 == "program = " ENVIRON["launcher"]) }
    /^arguments = [{]$/ { in_args = 1; next }
    in_args && $0 == "}" { in_args = 0; next }
    in_args { arg[++count] = $0 }
    END {
      exit !(program && !in_args && count == 2 &&
             arg[1] == ENVIRON["launcher"] && arg[2] == ENVIRON["updater"])
    }
  ' <<< "$1"
}

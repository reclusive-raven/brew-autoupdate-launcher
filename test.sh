#!/bin/bash
# macOS integration tests. The real agent, launcher and applications stay untouched.
set -euo pipefail
cd "$(dirname "$0")"
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
export HOME="$sandbox/test home"
mkdir -p "$HOME" "$sandbox/bin"
cp -R src ./*.sh "$sandbox/"
cd "$sandbox"
export PATH="$sandbox/bin:/usr/bin:/bin:/usr/sbin:/sbin"
source ./agent.sh

fail() { echo "FAIL: $*" >&2; exit 1; }
expect_exit() {
  local expected=$1 actual=0 output
  shift
  output=$("$@" 2>&1) || actual=$?
  [[ "$actual" == "$expected" ]] || fail "$* returned $actual, expected $expected. $output"
  echo "$output"
}

cat > bin/launchctl <<'MOCK'
#!/bin/bash
set -eu
source ./agent.sh
case "$1" in
  print)
    [[ "$2" == "$target" && -f loaded ]] || exit 113
    cat loaded ;;
  bootout)
    [[ "$2" == "$target" ]]
    echo bootout >> changes
    rm loaded ;;
  bootstrap)
    [[ "$2" == "$domain" && "$3" == "$plist" ]]
    echo bootstrap >> changes
    [[ ! -f blocked ]] || exit 5
    printf '\tprogram = %s\n\targuments = {\n\t\t%s\n\t\t%s\n\t}\n' \
      "$(plist_value Program)" "$(plist_value ProgramArguments.0)" "$(plist_value ProgramArguments.1)" > loaded
    echo $'\tlast exit code = 0' >> loaded
    if [[ -f stale ]]; then sed -i '' 's/brew_autoupdate$/old_script/' loaded; fi ;;
  *) exit 64 ;;
esac
MOCK
printf '#!/bin/bash\nexit 0\n' > bin/sleep
chmod +x bin/*
[[ "$(command -v launchctl)" == "$sandbox/bin/launchctl" ]] || fail "missing launchctl mock"

expect_exit 1 ./install.sh
[[ ! -e "$dest" ]] || fail "installed without an agent"
mkdir -p "$(dirname "$plist")" "$(dirname "$script")"
cp /usr/bin/false "$script"
plutil -create xml1 "$plist"
plutil -insert Label -string "$label" "$plist"
plutil -insert Program -string "$script" "$plist"
plutil -insert ProgramArguments -array "$plist"
plutil -insert ProgramArguments.0 -string "$script" "$plist"
plutil -insert StartInterval -integer 86400 "$plist"
plutil -insert StandardOutPath -string "$HOME/test.log" "$plist"
expect_exit 1 ./wrap.sh
touch blocked
expect_exit 1 ./install.sh
plist_wrapped || fail "installer did not wrap plist"
[[ "$(plist_value StartInterval)" == 86400 ]] || fail "schedule changed"
inode=$(stat -f %i "$dest")
expect_exit 1 ./status.sh
rm blocked
./install.sh
[[ -f loaded && "$(stat -f %i "$dest")" == "$inode" ]] || fail "retry failed or replaced launcher"
mv build.sh disabled-build
: > changes
./wrap.sh
./status.sh
[[ ! -s changes ]] || fail "healthy job reloaded"

# A successful bootstrap alone is insufficient. Also verify the loaded arguments.
rm loaded
touch stale
expect_exit 1 ./wrap.sh
rm stale
expect_exit 1 ./status.sh
echo $'\tstate = running' >> loaded
expect_exit 1 ./wrap.sh
[[ -f loaded ]] || fail "stopped a running job"
sed -i '' '/state = running/d' loaded
./wrap.sh
grep -q bootout changes || fail "stale job not reloaded"
sed -i '' 's/exit code = 0/exit code = 1/' loaded
cat > "$HOME/test.log" <<'LOG'
Sun Dec  6 21:23:56 UTC 2026
sudo: stale password error
Error: test cask failed
Mon Dec  7 08:07:26 -0800 2026
Error: test cask failed
Error: test cask failed
LOG
# A failure can occur well before the last 500 lines of a verbose upgrade.
awk 'BEGIN { for (i = 0; i < 550; i++) print "Downloading..." }' >> "$HOME/test.log"
echo 'Warning: notifier failed' >> "$HOME/test.log"
report=$(expect_exit 1 ./status.sh)
[[ "$report" == *"last exit code = 1"* && "$report" == *"Warning: notifier failed"* ]] || fail "$report"
[[ "$report" != *"stale password"* && $(grep -c 'test cask failed' <<< "$report") == 1 ]] || fail "$report"

# The tap writes a timestamp immediately and appends the captured output later.
echo 'Mon Dec 21 19:47:04 +0530 2026' >> "$HOME/test.log"
report=$(expect_exit 1 ./status.sh)
[[ "$report" == *"no output yet"* && "$report" != *"notifier failed"* ]] || fail "$report"
sed -i '' 's/exit code = 1/exit code = 0/' loaded
echo 'Already up-to-date.' >> "$HOME/test.log"
report=$(expect_exit 0 ./status.sh)
[[ "$report" == *"19:47:04 +0530"* && "$report" == *"none found"* && "$report" != *"notifier failed"* ]] || fail "$report"

echo 'Tue Dec 22 10:11:12 UTC 2026' >> "$HOME/test.log"
awk 'BEGIN { for (i = 1; i <= 9; i++) print "Error: item", i }' >> "$HOME/test.log"
report=$(expect_exit 0 ./status.sh)
[[ "$report" == *"10:11:12 UTC"* && "$report" != *"item 1"* && $(grep -c '^Error: item' <<< "$report") == 8 ]] || fail "$report"

echo 'Error: undated failure' > "$HOME/test.log"
report=$(expect_exit 0 ./status.sh)
[[ "$report" == *"no run timestamp"* && "$report" != *"undated failure"* ]] || fail "$report"

# Restore a regenerated plist with no compiler, retaining the installed inode.
plutil -replace Program -string "$script" "$plist"
plutil -remove ProgramArguments.0 "$plist"
./wrap.sh
plist_wrapped && [[ "$(stat -f %i "$dest")" == "$inode" ]] || fail "rewrap failed"
mv disabled-build build.sh
codesign --force --sign - --identifier test.different "$dest"
before=$(cdhash "$dest")
expect_exit 1 ./install.sh
[[ "$(cdhash "$dest")" == "$before" ]] || fail "replaced a differing launcher"
./install.sh --replace
[[ "$(cdhash "$dest")" == "$(cdhash build/brew-autoupdate-launcher)" ]] || fail "replace failed"

expect_exit 64 build/disclaim
expect_exit 127 build/disclaim "$HOME/missing"
expect_exit 42 build/disclaim /bin/sh -c 'exit 42'
expect_exit 143 build/disclaim /bin/sh -c 'kill -TERM $$'

# Simulate the grant probes in the disposable home, without requesting any grants.
# shellcheck disable=SC2016 # Expand HOME inside the mock.
printf '#!/bin/bash\necho "$HOME/cache"\n' > bin/brew
# shellcheck disable=SC2016
printf '#!/bin/bash\nif [[ -d "$HOME/Test App.app" ]]; then echo "$HOME/Test App.app"; fi\n' > bin/find
printf '#!/bin/bash\ntouch opened\n' > bin/open
printf '#!/bin/bash\nshift\nexec "$@"\n' > build/disclaim
chmod +x bin/* build/disclaim
mkdir "$HOME/cache"
expect_exit 1 ./grant.sh
[[ ! -f opened ]] || fail "opened Settings without an app"
mkdir "$HOME/Test App.app"
touch "$HOME/Test App.app/.homebrew-write-test"
./grant.sh
[[ -e "$HOME/Test App.app/.homebrew-write-test" ]] || fail "removed existing file"
[[ -z "$(/usr/bin/find "$HOME/Test App.app" -name '.brew-autoupdate.*')" ]] || fail "left a probe"
cat > build/disclaim <<'MOCK'
#!/bin/bash
if [[ "$2" == /bin/sh ]]; then
  echo "mktemp: Operation not permitted" >&2
  exit 1
fi
MOCK
expect_exit 1 ./grant.sh
[[ -f opened ]] || fail "missing Settings prompt after denial"
echo "Tests passed"

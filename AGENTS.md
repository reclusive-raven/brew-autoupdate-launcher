# AGENTS.md

## What this is

A tiny C launcher that the `com.github.domt4.homebrew-autoupdate` launch agent runs in place of the tap's `brew_autoupdate` script. It exists only so macOS TCC attributes the job's file access to a binary that holds the right grants, which is what lets `HOMEBREW_CACHE` live on an external volume. `README.md` has the why.

## Commands

- `./status.sh` reads the installed signature, saved plist, loaded job and errors since the tap's latest `/bin/date` line. A nonzero last exit can be a Homebrew failure even when both configurations match.
- `./wrap.sh` restores the wrapper without rebuilding. Use it after `brew autoupdate start` or a failed bootstrap.
- `./build.sh` builds both programs in `build/`. `./install.sh` installs if absent or identical, then calls `./wrap.sh`.
- `./install.sh --replace` deliberately replaces a differing binary. Follow with `./grant.sh` at the Mac.

## Verification

Use `./test.sh` for changes to the scripts and helper. The tests use a temporary home, real signing and plist tools, a fake launchctl and simulated access checks. Run `shellcheck -x *.sh` for shell changes. Use `./status.sh` for read-only inspection of the actual job.

For a runtime launcher change requiring live verification, check `brew outdated` first. A kickstart really upgrades packages. Avoid it while an app due for upgrade is in use or another upgrade is running. When appropriate, run `launchctl kickstart gui/$(id -u)/com.github.domt4.homebrew-autoupdate` and check the completed run's exit code and log for access failures. Never use a real upgrade to exercise installer failure paths.

## Invariants

Each of these breaks the job silently, which is the failure mode this repo exists to end.

- **Spawn, never exec.** TCC looks up the responsible process's identity when the check happens. After an exec that process is `/bin/sh` again, and the grants stop applying.
- **The installed binary is what TCC trusts.** Grants are keyed on `~/Library/Application Support/brew-autoupdate-launcher/brew-autoupdate-launcher` plus its cdhash. Moving it, re-signing it, or replacing it with a different build drops both, and a background job cannot ask for them back. The only way to replace it is `./install.sh --replace` followed by `./grant.sh`, with someone at the Mac to click Allow and flip the App Management toggle.
- **The build is reproducible, and that is load-bearing.** It is what lets `install.sh` treat an unchanged tree as a no-op. Comment edits keep the cdhash, and so does building from any directory. Code, flags, the signing identifier, or a toolchain update change it. The output also depends on how `-o` is spelled: a bare `-o brew-autoupdate-launcher` run from inside `build/` reproduces the installed copy, while `-o build/brew-autoupdate-launcher` or an absolute path links identical code to a different cdhash (observed with Apple clang 21.0.0). Keep `build.sh` linking from inside `build/`.
- **A toolchain update is not a reason to replace.** A Command Line Tools or SDK update changes the cdhash of unchanged source, and `install.sh` then refuses. If `src/launcher.c` did not change, keep the installed copy and run `./wrap.sh` for any plist repair; `--replace` would drop the grants for nothing.
- **Keep the installed copy on internal storage.** A launchd `Program` on an external volume can hang or fail to spawn, so never point the plist at a build inside a checkout that lives on one.
- **Replace by copy-then-rename**, as `install.sh` does. Writing over the file in place invalidates the signature of a run in progress.

## The tap

The tap owns the updater and plist. Patch only `Program` and `ProgramArguments`. Preserve the schedule, log and other settings. Back up the log before using the tap's delete command. The old `quiet_system` crash was observed on tap commit `0ea0c0f`. Check the installed tap before assuming that workaround applies.

# brew-autoupdate-launcher

Run [homebrew-autoupdate](https://github.com/domt4/homebrew-autoupdate) with a Homebrew cache on an external drive. This small C launcher gives the scheduled job its own macOS privacy identity.

## Everyday use

From this directory on a Mac with an existing installation, run `./status.sh` to check the launcher and the most recent update. After `brew autoupdate start` regenerates the LaunchAgent, run `./wrap.sh`. It uses the installed launcher without compiling, replacing it or requesting permissions.

| Command | When to use it |
|---|---|
| `./status.sh` | Inspect the installed signature and cdhash, saved plist, loaded job, last exit status and errors from the latest run. Read-only. |
| `./wrap.sh` | Restore the wrapper or retry a failed load. An already wrapped, loaded job stays in place. |
| `./install.sh` | Build, install and wrap for the first time. An identical launcher stays in place. A different build requires explicit replacement. |
| `./grant.sh` | Test access interactively after first install, deliberate replacement or a permission reset. |

`./status.sh` exits nonzero for a missing or invalid setup, a failed last run or a reported terminating signal. A job can be correctly wrapped even when a Homebrew upgrade failed. For example, a cask may require an interactive sudo password. Status does not exercise either permission.

The tap writes a date line at the start of each run and appends the captured output when the commands finish. Status shows up to eight distinct error lines after the latest timestamp. While the output is pending, launchd may still show the previous exit code. If the log has no recognizable timestamp, status leaves out undated errors.

## First install

Requires macOS, Command Line Tools and the Homebrew autoupdate tap. Set `HOMEBREW_CACHE` to the external cache in your Homebrew configuration. Configure the schedule with `brew autoupdate start` first. Then run `./install.sh`, followed by `./grant.sh` while at the Mac.

1. Allow Removable Volumes if prompted. The probe lists the directory reported by `brew --cache` under the launcher's identity.
2. For App Management, the probe creates and removes a unique temporary file inside a user-owned app in `/Applications`. If macOS denies access with `Operation not permitted`, check the launcher in the Settings pane that opens and rerun `./grant.sh`. If there is no suitable app, the test reports that it could not run.

The tap owns the updater script, schedule and log. The wrapper changes only `Program` and `ProgramArguments` in the `com.github.domt4.homebrew-autoupdate` plist. It checks the loaded job as well as the file, and refuses to reload a running update. Loading an agent configured with `RunAtLoad` can start an update immediately.

## Why keep the installed launcher?

When launchd runs the tap's shell script directly, macOS can deny the shell access to the external volume. The unattended job cannot ask for permission, so `brew update` fails and subsequent upgrades never start. The launcher spawns the script and waits, retaining responsibility for its child throughout the run. An `exec` would give that role back to the shell.

Both grants depend on the installed path under `~/Library/Application Support/brew-autoupdate-launcher/` and the binary's code directory hash (cdhash). Even a toolchain update can change the hash. Keep the installed copy and use `./wrap.sh` for routine repairs. Only when a new binary is necessary, run `./install.sh --replace` and then `./grant.sh` to restore permissions.

## Development

`./build.sh` builds `src/launcher.c` and `src/disclaim.c` into `build/` without installing them. Only the interactive grant helper uses the private libSystem function `responsibility_spawnattrs_setdisclaim`, which a future macOS release could change.

`./test.sh` exercises installation, retries, replacement safeguards, status and grant handling in a temporary home with a simulated launchd and permission probes. It uses the real macOS compiler, codesign and plutil. It never runs Homebrew upgrades or requests grants.

[MIT license](LICENSE)

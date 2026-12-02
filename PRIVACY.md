# Privacy and security

**The Unmounter has no telemetry, analytics, accounts, or cloud features. It has no client that sends data over the network, no server that listens on a port, and no global keyboard monitor or key logger.** Codex helped build the app. The installed app makes no AI calls.

## What it reads on your Mac

The Unmounter lists external drives using macOS device and volume metadata. When you select a drive to eject or investigate, it checks which local processes have files or folders open on that drive. That can include filenames and paths, app and process names and IDs, and whether a file is open for writing. The app can show that information in the Investigator. Its code does not read the contents of your documents, photos, or other files on the drive.

The disk worker passes inspection results to the interface through a private, unlinked temporary file. The app keeps no history of filenames, process lists, or diagnostics. It does keep empty lock files in your user Library cache to prevent two eject or stop requests from operating on the same drive at the same time. macOS can keep its own logs and independently check an app's signature or notarization.

## What it can do

The app runs as your user with no privileged helper. It uses standard macOS unmount and eject commands for the selected drive. The Investigator can reveal a file in Finder or bring an app forward. Automatic process intervention is limited to a normal quit request for Finder and narrowly matched handling of Apple's AirDrop extension. Stopping other eligible blockers requires your confirmation. A stop request can discard unsaved work in the process you choose.

## What we verified on macOS 26.5

- The installed 1.7 bundle passed signature integrity verification. Its packaged Ruby and JavaScript helpers matched the public source byte for byte. The decompiled interface script matched apart from a trailing blank line.
- Source review found no networking code, listening service, global keyboard hooks, or telemetry. The app uses local macOS utilities and frameworks. The open-file inspection utility runs with DNS and service-name lookups disabled.
- A 25-second observation took 158 socket samples of the installed app and its visible descendants, alongside an APFS test on a disposable disk image. It found no IPv4 or IPv6 sockets. Sampling can miss very short-lived connections and cannot establish a permanent network restriction.
- The build has Hardened Runtime enabled and no declared entitlements. It does not use App Sandbox or an OS-enforced network deny rule. The current signature is ad hoc. The final Developer ID-signed and notarized archive still needs a repeat of these checks before distribution.

## Check it yourself

You can read the entire [app source](src/) in three files. [The disk worker](src/engine.rb) performs the local checks. [The interface](src/app.js) displays what it finds. [The quit helper](src/quit.js) asks a selected app to close. [The build script](scripts/build) shows what goes into the ZIP.

Open the app, then run these commands in Terminal from a checkout of the matching source version. Change the path if you installed the app elsewhere.

```sh
scripts/verify-privacy "$HOME/Applications/The Unmounter.app" 30
```

The script checks the bundle's signature integrity, compares its packaged scripts and artwork with the checkout, and watches the running app and visible child processes for IPv4 and IPv6 sockets. Click **Refresh** or **Investigate** during the check to include those actions. The script runs locally and reports its findings in Terminal.

For a manual spot check, look up the app's PID in Activity Monitor and run `/usr/sbin/lsof -nP -a -p PID -i`. Replace `PID` with that number or a comma-separated list that includes any running helpers. An empty result means the command found no matching sockets at that moment. Review the [disk safety tests](TEST-RESULTS.md) for what happens during an eject.

Apple signing and notarization are separate from this project's privacy checks. [Release checklist](RELEASE.md)

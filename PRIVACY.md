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

You can do these checks with tools that come with macOS.

1. **Look for network activity.** Open Activity Monitor and select the **Network** tab. Find The Unmounter and watch its sent and received bytes while using **Refresh** and **Investigate**. For a socket check, get its PID from Activity Monitor and run `/usr/sbin/lsof -nP -a -p PID -i` in Terminal. Replace `PID` with that number or a comma-separated list that includes any running helpers. A socket marked `LISTEN` is a listening port. An empty result means the command found no matching sockets at that moment. Repeat the check while using the app. Short-lived connections can fall between checks.
2. **Check keyboard permissions.** Open **System Settings → Privacy & Security → Input Monitoring**. The Unmounter works with that permission off. This checks which apps you’ve allowed to monitor global input. [Apple’s Input Monitoring guide](https://support.apple.com/guide/mac-help/mchl4cedafb6/mac)
3. **Check who signed the app.** In Terminal, run `/usr/sbin/spctl --assess --type execute --verbose=4 "/Applications/The Unmounter.app"`. Change the path if you installed it somewhere else. For the public download, look for acceptance and the expected Developer ID publisher. The tested 1.7 local build was ad hoc and failed this check. Public distribution signing is pending. Gatekeeper checks distribution trust. The privacy checks above cover observed behavior. [Apple’s notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
4. **Inspect the code in the bundle.** From a checkout of the matching version, run the following. The two `cmp` commands are silent when the files match. The interface in the tested 1.7 bundle decompiles with an extra blank line at the end.

   ```sh
   app="/Applications/The Unmounter.app"
   /usr/bin/cmp src/engine.rb "$app/Contents/Resources/engine.rb"
   /usr/bin/cmp src/quit.js "$app/Contents/Resources/quit.js"
   /usr/bin/osadecompile "$app/Contents/Resources/Scripts/main.scpt" | /usr/bin/diff -u src/app.js -
   ```

The [source](src/) and [build recipe](scripts/build) show what the app does and how it is packaged. The checked-in build recipe is available for anyone who wants to build their own copy.

### Optional project script

If you prefer a single command, our [verification script](scripts/verify-privacy) automates the file comparisons and samples internet sockets. It is maintained by this project and is an optional shortcut for the manual checks. Run it from a matching checkout with the app open.

```sh
scripts/verify-privacy "/Applications/The Unmounter.app" 30
```

[Disk safety test results](TEST-RESULTS.md) · [Release checklist](RELEASE.md)

# The Unmounter

I built The Unmounter because I got tired of my Mac telling me a drive was “in use” without saying what was using it.

Click **Eject** beside your drive, USB stick, or SD card. If macOS refuses, open **Investigate** to see which app or file is holding it up. Save your work, close what’s open, and try again. When you see **Safe to unplug**, you’re good to go.

## Privacy you can verify

**No telemetry, no network client, no listening service, and no global keyboard monitoring.** The app checks drive metadata and open file paths locally to explain eject refusals. You can check the running app with built-in macOS tools and inspect the code in the bundle.

[See what the app accesses and how to verify it](PRIVACY.md#check-it-yourself) · [Read the disk safety test results](TEST-RESULTS.md)

## How I built and tested it

I used Codex extensively to write, revise, and test The Unmounter. I set the requirements and tried the app on my Mac. The app itself doesn’t use AI when it runs, and it has no telemetry.

While reviewing the eject logic, we found that a program could be closed just because it had a folder open on the drive. The app now leaves ordinary blockers for you to review in **Investigate**, and it waits for macOS to confirm a normal eject before saying **Safe to unplug**.

The test suite completed **80 eject and remount cycles** across three development stages, including **24 on the 1.7 worker**. Every post-remount file checksum matched. The tests also exercised drive swaps, failed ejects, and an attempt to stop a process that was still writing. The stress tests used disposable disk images on one Mac. Physical SD cards, USB drives, broader macOS compatibility, and the signed download still need testing.

[Read the test results](TEST-RESULTS.md) · [See the automated tests](tests/) · [Follow the release checklist](RELEASE.md)

## How it protects data

The worker identifies physical media and follows its partitions and APFS volumes. It checks the device identity again before unmount and eject. It uses normal macOS unmount and eject commands. A quiet file can still contain unsaved changes. Ordinary file holders go to the Investigator for review. Automatic intervention is limited to a normal quit request for Finder and narrowly matched AirDrop helper handling. A manually confirmed stop can discard unsaved work, including work on another drive. macOS, hardware errors, and limited process visibility can prevent a confirmed eject.

When the selected drive hosts a mounted read-only disk image, the app tries to detach that image cleanly. The Investigator also offers **Force Eject** for a stuck drive. This requires confirmation and refuses when it sees a writer, possible transfer activity, or a mounted disk image that could not be detached safely. A snapshot of open files cannot detect every kind of pending work. If an app is running directly from the drive, **Quit app and retry** requests a normal quit and waits for the app to close before retrying the eject.

## Build and test

On a Mac with the system Ruby, REXML, AppKit, osacompile, diskutil, lsof and hdiutil available, run the following from the repository root.

```sh
scripts/build
/usr/bin/ruby tests/discovery.rb
/usr/bin/ruby tests/faults.rb
/usr/bin/ruby tests/process_safety.rb
/usr/bin/ruby tests/busy_files.rb
/usr/bin/ruby tests/soak.rb 6 APFS
```

The build produces `build/local-build.zip` for local testing. The soak test accepts HFS+, APFS, ExFAT and “MS-DOS FAT32”. It creates a new disk image, matches its backing file and virtual-device type, writes randomized data, ejects, remounts and checks SHA-256. The GitHub Actions workflow runs tests on changes and schedules longer nightly runs when enabled on GitHub.

## Reporting a problem

Include the app version, macOS version, drive type, file system, and what happened. Redact personal filenames and device identifiers from screenshots.

## Distribution status

Version 1.9 is a local release candidate. See RELEASE.md for the signed distribution procedure, open compatibility questions and hardware tests. Public licensing and the support contact are pending publisher decisions.

# Release decision

Hold public downloads. On 2 December 2026 the local candidate ran on an Apple Silicon Mac with macOS 26.5. Its ad-hoc signature passes local integrity verification. Apple's distribution preflight reports an ad-hoc signature and a missing notary ticket. Gatekeeper rejects the build in a distribution assessment. This Mac reported zero valid code-signing identities.

## Candidate changes

- Automatic intervention now leaves unrelated processes running even when one has a working directory on the selected disk. Those cases go to the Investigator. Finder receives a normal quit request. The known AirDrop extension has a narrowly scoped termination path.
- The worker serializes Investigator stop actions with ejection on the same drive, checks whether the launching app is still present before sensitive work, and hands prolonged observed activity back to the Investigator.
- Removed unused camera, microphone, contacts and other boilerplate purpose strings from the packaged app. Temporary diagnostic output is unlinked after opening. The local build enables Hardened Runtime and builds from source into a fresh bundle.

## Trusted release channel

The publisher can distribute directly through a website or GitHub Releases. Use one canonical download link, a versioned archive, notes that say what changed, and a SHA-256 of the final stapled build. Publish the exact source tag and known limitations with each release. Offer a private way to report suspected data loss. For a first version, manual signed updates keep the update path straightforward. Decide how long prior macOS versions receive fixes and how users can find the last known-good release.

For direct distribution, obtain a Developer ID Application certificate under the intended Apple Developer Program account. On a signing Mac with Apple developer tools, configure a notarytool Keychain profile. Run scripts/package-release with DEVELOPER_ID_APPLICATION and NOTARY_PROFILE set. This script signs with a secure timestamp and hardened runtime, submits a ZIP to Apple, staples and validates the ticket on the app, checks Gatekeeper, repacks it and hashes the final ZIP. It does not publish. The script passed shell syntax checking; the credentialed workflow remains untested.

Download the exact staged ZIP through a browser on a clean Mac and test the quarantined first launch under a standard account with default security settings. Check the displayed publisher, permissions, denied-permission behavior, offline ticket validation, subsequent launches and replacing an older version. Test the final archive again after uploading. Keep signing credentials out of the repository.

Apple's instructions cover [direct distribution](https://developer.apple.com/developer-id/) and [notarization and stapling](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). GitHub documents [release assets and tags](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases).

## Acceptance before inviting the public

1. Decide and publish an explicit macOS and architecture support matrix. Run the workflow and UI on every advertised combination. The present app launches /usr/bin/ruby and uses REXML. Apple treats the system runtime as a legacy compatibility dependency. Bundle a maintained runtime, replace the worker with native code, or narrowly declare tested compatibility with a clear missing-runtime error. [Apple's runtime guidance](https://developer.apple.com/documentation/macos-release-notes/macos-catalina-10_15-release-notes)
2. Use expendable physical media for FAT32/exFAT SD cards in built-in and USB readers, USB flash drives, APFS SSDs via hubs, encrypted and locked volumes, and multiple identical drives. Include backups, active copies in both directions, save prompts, empty/read-only media and sleep/wake. Test disconnects during operations on test media. Record drive, OS, expected result, remounted checksums and filesystem verification.
3. Independently review process termination, mapped files and the AirDrop exception. Activity samples cannot prove the absence of pending work. Process and device checks and kernel operations are separate calls. Root-owned holders can be invisible. Test permission denial, protected services, and how the UI recovers after an OS command stalls. The activity wait budget does not time-limit a hung diskutil call.
4. Test keyboard-only use, VoiceOver, long volume names, several disks, localized macOS command output, and a user who has never heard of a PID. The interface is English. Check that long explanations and localized errors fit.
5. Pick the publisher name, license, privacy/support contact, pricing and canonical URL. Start with a small opt-in beta using backed-up data. Treat any unconfirmed “safe to unplug” message, damaged file or unexplained process stop as a reason to suspend rollout.

## Launch communication

For a Reddit beta post, disclose authorship and AI assistance, describe one concrete comparison with Finder, list tested systems and media, state pricing, and link to the signed release, test evidence and known limitations. Invite reports from users with spare SD cards and USB drives. Avoid promising universal safe ejection. At publication, recheck the community's current moderation rules and eligibility. r/MacApps offers a monthly App Pile route for projects that do not qualify for the main feed. [Moderator instructions](https://www.reddit.com/r/macapps/comments/1xo5ky1/rmacapps_moderation_update_phase_4_clearer_rules/)

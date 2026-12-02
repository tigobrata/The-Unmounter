# Security policy

The Unmounter is a macOS disk eject utility. Version 1.7 is a local release candidate. See the [release checklist](RELEASE.md) for signing, notarization, and hardware testing status.

## Report a security or data-loss issue

Please report issues such as unexpected network activity, a process stopping without the expected confirmation, a drive incorrectly marked safe to unplug, or suspected data loss.

If the [Security tab](https://github.com/tigobrata/The-Unmounter/security) offers **Report a vulnerability**, use that private form. Otherwise, [open an issue](https://github.com/tigobrata/The-Unmounter/issues/new) asking the maintainer for a private reporting channel. Keep repro details, logs, personal filenames, and device identifiers out of that public issue.

In a private report, include the app version or commit, macOS version, drive type and file system if relevant, what happened, and the steps that led to it. Redact personal information and share only the details needed to investigate.

The [privacy notes](PRIVACY.md) explain the app’s local data access and how to inspect its behavior using macOS tools. The [test results](TEST-RESULTS.md) record the drive safety checks and their limits.

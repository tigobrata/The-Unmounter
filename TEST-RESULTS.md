# Test evidence · 2 December 2026

**Environment:** macOS 26.5 (25F71), Apple Silicon. **Candidate:** 1.7, build 8. **Decision:** continue private testing.

| Run | Outcome |
| --- | --- |
| Starting worker, HFS+ stress run | 24 clean ejects and 24 post-remount SHA-256 matches |
| Intermediate hardening build, four simultaneous format runs | 8 cycles each for APFS, HFS+, exFAT and FAT32, with 32 post-remount SHA-256 matches |
| Final worker | 12 additional APFS cycles plus 3 cycles on each of the four formats; 24 post-remount SHA-256 matches |
| Fault and discovery fixtures on final source | 30 passes through 7 grouped checks, giving 210 passing results. Covered media replacement, remount during eject, transient/permanent OS refusal, failed file inspection, concurrent eject and device inclusion/exclusion. |
| Real processes on disposable media | Changing writer survived an Investigator force-stop request; stale review refused; a filename containing a newline resolved correctly. Unrelated directory holder survived repeated automatic escalation. Lost-parent check stopped before disk discovery. |
| Installed GUI | 10 cycles of Refresh, Investigate, Check again and Close. No app crash or failed cycle. |
| Physical external APFS SSD | 20 read-only discovery and inspection cycles. The device was connected with no mounted volumes; identity and mount state remained stable. No file writes or ejects were part of this hardware run. |
| Distribution assessment | Local integrity check passed. Gatekeeper rejected the candidate. Distribution preflight reported ad-hoc signing and a missing notary ticket. |

The soak suite alternated clean closes and temporary open writers, used randomized payloads, and compared the full file after remount. The 80 successful cycles span three development stages. Of these, 24 ran against the final worker. Three initial test setups failed before completing their runs. The harness was corrected for macOS temporary-path aliases, FAT volume labels, and exFAT fixture creation. Successful reruns appear above. Test cleanup now avoids recursive deletion of a mount directory.

This evidence covers one Mac and synthetic disk media in the stress suite. Independent testing on physical SD cards, USB drives, other macOS releases and a browser-downloaded notarized build remains open.

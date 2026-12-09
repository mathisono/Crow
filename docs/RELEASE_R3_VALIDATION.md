# Crow v0.0.3-r3 validation — 2026-12-09

## What was fixed

The AREDN firmware-backup manifest preserved Crow data but omitted both supported
Crow base/override configuration locations. An AREDN nightly upgrade could
therefore restore message data without the settings containing custom channels.
The manifest now includes:

- `/etc/crow.conf`
- `/etc/crow.conf.override`
- `/usr/local/crow/crow.conf`
- `/usr/local/crow/crow.conf.override`

Install/upgrade hooks also merge these paths into the active manifest. This
handles APK retaining a pre-existing or locally edited manifest and writing the
packaged replacement as `.apk-new`, without removing custom preservation paths.

The native serial helper is architecture-specific. Builds now produce matching
MIPS and ARMv7 binaries and accurate OpenWrt package architecture metadata.
They are not architecture-independent packages.

## Packages and installation

| Device/package architecture | APK asset | IPK asset |
| --- | --- | --- |
| `mips_24kc` (tested on BB5) | `crow-0.0.3-r3-mips_24kc.apk` | `crow_0.0.3-r3_mips_24kc.ipk` |
| `arm_cortex-a7_neon-vfpv4` (hAP ac2/ac3) | `crow-0.0.3-r3-arm_cortex-a7_neon-vfpv4.apk` | `crow_0.0.3-r3_arm_cortex-a7_neon-vfpv4.ipk` |

On current AREDN, use `cat /etc/apk/arch` to select the package. Generic output
from `apk --print-arch` is not the OpenWrt package architecture. Packages with
incompatible architecture are correctly rejected; do not override that check.

Back up settings/data first, verify `release-sha256.txt`, then install the
matching APK using `apk add --allow-untrusted /tmp/<matching-package>.apk`.
These APKs are unsigned. Install **one** matching package: APK for current AREDN,
or IPK instead for older opkg firmware. The three duplicate generic/alpha assets
were removed after publication; the four architecture-specific packages are
unchanged. Checksums and this validation document are not installers. GitHub
automatically provides source-code archives for developers; those are not node
installation packages.
Older opkg firmware uses the matching IPK; IPK installation was not hardware-tested.

## Live qualification before publication

| Target | Firmware | Work and result |
| --- | --- | --- |
| Granary hAP ac2 | AREDN nightly | Existing r0 received the manifest-only fix. Native AREDN backup omitted a browser-saved override before the fix and included identical bytes afterward. Current base config remained unchanged. |
| Home hAP ac3 | AREDN 20261209-bd7305a8 | Existing r2 received the manifest-only fix. Native AREDN backup includes the unchanged base config. No service or node reboot required. |
| BB5 (MIPS) | AREDN 4.26.10.0 | r2 upgraded to r3, then final r3 candidate installed. Base/override SHA256 unchanged; all six channels and their preferences retained after Crow restart. Existing stored identity/key fields retained. |
| Hub5 (ARMv7 hAP ac3) | AREDN 4.26.10.0 | App was absent but data/old manifest remained. Initial candidate installed, then final candidate installed and repaired retained manifest. Stored identity/key fields retained. Browser-created temporary channel survived Crow restart and was included byte-for-byte in native backup. Test channel removed and original absent override restored. |

Both final deployed APKs were verified against their local hashes, and 86
installed payload files on each target matched the final package. Both native
serial helpers executed their no-argument usage path (exit 2), without opening a
radio. Both live browser UIs returned HTTP 200, connected to the backend,
showed the expected channels/settings, and produced no JavaScript exceptions.
Final WebSocket checks also passed on both KP4DJT nodes.

Native firmware-backup testing invoked `aredn.configuration.backup()`, the
routine used by AREDN's updater. Archives were inspected privately; every
applicable config member matched the saved bytes. Where `.apk-new` caused
duplicate archive members, each member was checked separately and matched.
No firmware was flashed to perform this verification.

## Automated coverage

- All 25 JavaScript test runners completed successfully, including browser
  coverage, isolated setup-script execution, manifest archive/restore, and
  install/upgrade tests for fresh, retained, custom, missing-newline, and
  repeated-install preservation manifests.
- Actual APK/IPK checks passed for both architectures: package metadata, ELF
  architecture, required manifest entries, release-hook stripping, configuration
  preservation hooks, and identical common payloads.
- On **each** of BB5 and Hub5, 36 isolated native ucode checks passed: 26 storage
  persistence, five storage-root switching, five storage-accounting checks.
  Hardware/filesystem adapters in these fixtures were inert.
- Local ucode-dependent checks were skipped because the build host lacks ucode;
  the 36 targeted native checks above do not replace every skipped native suite.

## Limits

A normal full reboot on the granary test node retained a browser-saved channel
before this fix. The separate reboot-only loss report was not reproduced and
is not claimed fixed. This release fixes the confirmed firmware-preservation
failure; it cannot recover settings already lost in an earlier upgrade.

No final-candidate node reboot, firmware flash/restore, RF delivery, physical
serial-port operation, or IPK hardware install was performed. Crow service
restarts were tested; network services were not restarted. No test chat/RF
messages were sent. Private backups and configuration files are not release assets.

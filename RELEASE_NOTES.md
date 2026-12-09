# Crow v0.0.3-r3 — preserve settings across AREDN firmware upgrades

- Include both supported Crow base/override configuration locations in the
  AREDN firmware-backup manifest. The previous manifest retained message data
  but omitted files containing saved channels and other custom settings.
- Confirmed on a hAP ac2 running 0.0.3-r0: AREDN's native backup omitted the
  saved channel override before the manifest fix, and included it with an
  identical SHA256 afterward. No firmware was flashed during verification.
- Browser channel creation followed by a normal full reboot succeeded on that
  node before this fix. This change addresses firmware-upgrade preservation;
  it does not claim to resolve the separate, unreplicated reboot-loss report.

- Install/upgrade hooks also merge required paths into a retained or locally
  modified manifest, including when APK writes the packaged file as `.apk-new`.
- Ship architecture-matched serial helpers and package metadata: MIPS for
  ath79 devices and ARMv7 for hAP ac2/ac3. Packages are no longer mislabeled
  architecture-independent.

---

# Crow v0.0.3-r2 — automatic storage persistence

- Successful `/storage assimilate` and `/storage usb enable` now save Crow's
  USB mode, actual mounted device, mountpoint, and label to its persistent
  override, including when the drive was already mounted.
- `/storage usb disable` and `/storage quota images <mb>` also persist their
  changes. Disable/quota write failures leave their previous runtime settings
  intact; activation with an unsuccessful save explicitly reports that it is
  active but not persistent.
- Configuration updates patch only the requested storage fields and preserve
  unrelated settings and deletion overrides. Override files are replaced
  atomically with private permissions; failed writes retain the last good file.
- Regression coverage executes the actual storage/configuration functions and
  startup merge in portable and native ucode fixtures, including restart reloads,
  already-mounted/new mounts, disable, quotas, and injected write failures.
- Runtime storage-root changes checkpoint active message history/preferences,
  text stores, and node identity, including clean caches. This prevents a
  disable/restart/enable cycle from reviving older internal state.

This fix is **not included in 0.0.3-r0 or 0.0.3-r1 packages**. Those versions
still require the manual storage-mode workaround.

Download `crow-0.0.3-r2.apk` for APK firmware or `crow_0.0.3-r2_all.ipk` for
older opkg firmware from [the release](https://github.com/mathisono/Crow/releases/tag/v0.0.3-r2).
The rolling aliases contain identical bytes. Verify `release-sha256.txt` and
read the attached `VALIDATION.md` for the exact live and isolated test scope.
The APK candidate was upgraded and tested on BB5: disable, assimilation, USB
enable, and quota settings persisted across Crow restarts without manual repair.
Existing configuration, channel preferences, message history, and node keys
were preserved. This was not a fresh install, node reboot, physical USB reconnect,
or RF-delivery test; IPK installation was not tested on hardware.
The APK is unsigned; the bundled serial helper still targets MIPS big-endian
soft-float rather than every architecture implied by `all`/`noarch` metadata.

---

# Crow v0.0.3-r1

Patch release for the fresh-install defects identified after 0.0.3-r0,
including the fixes and setup documentation merged in
[PR #5](https://github.com/mathisono/Crow/pull/5).

## Fixes and documentation

- Allow channel names up to 32 characters in the editor instead of truncating
  typed names at 11 characters.
- Convert storage size, free-space, and quota strings explicitly to numbers;
  fix the 10× size inflation and its effect on the low-space guard.
- Point the optional foreground runner at the Crow application entry point,
  `crow.uc`, instead of the `router.uc` library. Normal init startup already
  used the correct entry point.
- Add the [USB MeshCore setup guide](docs/USB_MESHCORE_SETUP.md), with driver,
  direct-USB/local-TCP bridge, exclusive serial ownership, and slot-mapping
  instructions. Update getting-started and configuration documentation.
- Include browser, native storage-accounting, and isolated setup-script
  regression coverage, plus the documented fresh-install test procedure.
- Build the bundled serial helper without embedding the checkout path in its
  Go package metadata, making fixed-epoch artifacts independent of that path.

## Packages and scope

Download `crow-0.0.3-r1.apk` for APK firmware or `crow_0.0.3-r1_all.ipk` for
older opkg firmware from [the release](https://github.com/mathisono/Crow/releases/tag/v0.0.3-r1).
The rolling `crow-alpha.apk` and `crow_alpha.ipk` aliases contain identical
bytes. Verify downloads against the attached `release-sha256.txt` and see
`VALIDATION.md` for release-specific checks and limitations.

**Automatic USB storage-mode persistence remains unresolved.** Explicitly
save `storage.mode`, device identity, and intended settings, then restart
and verify as described in [Getting Started](docs/SETUP_GETTING_STARTED.md#6-optional-usb-message-storage).

The APK remains unsigned and requires `--allow-untrusted` for manual install.
The bundled USB serial helper targets Linux MIPS big-endian soft-float; the
`all`/`noarch` package metadata does not make that helper universal.
No live installation, reboot, or RF test is part of this release run;
**hardware validation pending** for this exact package. Historical BB5
fresh-install results apply to 0.0.3-r0, not to an installed 0.0.3-r1 package.

---

# Crow r30 (historical development notes)

## APRS reliability and group repeat

- Configure Channels now offers the selected MeshCore backend alongside APRS,
  using the node name learned from the Companion self-info handshake in labels
  such as `meshcore-tcp[tcp] KJ6DZB-MLK`; resolved MeshCore channel bindings are
  selected automatically in the editor.
- Implicit APRS channels now describe their transport: APRS-IS uses
  `APRS-IS`, KISS TCP uses `APRS-tcpKiss`, and TNC2-style backends use
  `APRS-TNC-Feed`. The generated channel is bound to the selected default
  backend without requiring a duplicate `channels` entry.
- APRS group channels keep their `%`-prefixed internal routing namekeys while
  the Web UI presents clean names such as `APRSTest` instead of `%APRSTest`.
- The explicit Xastir backend authenticates to Xastir's server port before
  transmitting; generic TNC2 and YAAC connections remain raw and receive no
  APRS-IS login line.
- Raw TNC2 packets no longer carry the APRS-IS-only `TCPIP*` path marker, which
  allows Xastir/YAAC IGates to forward locally injected Crow packets upstream.
- Every APRS disconnect path now uses the same exponential retry schedule:
  5 seconds initially, doubling to a maximum of 5 minutes.
- Configured APRS groups restore and bind a missing AREDN-only group channel at
  startup. This prevents stale channel override arrays from silently disabling
  group posting after a base configuration or package update.
- APRS backend status now reports transmit attempts and dropped sends, and the
  runtime log records each packet handed to a backend.
- Xastir TCP acceptance and APRS-IS delivery are explicitly separated: Xastir
  must be configured to IGate client-originated packets, or Crow must use a
  separate APRS-IS backend for traffic that must reach APRS-IS directly.

## Validation

- Complete Crow development suite passed.
- The updated APRS module loaded successfully on BB5MC and Hub5 target ucode.
- BB5MC restored `%APRSTest` despite a stale channel override and transmitted
  one APRS packet to each of its three configured group members.
- Hub5 maintained its Xastir connection after the raw-TNC login correction.

---

# Crow v0.0.2-r21140793

This release hardens Crow for constrained AREDN nodes and rolls the completed
MeshCore Companion, APRS, watchdog, and USB-storage work into one tested build.

## Highlights

- Lazy-loads only the configured MeshCore and Meshtastic transports, including
  explicit Meshtastic protobuf registration and optional TCP discovery.
- Adds Crow heartbeat monitoring and a procd watchdog for automatic recovery.
- Suppresses APRS retries with bounded de-duplication, deterministic cross-node
  message IDs, and clearer backend/callsign labels.
- Adds non-destructive `/storage assimilate`, UUID/label persistence, hotplug
  remount recovery, and bounded degraded-mode image storage.
- Hardens MeshCore TCP and USB Companion framing, queue drain, direct identity,
  channel-data bounds, private-channel provisioning, and room-server login.
- Requires an exact configured channel name/key/slot tuple before MeshCore group
  receive or transmit is authorized.
- Preserves live Crow configuration across APK upgrades and marks it as an IPK
  conffile for opkg-based systems.
- Retains the historical package builds and MeshCore soak output used during
  development in the Git repository for audit history.

## Validation

- 268 Node regression checks passed across ten suites.
- 240 canonical `.uc` checks passed on BB5MC's AREDN ucode runtime.
- Python compilation, shell syntax, and both Go helper builds passed.
- Fixed-epoch rebuilds produced byte-identical IPK and APK artifacts.
- Package inspection confirmed test hooks are stripped, the MIPS raw-TTY helper
  is static, all seven lazy-loader modules compile, and IPK conffile metadata is
  present.
- Live APK upgrades passed on Hub5 and BB5MC with configuration checksums
  unchanged. Crow, the watchdog, HTTP UI, and APRS/Xastir connections recovered
  on both nodes.

The previously documented limits still apply: a connected Companion endpoint
that closes without returning frames is not RF proof, and the retained soak
files include historical failure evidence as well as successful short runs.
See [DEVELOPMENT_PLAN.md](docs/DEVELOPMENT_PLAN.md) for the hardware gate record.

## Credits

Crow continues the
[Raven Mesh Messaging Platform](https://github.com/kn6plv/Raven), originally
developed by Tim Wilkinson and the Raven contributors. Crow was conceived,
invented, and directed by Mathison, with human-directed AI engineering support
from Bob/OpenAI Codex using GPT-5.5 and GPT-5.6, Google Gemini, and Anthropic
Claude 4.6. See
[CREDITS.md](https://github.com/mathisono/Crow/blob/main/CREDITS.md) for the
complete development provenance.

## Artifacts

- `crow_alpha.ipk` for opkg-based AREDN/OpenWrt nodes.
- `crow-alpha.apk` for apk-based AREDN/OpenWrt nodes.

The bundled `crow-rawtty` fallback is built for MIPS32, matching the tested
BB5MC USB/serial target. Other architectures can use `stty` when available or
rebuild with the matching `CROW_GOARCH` settings documented in the repository.

## Install

For apk-based nodes:

```sh
apk add --allow-untrusted /tmp/crow-alpha.apk
```

For opkg-based nodes:

```sh
opkg install /tmp/crow_alpha.ipk || opkg install --force-reinstall /tmp/crow_alpha.ipk
```

## SHA256

```text
1e7869edf9e39f4a9a33749bd4e3d84b00cb83c7f6759b45a3e251ec5911ada2  crow_alpha.ipk
892a560b25d023344ab7c0327dd5a53da6fa470db255a64b252446bc5e3fb2e4  crow-alpha.apk
```

---

# Crow v0.0.2-r20118884

## Highlights

- MeshCore TCP Companion backend improvements.
- Direct message receive creates `DirectMessages <sender-id>` threads.
- Direct message send uses a learned MeshCore public-key prefix.
- MeshCore channel send supports public and mapped channels.
- v1/v3 MeshCore direct/channel parser improvements.
- `0x88` MeshCore logData frames are counted and rate-limited.
- Strict Gatekeeper requires the sender callsign in the message text body.
- Backend telemetry includes direct sends, channel sends, parser counters, discovery, and backpressure.
- APK build support is included for newer AREDN stable releases.

## Artifacts

- `crow_alpha.ipk` for older opkg-based AREDN/OpenWrt nodes.
- `crow-alpha.apk` for newer apk-based AREDN/OpenWrt nodes.

## Install

For apk-based nodes:

```sh
apk add --allow-untrusted /tmp/crow-alpha.apk
/etc/init.d/crow restart
```

For opkg-based nodes:

```sh
opkg install /tmp/crow_alpha.ipk || opkg install --force-reinstall /tmp/crow_alpha.ipk
/etc/init.d/crow restart
```

## SHA256

```text
93c72d7b45a674fba8e509ca4ad87572eefb93f5147862704921842e869fd218  crow_alpha.ipk
5cc3f5fc6c184c577e6bb8ba4463606ebc6d6a0f76f2e8239fc94df4fb07e5c3  crow-alpha.apk
```

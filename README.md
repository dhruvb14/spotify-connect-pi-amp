# Garage Pi amp

A small networked amp for the garage: Spotify Connect through a Raspberry Pi DigiAMP+, with a physical volume knob, in a 3D-printed case. Wired Ethernet, no Wi-Fi.

*As of 2026-12-20.*

## Status at a glance

Spotify Connect plays through the DigiAMP+ on a Raspberry Pi 1 B+. The knob is wired and controls the Spotify volume, in sync with the app. The case base is still printing.

| Part | State |
| --- | --- |
| Spotify Connect ("Pi Amp") | Working on the hardware, about 15% CPU at 160 kbps with 32-bit output |
| Amp output and auto-unmute | Working |
| Volume knob | Wired and working: turns the Spotify volume (the app's slider follows), 0% CPU idle |
| Front panel (encoder mount) | Printed, encoder fits |
| Case base, lid, small parts | Printing |
| Final power supply | Still on the 12 V 1.5 A test adapter |

## Repository layout

| Path | Contents |
| --- | --- |
| `README.md` | This overview |
| `CHANGELOG.md` | Dated list of changes |
| `pi-amp-spotify/` | What gets installed on the Pi: install/uninstall scripts, services, launcher, knob daemon, power logger, and the source of a fallback ALSA shim. Its [README](pi-amp-spotify/README.md) is the detailed technical record |
| `build/` | Builds librespot for ARMv6 from source, with our small patch in `build/patches/`: `build-in-docker.sh` (any OS with Docker), `build-librespot-armv6.sh` (Linux), and the ALSA symbol-version map |
| `package.sh` | Bundles `pi-amp-spotify/` plus your built binary into `dist/pi-amp-spotify.tar.gz` |
| `case/` | Printable STL files, plus the CadQuery source that generates them and the render script |
| `docs/images/` | Wiring diagram and case renders used below |

## Hardware

The Pi is an original **Raspberry Pi 1 Model B+ V1.2** (2014), not a Pi 2 or 3: the board is silkscreened "Model B+ V1.2", has no RAM chip on the underside, and carries 2014 date codes.

| Part | Detail |
| --- | --- |
| Pi | Raspberry Pi 1 Model B+ Rev 1.2. ARMv6, single core 700 MHz, 512 MB RAM, Ethernet only, no Wi-Fi |
| Amp HAT | [Raspberry Pi DigiAMP+](https://www.raspberrypi.com/products/digiamp-plus/) (TAS5756M), current green-PCB SC2076. 58 × 65 mm, 2 × 35 W, 12–24 V DC via 5.5 × 2.5 mm barrel jack. Powers the Pi through the header |
| Amp's GPIO use | 2/3 (I2C), 18–21 (I2S), **22 (amp mute, never use)** |
| Knob | Inland KS0013 rotary encoder module (KY-040 style), 30 × 20 mm, pins CLK / DT / SW / VCC / GND, 10k pull-ups on board |
| Test supply | I-O DATA / APD WB-18L12FU, 12 V 1.5 A (18 W), center-positive |
| Planned supply | Anytiti 24 V 2.5 A LED supply (label 24 V ±0.5 V; use only if it measures ≤ 24.5 V unloaded), or a 19 V 3 A+ brick |
| Printer | Flashforge Guider 2S, FlashPrint 5, PETG |

> **Never** power the Pi's micro-USB while the amp is powered. The amp is rated for 0–50 °C, so keep the case vents clear in garage summers.

A Pi 3 Model B+ (about $40) would run current moOde and fits the same case. A Pi 4 doesn't fit (its ports are swapped) and a 3A+ has no Ethernet.

## Wiring

The encoder takes five female-to-female jumpers to the DigiAMP+'s pass-through header. **VCC goes to 3.3 V (pin 17), never 5 V**, because the module's pull-ups feed VCC straight into the Pi's GPIOs.

| Encoder | Header pin | Signal |
| --- | --- | --- |
| GND | 14 | Ground |
| VCC | 17 | 3.3 V |
| CLK | 16 | GPIO23 |
| DT | 18 | GPIO24 |
| SW | 22 | GPIO25 |

![Full 40-pin header on the DigiAMP+, speaker terminals on the right: pin 1 at the bottom of the inner row](docs/images/wiring_encoder.png)

**Finding the pins:** the header has 40 pins, 20 per row. Turn the amp so the speaker terminals face right and the header runs down the left edge. Pin 1 is then at the **bottom of the inner row** (the row nearer the middle of the board), beside a small "1" printed on the board near the green PWR LED. Odd pins run up the inner row (1, 3, 5… 39) and even pins up the outer row (2, 4, 6… 40), so pin 14 is the 7th pin up the outer row, 16 the 8th, 18 the 9th, 22 the 11th, and 17 is the 9th up the inner row. Pins 2 and 4, at the bottom of the outer row, are 5 V. If the knob turns the wrong way, swap CLK and DT.

| Connection | Where |
| --- | --- |
| Amp HAT | Seated on all 40 Pi pins, none offset |
| Left speaker | Green terminal nearer the barrel jack |
| Right speaker | The other green terminal |
| Speaker polarity | Each terminal: − left, + right, viewed from the board edge with the jack on the left |
| Network | Pi Ethernet port |
| Power | 12–24 V into the amp's barrel jack; Pi micro-USB stays empty |

Wire everything with power off, check VCC is on pin 17, then plug in power last with the volume low. Don't let stray speaker strands touch the other terminal.

## Software

The Pi runs the official **Raspberry Pi OS Lite (32-bit, Debian 13 "Trixie"; formerly called Raspbian)**, flashed with the official [Raspberry Pi Imager](https://www.raspberrypi.com/software/). On top of that it runs a custom ARMv6 build of librespot 0.8.0 for Spotify Connect and a small libgpiod knob daemon. Spotify Premium is required.

Why not moOde: current moOde is 64-bit only. The last 32-bit release, 8.3.9, has had its official images archived on GitHub ([release `r839prod`](https://github.com/moode-player/moode/releases/tag/r839prod)). If a copy ever turns up, its SHA-256 must match `e0c976043ce2a680d954b5386470c48b2bc48cb5a2f380793ba30f48c658f1ac` or `64d7e3196962ab35e5904cd6813e0259834e4accab3cd3c7dd103a2cefe7d57e`. No prebuilt Spotify client exists for ARMv6 any more.

### Install

1. Flash the SD card with the official [Raspberry Pi Imager](https://www.raspberrypi.com/software/): Device **Raspberry Pi 1**, OS **Raspberry Pi OS (other) → Raspberry Pi OS Lite (32-bit)**. In the OS customisation settings, set hostname, user and password, and enable SSH (adding your public key is easiest). Skip Wi-Fi: the Pi 1 B+ has none, use Ethernet. First boot takes several minutes on a Pi 1.
2. On your computer, build librespot and the package (see [Build](#build) below): `./build/build-in-docker.sh && ./package.sh`
3. Copy it over: `scp dist/pi-amp-spotify.tar.gz pi@<pi-ip>:~`
4. On the Pi: `tar xzf pi-amp-spotify.tar.gz && cd pi-amp-spotify && ./install.sh && sudo reboot`
5. Pick **Pi Amp** in the Spotify app.

`install.sh` installs `alsa-utils` and `python3-libgpiod`, sets `dtparam=audio=off`, adds `dtoverlay=rpi-digiampplus,auto_mute_amp` (backup at `config.txt.pi-amp.bak`), creates the `librespot` user and enables both services. It asks two questions (answer ahead of time with `MAX_DB=-4 LOG_MODE=live ./install.sh`):

- **Volume cap in dB** (default −4, saved in `/etc/default/pi-amp`). Your supply and speakers decide what's safe; with a weak or unknown supply start low (−10) and raise it later with `pi-amp-volume` (see [Finding your volume cap](#finding-your-volume-cap)).
- **Logger write mode**: `live` or `buffered` (see the logger section).

It also turns on **automatic updates** (`unattended-upgrades`; skip with `AUTO_UPDATE=0`). Raspberry Pi OS 32-bit for the Pi 1 is "Raspbian", a rebuild of Debian for ARMv6. Its updates come from `raspbian.raspberrypi.com` and `archive.raspberrypi.com` and are actively published (both had updates within the last two days on 2026-12-21). Raspbian has no separate security suite: Debian's security fixes are rebuilt into the normal `trixie` suite. The stock unattended-upgrades setup only matches Debian's own security origin, which never matches here, so `52pi-amp-auto-upgrades` names the two Raspbian origins. Updates install daily at 03:00–03:30 local time (`apt-daily-upgrade-pi-amp.conf` moves Debian's 06:00 default). If one needs a reboot, such as a new kernel, the Pi reboots at 04:00 the same night; otherwise it doesn't. A reboot stops any music playing at 04:00, and both services start again on boot. Times follow the Pi's time zone: check it with `timedatectl` (this one is `America/New_York`, synced over NTP to `debian.pool.ntp.org`), and set it with `sudo timedatectl set-timezone Area/City` or in the Imager's settings when you flash the card. The Pi 1 has no clock battery, so it needs network time after every boot.

`./uninstall.sh` reverses it.

### What runs

| Piece | Role |
| --- | --- |
| `librespot.service` → `pi-amp-spotify` | Finds the amp card, pins the hardware volume cap, starts librespot (160 kbps, 32-bit output, softvol) |
| `pi-amp-onevent` | Called by librespot on player events; records the Spotify volume in RAM for the logger |
| `pi-amp-volume` | Shows and sets the volume cap, and tests louder levels against the power detectors (made to be driven by a person or an AI) |
| `pi-amp-knob.service` → `pi-amp-knob.py` | Turns the **Spotify Connect volume** (in sync with the app's slider): 1/32 of the range per detent, short press = mute/unmute, long press = play/pause |
| `pi-amp-powerlog.service` → `pi-amp-powerlog.sh` (installed, off) | SD-friendly power and underrun logger for debugging; see below |
| `status.sh` | One-shot health check |

### Debug power logger (`pi-amp-powerlog`)

A logger for power and playback problems that is gentle on the SD card. `install.sh` installs it but leaves it off.

```bash
sudo systemctl enable --now pi-amp-powerlog    # start now and on every boot
sudo cat /var/log/pi-amp-power.log             # read the log
sudo systemctl disable --now pi-amp-powerlog   # turn it off (flushes its buffer first)
```

- **It only monitors while music plays.** While idle it checks every 2 s whether the sound card is open (one file read, no disk writes, about 0.2% CPU). When playback starts it logs `PLAYBACK START`; 30 s after the card closes (librespot closes it on pause or stop) it logs a `PLAYBACK END` summary with duration, peak CPU (system and librespot), peak Spotify volume, the hardware volume, underruns and the power flag, then goes back to sleep.
- **During playback it samples every second:** the kernel's under-voltage alarm (`rpi_volt` hwmon), the sound card state, CPU use (whole system and librespot), temperature, load and the Spotify volume, all with shell built-ins (no extra processes), about 1–2% CPU on a Pi 1. Every 5 s it also reads the firmware flag (`vcgencmd get_throttled`, whose "has occurred" bits latch, so a dip between reads is still caught) and the amp's hardware `Digital` volume.
- **Two write modes, chosen when you run `install.sh`** (it asks; set `LOG_MODE=live` or `LOG_MODE=buffered` beforehand to skip the question). The choice is saved in `/etc/systemd/system/pi-amp-powerlog.service.d/mode.conf`; edit it and `sudo systemctl restart pi-amp-powerlog` to switch.
  - `live` (default): one line per second, appended every second. About 0.3 MB per hour of playback, which is nothing for a box that plays a few hours a month.
  - `buffered`: one line every 30 s, kept in RAM and appended every 5 minutes. A hard brownout can lose up to 5 minutes of routine lines.
- **Every event carries its context.** A power dip, an audio underrun (XRUN), an alarm clearing, and session start and end are written and fsynced at once in both modes, each with system and librespot CPU, Spotify volume, hardware volume, temperature, load and sound card state, so you can tell whether volume or CPU load caused it. After a brownout reboot the service starts again and logs a new `START` line with the boot time.
- **Where the Spotify volume comes from:** librespot runs `pi-amp-onevent` on player events, which writes the slider value to `/run/librespot/volume` (RAM). Spotify volume is what sets loudness, because the hardware `Digital` control stays pinned at the cap.
- Example lines:
  ```
  PLAYBACK START cpu=0% librespot=0% spotify_volume=30% digital=199(-4.0dB) temp=35C load=0.83 pcm=RUNNING throttled=0x0 alarm=0
  ok cpu=24% librespot=17% spotify_volume=68% digital=199(-4.0dB) temp=35C load=0.85 pcm=RUNNING throttled=0x0 alarm=0
  PLAYBACK END after 9s: peak cpu 83%, peak librespot 3%, peak spotify_volume 68%, digital=199(-4.0dB), xruns 0, throttled=0x0
  ```
- Other settings (environment variables in the service): `IDLE_POLL` (default 2 s), `IDLE_GRACE` (default 30 s), `LOG`; in buffered mode also `SAMPLE_EVERY` (default 30 s) and `FLUSH_SECS` (default 300 s).
- **Size cap:** `/etc/logrotate.d/pi-amp-powerlog` rotates the log at 10 MB and keeps 9 compressed old files (`pi-amp-power.log.1.gz` …), so it can never fill the card: well under 100 MB in the worst case. Read old files with `zcat`.
- Limits: nothing is monitored while idle (power problems need load, so that's when they happen). Both detectors watch the Pi's 5 V rail behind the DigiAMP+'s regulator, not the 12–24 V input.

### Troubleshooting

| Symptom | Fix |
| --- | --- |
| Connects but silent, librespot near 80% CPU | The binary lacks ALSA symbol versions (period size reads as 0). Rebuild with `build/`, or use the fallback shim (see below) |
| Pi reboots at high volume | Supply sagging: check `vcgencmd get_throttled`, lower the cap (`sudo pi-amp-volume set-cap -8`), or use the bigger supply |
| Vanishes from Spotify | `sudo systemctl restart librespot` |
| Too loud, emergency | `amixer -c 0 sset Digital 137` (−35 dB) |

Logs: `journalctl -u librespot -f` and `journalctl -u pi-amp-knob -f`. Shut down with `sudo poweroff` before pulling power to protect the SD card.

## Build

This repository contains **source only**. No librespot binary (or any other compiled file) is committed or distributed; you build your own from the upstream [librespot](https://github.com/librespot-org/librespot) source.

```bash
git clone <this repo> && cd garage-pi-amp
./build/build-in-docker.sh   # macOS or Linux with Docker; or ./build/build-librespot-armv6.sh on Linux
./package.sh                 # -> dist/pi-amp-spotify.tar.gz
```

The build cross-compiles librespot v0.8.0 for the Pi 1's ARM1176 CPU using zig as the C compiler and linker, verifies the result (ARMv6, glibc version, ALSA symbol versions), and writes `pi-amp-spotify/librespot`, which git ignores. The first Docker build downloads the Rust toolchain and takes a while; later builds reuse the cache in Docker volumes.

| | |
| --- | --- |
| Source | librespot v0.8.0, commit `d36f9f1907e8cc9d68a93f8ebc6b627b1bf7267d` |
| Toolchain | rustc 1.100.1, target `arm-unknown-linux-gnueabihf`, zig 0.17.1 via cargo-zigbuild 0.25.1 |
| Target CPU | `arm1176jzf-s` (Pi 1), glibc ≥ 2.31 |
| Features | `rustls-tls-webpki-roots,alsa-backend,with-libmdns` (no OpenSSL) |

1. **Why zig:** a normal armhf cross-gcc links ARMv7 C-runtime objects, which crash a Pi 1 with "Illegal instruction". zig builds the runtime for the exact CPU.
2. **ALSA stub:** the build links against a generated empty `libasound.so` (one stub function per `snd_*` call in alsa-sys 0.3.1). At runtime the Pi's real `libasound.so.2` loads instead. The stub is given the real library's symbol versions from [`build/alsa-symbol-versions.txt`](build/alsa-symbol-versions.txt), and the build fails if the binary doesn't record `ALSA_0.9.0rc4`.
3. **Checks:** `readelf -A` shows ARMv6, Thumb-1, VFPv2. A full disassembly (about 2.5 million instructions) found no ARMv7-only instructions. Newest glibc symbol needed: 2.30.

### The ALSA symbol-version bug and the fallback shim

The first binary was built with a stub that had no symbol versions, so 8 buffer and period-size calls bound to a 2003-era `ALSA_0.9` variant that returns values instead of writing them. Symptom: Spotify shows "playing", no sound, and librespot spins at about 80% CPU with a period size of 0.

The first workaround was `libalsa-versionfix.so` ([source](pi-amp-spotify/alsa-versionfix.c)), preloaded through `LD_PRELOAD`, which forwards those 8 calls to their `ALSA_0.9.0rc4` versions. The build script now fixes this at the source, and a binary from it was verified on the Pi on 2026-12-20: its ALSA calls bind to `ALSA_0.9.0rc4` and it plays with correct buffer sizes and no shim. The shim is no longer installed; it stays in the repo as a fallback for older binaries (instructions at the top of the source file, and a commented `LD_PRELOAD` line in `librespot.service`).

## Volume and power limits

The cap is set per install (`/etc/default/pi-amp`). On this build it is **−4 dB** (hardware `Digital` raw 199) on the 12 V 1.5 A supply. That was the loudest level in ramp tests with no under-voltage and no reboots; heavy bass distorts slightly there.

- **Two volume stages:** the amp's hardware `Digital` control sits at the cap, and the Spotify slider is software volume below it (`--volume-ctrl log --volume-range 60`). The knob moves the Spotify volume, not the hardware control, through a small control socket we patch into librespot (`build/patches/0001-control-socket.patch`), so the knob and the app's slider are the same volume and stay in sync. 100% on either is the cap.
- **Why 32-bit output:** librespot's software volume scales the samples itself. At 16-bit, turning it down loses about 1 bit of resolution per 6 dB. At 32-bit (`AUDIO_FORMAT=S32` in `pi-amp-spotify`, the default) it keeps the same precision as the amp chip's own volume. Measured on the Pi 1 B+, 2 minutes of music on 2026-12-21: librespot averaged 17% CPU, steady around 15% with brief spikes at track changes (61% for under 5 s while the next track loaded). No underruns, no under-voltage. That's the same as 16-bit.
- **Why not let the amp do the volume (`--mixer alsa`):** librespot would then map 100% on the slider to the top of the chip's range (+24 dB), 28 dB above the cap, and it has no option to limit that. The amp's `Digital` control is digital too, so with 32-bit output there is little quality to gain.
- **Raw scale:** 207 = 0 dB, 0.5 dB per step. `amixer` percentages are raw steps, not loudness: 69% is about −32 dB, so use raw numbers.
- **Changing the cap:** `sudo pi-amp-volume set-cap -6` writes `/etc/default/pi-amp` (read by both services), applies it right away; no Spotify restart needed. Here −6 dB gives clean bass. Raise it only with a 19–24 V supply, which adds roughly 4–6 dB of clean headroom.
- **What the detectors see:** `vcgencmd get_throttled` and the kernel `rpi_volt` alarm watch the Pi's 5 V rail behind the amp's regulator, not the 12 V input. An inline DC meter on the 12 V lead shows the real draw.

### Finding your volume cap

Every supply and speaker set is different, so test yours with `pi-amp-volume`. Music must be playing on **Pi Amp**, ideally bass-heavy with the Spotify slider at 100% (the worst case), and someone must be listening.

```bash
pi-amp-volume status                          # cap, current level, power flags, recent log events
sudo pi-amp-volume test -3 --hold 20          # hold -3 dB for 20 s, then back to the cap
sudo pi-amp-volume ramp --from -6 --to -1     # 1 dB steps, 10 s each; asks every 5 steps
sudo pi-amp-volume set-cap -3                 # keep a level
pi-amp-volume guide                           # the step-by-step procedure
```

- A test raises the hardware volume to the test level and watches the same detectors as the logger: the kernel under-voltage alarm, the firmware throttled flag, and audio underruns. If any trips, it drops straight back to the cap. It always returns to the cap when finished or interrupted (Ctrl-C).
- It refuses to go above 0 dB. It cannot hear distortion: a pass means the power held, and the listener decides whether it sounded clean.
- Each test writes `VOLTEST` start and result lines to `/var/log/pi-amp-power.log`. With the logger on, the per-second CPU and volume lines around them show what the Pi was doing.
- **With an AI assistant:** give it SSH access to the Pi and ask it to find your cap. Every command takes `--json` and uses exit codes 0 (power held), 1 (failed and already back at the cap) and 2 (couldn't run, for example nothing playing). `pi-amp-volume guide` is written for the assistant. It steps up 1 dB at a time, asks you after each level whether it sounded clean, checks in every 5 steps, stops when you say so, then runs `set-cap`.
- Not yet observed on real hardware: a test failing on a real power dip. The drop-back code ran in an interrupted test, but no brownout has been triggered on purpose.

## 3D-printed case

The case is about 96 × 84 × 48 mm: knob on the front, power and speakers on the back, Ethernet and USB on one side, SD access on the other, with a lid on top. It fits the Pi 1 B+, 2 and 3 B/B+, which share the same holes and port layout.

![Case preview: knob on the front (top), power and speaker openings on the back (bottom)](docs/images/case_preview.png)

| File | What it is |
| --- | --- |
| [`case/pi_amp_v2_1_front_panel.stl`](case/pi_amp_v2_1_front_panel.stl) | Slide-in panel the encoder screws to. Printed; fit confirmed |
| [`case/pi_amp_v2_2_base.stl`](case/pi_amp_v2_2_base.stl) | Main box with standoff posts, port cutouts, vents and panel grooves |
| [`case/pi_amp_v2_3_lid.stl`](case/pi_amp_v2_3_lid.stl) | Vented lid; hooks in at the back, 2 optional screws at the front |
| [`case/pi_amp_v2_4_small_parts.stl`](case/pi_amp_v2_4_small_parts.stl) | 2 washers, 4 round 11 mm standoffs, 4 hex 12 mm spares, 4 feet |

The STLs come from [`case/case_model.py`](case/case_model.py) (CadQuery; `pip install cadquery trimesh`, then `python3 case_model.py` in `case/`). It also runs fit checks against a mock-up of the boards and encoder.

### Print settings (FlashPrint 5, Guider II S, 0.4 mm nozzle, PETG)

| Setting | Value |
| --- | --- |
| Extruder / platform | 240 °C / 80 °C |
| Layer height | 0.2 mm, or 0.25 mm for the base and lid to save about a third of the time |
| First layer | 0.25 mm at 10 mm/s |
| Base speed / exterior | 45–60 mm/s / 50–60% |
| Shells | 3 (walls are 2.4 mm) |
| Top / bottom solid layers | 5 / 5, or 4 / 4 at 0.25 mm layers |
| Infill | 20–30%, triangle |
| Fan | Off for the first 3 layers, then about 30% |
| Retraction | 1.5 mm at 30 mm/s |
| Supports / raft | Off |
| Brim | 4 mm, needed for the small parts |

PETG softens around 80 °C (175 °F), so 100 °F+ garage summers are fine; dry the spool if it's stored in the garage.

### Assembly and screws

| Where | Screws |
| --- | --- |
| Encoder to front panel | 4 × M2.5 × 8 mm |
| DigiAMP+ → standoff → Pi → base posts | 4 × M2.5 × 20 mm |
| Lid (optional) | 2 × M3 × 10 mm |

Use fully threaded machine screws with socket, pan or button heads (not countersunk), about 5 mm head or less. They tap their own thread in the plastic, so no nuts.

1. **Encoder:** pull off the knob, push the shaft through the panel from behind with the pins pointing right (seen from the front). The two right-hand screws go through the board's holes. The two left posts take a printed washer that clamps the board's notched edge.
2. **Boards:** the round standoffs sit between the Pi and the DigiAMP+. Use the hex ones only if the amp doesn't sit flat.
3. **Close up:** connect the five encoder wires, slide the panel down its grooves, push the feet into the base, then hook the lid on.

Encoder mounting, exploded and assembled. Orange parts come from the small-parts file:

![Encoder on the front panel, exploded](docs/images/rotary_exploded.png)

![Encoder on the front panel, assembled](docs/images/rotary_assembled.png)

Board stack: feet, base, Pi, round standoffs, DigiAMP+, then the four 20 mm screws.

![Board stack with standoffs and feet](docs/images/board_stack.png)

## Open issues and next steps

- [x] Wire the knob; it drives the Spotify volume and the app follows (confirmed 2026-12-21)
- [ ] Measure the DigiAMP+'s green speaker terminal block. The base's rear openings are 12.4 × 13 mm; if the plug part pulls off and fits through, nothing changes, otherwise the openings need enlarging
- [ ] Buy screws: 4 × M2.5 × 8, 4 × M2.5 × 20, 2 × M3 × 10
- [ ] Choose the final supply: measure the 24 V LED supply unloaded (≤ 24.5 V to use) or buy a 19 V 3 A+ brick with a 5.5 × 2.5 mm plug; then consider raising `MAX_RAW`
- [ ] Assemble the case once printing finishes
- [ ] Optional: remove the passwordless-sudo rule used during debugging (`sudo rm /etc/sudoers.d/010-pi-nopasswd`) if you added one
- [ ] Optional: upgrade to a Pi 3B+ for current moOde (AirPlay, radio, web UI)

## Sources

- [Raspberry Pi DigiAMP+ product brief](https://farnell.com/datasheets/4378309.pdf): dimensions, connector positions, power and warnings
- [Raspberry Pi audio HAT documentation](https://www.raspberrypi.com/documentation/accessories/audio.html): GPIO use, mute on GPIO22, power warning
- [Raspberry Pi 3 Model B mechanical drawing](https://datasheets.raspberrypi.com/rpi3/raspberry-pi-3-b-mechanical-drawing.pdf): board footprint and port positions
- [TAS5756M datasheet](https://ti.com/document-viewer/lit/html/slas988): amp chip supply limits
- [Inland rotary encoder module (Micro Center)](https://community.microcenter.com/kb/articles/640-inland-rotary-encoder-module): encoder pinout
- [librespot](https://github.com/librespot-org/librespot) and [spotipi](https://github.com/candemircan/spotipi): ARMv6 build background
- [Raspotify ARMv6 note](https://github.com/dtcooper/raspotify/wiki/Raspotify-on-Pi-v1's-and-Pi-Zero-v1.x): why no prebuilt client exists
- [moOde 8.3.9 release](https://github.com/moode-player/moode/releases/tag/r839prod): archived images and checksums
- [Flashforge PETG settings](https://flashforge.com/fr/products/petg): print temperature and fan ranges

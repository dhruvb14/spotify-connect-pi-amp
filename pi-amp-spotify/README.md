# Pi Amp: Spotify Connect + volume knob on a Raspberry Pi 1 B+ with DigiAMP+

Status as of 2026-12-21: **Spotify Connect and the volume knob are working on the hardware.** The knob drives the Spotify Connect volume, and the app's slider follows it.

## Hardware

| Part | Detail |
|---|---|
| Pi | Raspberry Pi 1 Model B+ Rev 1.2 (ARMv6, single core 700 MHz, 512 MB, Ethernet only) |
| Amp HAT | Raspberry Pi DigiAMP+ (TAS5756M / PCM512x family). Uses GPIO 2/3, 18–21, and **22 (amp mute, do not touch)** |
| Power | 12–24 V DC into the DigiAMP+ barrel jack; the HAT powers the Pi. **Never power the Pi's micro-USB at the same time.** Test supply: 12 V 1.5 A |
| Knob | KY-040-style rotary encoder (Inland KS0013), onboard 10k pull-ups |

Knob wiring (header pins, on the HAT pass-through):

| Encoder | Pin | Signal |
|---|---|---|
| GND | 14 | Ground |
| VCC | 17 | **3.3 V only** (pull-ups go to VCC; 5 V would reach the GPIOs) |
| CLK | 16 | GPIO23 |
| DT | 18 | GPIO24 |
| SW | 22 | GPIO25 |

If the knob turns the wrong way, swap CLK and DT (or swap the numbers in `pi-amp-knob.py`).

## Install

On Raspberry Pi OS Lite (32-bit, Trixie; formerly Raspbian), flashed with the official Raspberry Pi Imager, from your computer:

```bash
./build/build-in-docker.sh && ./package.sh   # on your computer, from the repo root
scp dist/pi-amp-spotify.tar.gz pi@<pi-ip>:~
ssh -t pi@<pi-ip> 'tar xzf pi-amp-spotify.tar.gz && cd pi-amp-spotify && ./install.sh && sudo reboot'
```

Then pick **Pi Amp** in the Spotify app. Check health with `~/pi-amp-spotify/status.sh`. Undo with `./uninstall.sh` (restores config.txt).

`install.sh` installs `alsa-utils` and `python3-libgpiod`, sets `dtparam=audio=off`, appends `dtoverlay=rpi-digiampplus,auto_mute_amp` to config.txt (backup at `config.txt.pi-amp.bak`), creates the `librespot` system user, installs the files below, and enables both services.

## What's in the package

| File | Installed to | Purpose |
|---|---|---|
| `librespot` | `/usr/local/lib/librespot/` | librespot 0.8.0 cross-built for ARMv6 (see "How the librespot binary was built") |
| `alsa-versionfix.c` | not installed | Fallback LD_PRELOAD shim for older binaries, see "ALSA shim" below. Rebuilt from source at install if gcc exists |
| `pi-amp-spotify` | `/usr/local/bin/` | Finds the DigiAMP+ card, pins the hardware volume cap, starts librespot |
| `pi-amp-onevent` | `/usr/local/bin/` | librespot `--onevent` hook: writes the Spotify volume (0–65535) to `/run/librespot/volume` (RAM) for the logger |
| `pi-amp-knob.py` | `/usr/local/bin/` | Knob daemon (libgpiod edge events); sends Spotify volume commands to librespot's control socket |
| `librespot.service`, `pi-amp-knob.service` | `/etc/systemd/system/` | Services; librespot reads `MAX_RAW` from `/etc/default/pi-amp` |
| `/etc/default/pi-amp` | written by `install.sh` | The volume cap (`MAX_RAW`), asked for at install; change with `sudo pi-amp-volume set-cap DB` |
| `pi-amp-volume` | `/usr/local/bin/` | Cap tool: `status`, `test DB`, `ramp`, `set-cap DB`, `guide`; `--json` for AI use. Tests hold a level while watching under-voltage, the throttled flag and XRUNs, and drop to the cap on any trip |
| `status.sh` | (run in place) | Power, volume, playback, ALSA buffer sizes and service health |
| `pi-amp-powerlog.sh` + `.service` | `/usr/local/bin/`, `/etc/systemd/system/` | **Debug logger, installed but not enabled.** Sleeps while idle; during playback samples power, underruns, CPU (system + librespot) and volume (Spotify + hardware) every second. `install.sh` asks for the write mode: `live` (a line every second, written every second) or `buffered` (a line every 30 s, written every 5 min); saved in `pi-amp-powerlog.service.d/mode.conf`. Dips and underruns are always written and fsynced at once with full CPU/volume context. ~1–2% CPU while playing. Enable: `sudo systemctl enable --now pi-amp-powerlog` |

## Volume design and the −4 dB cap

- The amp's hardware `Digital` control is **pinned at raw 199 (−4 dB)** when librespot starts. Raw scale: 207 = 0 dB, 0.5 dB per step.
- librespot uses **software volume** (`--mixer softvol --volume-ctrl log --volume-range 60`) below that. Spotify's slider at 100% equals −4 dB and cannot go louder.
- The knob controls the **Spotify Connect volume**, the same value as the app's slider, so turning the knob moves the slider in the app and the reverse. Each detent is one volume step (`VOLUME_STEPS=32` in `pi-amp-spotify`, so 32 detents from 0 to 100%; about 1.9 dB each on the 60 dB log curve). A short press mutes (Spotify volume 0) and a second press, or a turn, restores. A long press (≥ 0.6 s) is play/pause. The knob does nothing while no phone or computer is connected to Pi Amp.
- How: librespot 0.8.0 has no outside control interface, so `build/patches/0001-control-socket.patch` adds a Unix datagram socket (`PI_AMP_CONTROL_SOCKET`, here `/run/librespot/control`). The knob sends `up`, `down`, `set N` or `playpause`, and librespot handles them through Spirc, the same path as the app's own commands, which pushes the change back to the app. The hardware `Digital` control stays pinned at the cap, so 100% can never go louder than the cap.
- Why −4 dB: on the 12 V 1.5 A supply, ramp tests went from −35 dB up to −4 dB with no under-voltage and no reboot. At −4 dB heavy bass distorts slightly (at 12 V the amp runs out of output voltage on bass peaks), which was judged acceptable; speakers are rated 50 W+ RMS each. Drop to raw 195 (−6 dB) for clean bass. A 19–24 V supply raises the clipping point by roughly 4–6 dB. To change the cap: `sudo pi-amp-volume set-cap DB` (or edit `/etc/default/pi-amp` and restart both services). Only raise it with a stronger supply (planned: 24 V 2.5 A, measure ≤ 24.5 V unloaded first, or 19 V 3 A).
- Note: `amixer` percentages on this chip are raw steps, not loudness. 69% is −32 dB, 10% is about −93 dB (silent). Use raw numbers.

## ALSA shim: the symbol-version bug (fixed in the build; shim kept as fallback)

The prebuilt `librespot` was linked against an empty **stub** `libasound` (needed for cross-compiling) that had **no symbol versions**. At runtime the Pi's real libasound has two versions of some functions: the modern `ALSA_0.9.0rc4` one and a legacy `ALSA_0.9` one from 2003 that returns values instead of writing them through the pointer. Unversioned references bind to the legacy versions, so these 8 calls returned garbage:

`snd_pcm_hw_params_get_buffer_size{,_min,_max}`, `snd_pcm_hw_params_get_period_size{,_min,_max}`, `snd_pcm_hw_params_set_buffer_size_near`, `snd_pcm_hw_params_set_period_size_near`

Symptom: Spotify connects and shows "playing" but there is no sound. librespot's player thread spins at ~80% CPU calling `snd_pcm_writei` with an empty buffer (period size read as 0); `/proc/asound/card0/pcm0p/sub0/status` stays `PREPARED` with `hw_ptr 0`.

Fix: `libalsa-versionfix.so` defines those 8 names and forwards each to its `ALSA_0.9.0rc4` version via `dlvsym`. It is loaded by `Environment=LD_PRELOAD=...` in `librespot.service`. `status.sh` reports whether it is loaded.

**If you ever rebuild librespot**, fix it at the source and the shim becomes unnecessary. Either give the stub a version script matching the real library (e.g. `-Wl,--version-script` declaring `ALSA_0.9` and `ALSA_0.9.0rc4` with the right symbols marked default), or link against the real `libasound.so.2` copied from the Pi. Check the result with `readelf -V librespot`: it must list a `libasound.so.2` version-needs entry including `ALSA_0.9.0rc4`. (The spotipi project avoids the problem by building inside an emulated ARMv6 Raspbian container, about 45 minutes.)

## How the librespot binary was built

The first `librespot` binary was cross-compiled on x86_64 Linux on 2026-12-20. Builds now come from `build/build-librespot-armv6.sh` in this repository. `build-librespot-armv6.sh` reproduces it step by step.

| | |
|---|---|
| Source | librespot **v0.8.0**, commit `d36f9f1907e8cc9d68a93f8ebc6b627b1bf7267d` |
| Toolchain | rustc 1.100.1, Rust target `arm-unknown-linux-gnueabihf` (ARMv6 hard-float), zig 0.17.1 as the C compiler/linker via `cargo-zigbuild` 0.25.1 |
| Target | `arm-unknown-linux-gnueabihf.2.31`, CPU `arm1176jzf-s` (the Pi 1's core), glibc ≥ 2.31 |
| Features | `--no-default-features --features "rustls-tls-webpki-roots,alsa-backend,with-libmdns"` (Rust TLS with built-in CA roots, so no OpenSSL; ALSA output; built-in mDNS for Spotify discovery) |
| sha256 | `1d799285d16026ab0cc1b0e8849de1f91e5aea01b2733031d5c99fe3fc071e08` |

How it works:

1. **Why zig:** a normal cross-gcc for `armhf` links C runtime objects built for ARMv7, which crash a Pi 1 with "Illegal instruction" even when Rust itself targets ARMv6. zig builds the C runtime for the exact CPU given by `-mcpu=arm1176jzf_s`.
2. **ALSA stub:** cross-compiling needs a `libasound` to link against, and there was no ARMv6 copy in the build environment. So the build generated an empty C function for every `snd_*` call in the `alsa-sys` 0.3.1 crate (1,283 functions), compiled it as `libasound.so` with soname `libasound.so.2`, and pointed pkg-config at it. At runtime the Pi's real `libasound.so.2` is loaded instead. **This stub had no symbol versions, which is the cause of the ALSA bug described above and the reason the shim is needed.**
3. **Build flags:** `RUSTFLAGS="-C target-cpu=arm1176jzf-s -C link-arg=-mcpu=arm1176jzf_s"` and `CFLAGS_arm_unknown_linux_gnueabihf="-mcpu=arm1176jzf_s"`, so Rust code, C code compiled by crates (such as `ring`) and the link step all target the ARM1176.
4. **Checks done on the result:** `readelf -A` reports `Tag_CPU_arch: v6`, `Thumb-1`, `VFPv2`. A full disassembly (`llvm-objdump --mattr=+v7`, about 2.5 million instructions) found no ARMv7-only instructions (`movw`, `dmb`, `sdiv`, NEON and similar; the three `movt` matches were constant data, not code). Newest glibc symbol needed: `GLIBC_2.30`. Dynamic libraries: `libasound.so.2`, `libc`, `libm`, `libpthread`, `libdl`.

### Fixing it at the source (next rebuild)

Give the stub the same symbol versions as the real library, so the binary records `ALSA_0.9.0rc4` and the shim is no longer needed. Simplest: copy `/usr/lib/arm-linux-gnueabihf/libasound.so.2` from the Pi into `stub/` and link against that instead of the generated stub (`ln -s libasound.so.2 stub/libasound.so`). Then confirm with `readelf -V librespot | grep -A3 libasound`, which must show `ALSA_0.9.0rc4`, and remove `LD_PRELOAD` from `librespot.service`.

## Verified results (2026-12-20, Trixie, kernel 6.18, librespot 0.8.0)

| Check | Result |
|---|---|
| ARMv6 binary runs | Yes, no illegal instruction |
| Card detection / overlay | DigiAMP+ is card 0; HAT EEPROM is read but loads no conflicting overlay |
| Mixer control name | `Digital` exists |
| Spotify discovery across VLANs | Works with the router's mDNS reflector enabled |
| Amp unmute on playback | GPIO22 goes high when playing (`auto_mute_amp` works) |
| CPU while streaming 160 kbps | librespot ~17% (decode runs ~3.7x real time) |
| Knob daemon idle CPU | 0% (was 8–15% with gpiozero/lgpio polling) |
| Power on 12 V 1.5 A, slider 100% | No under-voltage up to −4 dB (both detectors); −4 dB distorts slightly on heavy bass → cap −4 dB |

Log noise: `libmdns::fsm couldn't parse packet from <gateway>:5353: class 1440 is invalid` came from the router's (UniFi) mDNS reflector (~55/min, discovery still works). It is now silenced with `RUST_LOG=libmdns=error,librespot=info` in `librespot.service` to save CPU and SD writes.

Power tests, 2026-12-20. Ramp 1: −35 → −9 dB in 2 dB steps, clean. Then 4.5 min with the Spotify slider at 100% at −9 dB on the 12 V 1.5 A supply: no under-voltage from either detector (firmware `get_throttled`, kernel `rpi_volt` alarm), no reboot. One audio underrun was seen while a 1-second monitoring loop and the mDNS log spam were also running. Note: both detectors watch the Pi's 5 V rail behind the DigiAMP+'s regulator, not the 12 V input, so they catch only sag bad enough to starve the Pi. Use an inline DC meter on the 12 V lead to see real draw. Ramp 2 (with `pi-amp-powerlog` running): −9 → −4 dB in 1 dB steps every 10 s, no under-voltage, no underruns, temp 38–39 °C, but −4 dB distorts slightly on heavy bass. Cap set to −4 dB.

## Troubleshooting

```bash
~/pi-amp-spotify/status.sh                     # one-shot health check
journalctl -u librespot -f | grep -v libmdns   # Spotify log
journalctl -u pi-amp-knob -f                   # knob log
amixer -c 0 sset Digital 137                   # emergency: amp to -35 dB
sudo cat /var/log/pi-amp-power.log             # power logger (dips are fsynced instantly)
```

- **Connects but silent, librespot near 80% CPU:** the binary lacks ALSA symbol versions. Rebuild with `build/` (the build refuses to output such a binary), or enable the fallback shim as described in `alsa-versionfix.c`.
- **Pi reboots at high volume:** power supply sagging. Check `vcgencmd get_throttled` (non-zero = under-voltage happened), lower the cap with `sudo pi-amp-volume set-cap`, or use the bigger supply.
- **Device disappears from Spotify / can't connect:** `sudo systemctl restart librespot`. Attaching a debugger to librespot pauses it and breaks the Connect handshake.

## Debug access used during setup

The Pi was set up for key login and passwordless sudo for `pi` (`/etc/sudoers.d/010-pi-nopasswd`). Remove that file if you no longer want it: `sudo rm /etc/sudoers.d/010-pi-nopasswd`.

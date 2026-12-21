# Changelog

## 2026-12-21: automatic updates and a size cap for the power log

- `install.sh` turns on automatic updates (`unattended-upgrades`, skip with `AUTO_UPDATE=0`).
  - `52pi-amp-auto-upgrades` matches the Raspbian and Raspberry Pi Foundation origins. The stock setup only matches Debian's security origin, which Raspbian (the ARMv6 build of Raspberry Pi OS) doesn't use.
  - Updates install daily at 03:00–03:30. When one needs it (for example a new kernel), the Pi reboots at 04:00 the same night (`apt-daily-upgrade-pi-amp.conf` moves the upgrade timer from 06:00).
- The power log is capped by logrotate: it rotates at 10 MB and keeps 9 compressed old files.

## 2026-12-21: knob controls the Spotify volume, in sync with the app

- The knob now turns the Spotify Connect volume, the same value as the app's slider. Before, it turned the amp's hardware control, and that was capped by wherever the Spotify slider sat.
- Each detent is 1/32 of the range (`VOLUME_STEPS` in `pi-amp-spotify`). A short press mutes and unmutes; a long press (≥ 0.6 s) is play/pause.
- The hardware control stays pinned at the cap, so 100% is still the cap.
- New `build/patches/0001-control-socket.patch` gives librespot a local control socket (`/run/librespot/control`, commands `up`, `down`, `set N`, `playpause`). The commands go through Spirc, so the app is told about each change. `build-librespot-armv6.sh` applies the patch to a clean checkout on every build.
- Audio output is now 32-bit (`AUDIO_FORMAT=S32`, was S16), so the software volume keeps full precision when turned down. CPU use is unchanged: librespot averaged 17% over 2 minutes of music, about 15% steady, with brief spikes at track changes. No underruns.
- Power log field `spotify=` renamed to `spotify_volume=` (the Spotify Connect volume, 0–100%), so it's clear what it measures. This also applies to `pi-amp-volume` test lines.
- Fixed a false "no ALSA_0.9.0rc4" failure in the build's verify step: `readelf | grep -q` could hit SIGPIPE under `pipefail`.

## 2026-12-20: volume cap set per install, `pi-amp-volume` tool

- `install.sh` asks for the volume cap in dB (default −4; `MAX_DB=-4 ./install.sh` skips the question) and saves it in `/etc/default/pi-amp`. Both services read it from there, so the cap is no longer copied into two unit files.
- New `pi-amp-volume` with `status`, `test DB`, `ramp`, `set-cap DB` and `guide`. A test holds a louder level while music plays, watches under-voltage, the throttled flag and underruns, and drops back to the cap on any trip or interrupt. It refuses levels above 0 dB.
- Every command takes `--json` and has clear exit codes, so an AI assistant can find the cap with you over SSH. `pi-amp-volume guide` tells it the procedure.
- Tests write `VOLTEST` lines into the power log.
- `status.sh` reads the cap from `/etc/default/pi-amp`.

## 2026-12-20: power logger, live mode and event context

- `pi-amp-powerlog` has two write modes, picked when `install.sh` runs (or set with `LOG_MODE=live|buffered`):
  - `live` (default) logs a line every second of playback and writes it every second.
  - `buffered` logs a line every 30 s and writes every 5 minutes, as before.
- Every line and event now includes CPU use (whole system and librespot), the Spotify volume, the hardware `Digital` volume, temperature, load and sound card state. Power dips and underruns can now be matched to what was happening.
- New `pi-amp-onevent` hook: librespot reports Spotify volume changes, and the hook keeps the current value in `/run/librespot/volume` (RAM, no SD writes).
- `librespot.service` creates `/run/librespot`; the `pi-amp-spotify` launcher passes `--onevent`.
- Session summaries (`PLAYBACK END`) report peak system CPU, peak librespot CPU and peak Spotify volume.

## 2026-12-20: logger only runs during playback

- `pi-amp-powerlog` sleeps while nothing plays: it polls the sound card every 2 s, with no disk writes.
- Monitoring starts on playback and stops 30 s after it ends, writing a one-line summary.

## 2026-12-20: first public release

- Spotify Connect (librespot 0.8.0, built from source for ARMv6) on a Pi 1 B+ with DigiAMP+.
- ALSA symbol versions fixed in the build, so no `LD_PRELOAD` shim is needed.
- Rotary knob daemon (libgpiod), hardware volume cap at −4 dB, SD-friendly power logger.

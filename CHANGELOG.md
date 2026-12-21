# Changelog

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

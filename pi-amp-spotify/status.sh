#!/bin/bash
echo "=== Model ==="; cat /proc/device-tree/model; echo
echo "=== Power / temp (throttled must be 0x0) ==="; vcgencmd get_throttled; vcgencmd measure_temp
echo "=== Sound cards ==="; aplay -l
CAP=$(sed -n "s/^MAX_RAW=//p" /etc/default/pi-amp 2>/dev/null); CAP=${CAP:-199}
echo "=== Amp volume (Digital; cap raw ${CAP:-?}, 207 = 0 dB, 0.5 dB/step) ==="; amixer -c 0 sget Digital | tail -1
echo "=== Playback ==="; grep -E "state|hw_ptr" /proc/asound/card0/pcm0p/sub0/status 2>/dev/null || echo closed
echo "=== Amp mute control GPIO22 (driven by auto_mute_amp) ==="; pinctrl get 22 2>/dev/null
echo "=== ALSA period/buffer (0 or missing while playing = ALSA symbol-version bug) ==="; grep -E "period_size|buffer_size" /proc/asound/card0/pcm0p/sub0/hw_params 2>/dev/null || echo "(not playing)"
echo "=== Spotify service ==="; systemctl --no-pager -l status librespot | head -12
echo "=== Knob service ==="; systemctl --no-pager -l status pi-amp-knob | head -8
echo "=== Volume tool ==="; pi-amp-volume status 2>/dev/null | head -4
echo "=== CPU now ==="; top -bn1 | head -12

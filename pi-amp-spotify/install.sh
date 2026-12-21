#!/bin/bash
# Pi 1 + DigiAMP+ : Spotify Connect + volume knob on Raspberry Pi OS Lite (32-bit). Undo with ./uninstall.sh
set -e
cd "$(dirname "$0")"
[ -x librespot ] || { echo "librespot binary missing: build it on your computer (see README: Build) and run ./package.sh"; exit 1; }
echo "=== System ==="; uname -m; grep PRETTY /etc/os-release
CFG=/boot/firmware/config.txt; [ -f "$CFG" ] || CFG=/boot/config.txt
OVL=$(dirname "$CFG")/overlays
echo "=== Packages ==="
sudo apt-get update -qq
sudo apt-get install -y -qq alsa-utils python3-libgpiod
echo "=== Amp overlay in $CFG ==="
[ -e "$CFG.pi-amp.bak" ] || sudo cp "$CFG" "$CFG.pi-amp.bak"
O=rpi-digiampplus; [ -e "$OVL/$O.dtbo" ] || O=iqaudio-digiampplus
sudo sed -i 's/^dtparam=audio=on/dtparam=audio=off/' "$CFG"
grep -q "^dtoverlay=$O" "$CFG" || echo "dtoverlay=$O,auto_mute_amp" | sudo tee -a "$CFG"
echo "=== Spotify (librespot) ==="
id librespot >/dev/null 2>&1 || sudo useradd --system --no-create-home --groups audio --shell /usr/sbin/nologin librespot
sudo install -D -m 755 librespot /usr/local/lib/librespot/librespot
sudo install -m 755 pi-amp-spotify pi-amp-onevent /usr/local/bin/
sudo install -d -o librespot -g audio /var/cache/librespot
/usr/local/lib/librespot/librespot --version
echo "=== Knob ==="
sudo install -m 755 pi-amp-knob.py /usr/local/bin/pi-amp-knob.py
sudo install -m 644 librespot.service pi-amp-knob.service /etc/systemd/system/
echo "=== Debug power logger (installed, not enabled: sudo systemctl enable --now pi-amp-powerlog) ==="
sudo install -m 755 pi-amp-powerlog.sh /usr/local/bin/pi-amp-powerlog.sh
sudo install -m 644 pi-amp-powerlog.service /etc/systemd/system/
# Only logs while music plays. LOG_MODE=live|buffered skips the question.
if [ -z "$LOG_MODE" ]; then
  LOG_MODE=live
  if [ -t 0 ]; then
    echo "While music plays, write the log:"
    echo "  1) live: a line every second, written every second (default)"
    echo "  2) buffered: a line every 30 s, kept in RAM, written every 5 min (gentlest on the SD card)"
    read -r -p "Choice [1]: " a
    [ "$a" = 2 ] && LOG_MODE=buffered
  fi
fi
case "$LOG_MODE" in live|buffered) ;; *) echo "LOG_MODE must be live or buffered"; exit 1;; esac
sudo install -d /etc/systemd/system/pi-amp-powerlog.service.d
printf '[Service]\nEnvironment=LOG_MODE=%s\n' "$LOG_MODE" | sudo tee /etc/systemd/system/pi-amp-powerlog.service.d/mode.conf >/dev/null
echo "Logger mode: $LOG_MODE"
sudo rm -f /etc/systemd/system/librespot.service.d/alsa-versionfix.conf   # old drop-in, now in the unit
sudo rmdir /etc/systemd/system/librespot.service.d 2>/dev/null || true
sudo systemctl daemon-reload
sudo systemctl enable librespot.service pi-amp-knob.service
systemctl is-enabled -q pi-amp-powerlog && sudo systemctl restart pi-amp-powerlog
echo
echo "Done. Reboot now:  sudo reboot"
echo "Then pick 'Pi Amp' in the Spotify app."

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
sudo install -m 755 pi-amp-spotify /usr/local/bin/pi-amp-spotify
sudo install -d -o librespot -g audio /var/cache/librespot
/usr/local/lib/librespot/librespot --version
echo "=== Knob ==="
sudo install -m 755 pi-amp-knob.py /usr/local/bin/pi-amp-knob.py
sudo install -m 644 librespot.service pi-amp-knob.service /etc/systemd/system/
# Optional debug logger (installed, not enabled): sudo systemctl enable --now pi-amp-powerlog
sudo install -m 755 pi-amp-powerlog.sh /usr/local/bin/pi-amp-powerlog.sh
sudo install -m 644 pi-amp-powerlog.service /etc/systemd/system/
sudo rm -f /etc/systemd/system/librespot.service.d/alsa-versionfix.conf   # old drop-in, now in the unit
sudo rmdir /etc/systemd/system/librespot.service.d 2>/dev/null || true
sudo systemctl daemon-reload
sudo systemctl enable librespot.service pi-amp-knob.service
echo
echo "Done. Reboot now:  sudo reboot"
echo "Then pick 'Pi Amp' in the Spotify app."

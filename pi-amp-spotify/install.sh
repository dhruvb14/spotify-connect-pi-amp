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
echo "=== Automatic updates (AUTO_UPDATE=0 ./install.sh to skip) ==="
if [ "${AUTO_UPDATE:-1}" = 1 ]; then
  sudo apt-get install -y -qq unattended-upgrades
  sudo install -m 644 52pi-amp-auto-upgrades /etc/apt/apt.conf.d/52pi-amp-auto-upgrades
  sudo install -D -m 644 apt-daily-upgrade-pi-amp.conf /etc/systemd/system/apt-daily-upgrade.timer.d/pi-amp.conf
  echo "Updates install daily 03:00-03:30 from the Raspbian and Raspberry Pi repositories; reboots at 04:00 only if one needs it"
  echo "Time zone: $(timedatectl show -p Timezone --value) (change: sudo timedatectl set-timezone Area/City), clock synced: $(timedatectl show -p NTPSynchronized --value)"
fi
echo "=== Volume cap ==="
# Loudest level the amp may reach (hardware Digital, 0 dB = raw 207, 0.5 dB/step).
# MAX_DB=-4 ./install.sh skips the question. Find your own with: pi-amp-volume guide
CUR=$(sed -n 's/^MAX_RAW=//p' /etc/default/pi-amp 2>/dev/null)
DEF_DB=-4; [ -n "$CUR" ] && DEF_DB=$(awk -v r="$CUR" 'BEGIN{printf "%g", (r-207)/2}')
if [ -z "$MAX_DB" ]; then
  MAX_DB=$DEF_DB
  if [ -t 0 ]; then
    echo "Volume cap in dB (0 = amp's full 0 dB, the most allowed; -4 was safe on a 12 V 1.5 A supply)."
    echo "Weak supply or unsure? Start low (e.g. -10) and raise it later with pi-amp-volume."
    read -r -p "Cap [$DEF_DB]: " a; [ -n "$a" ] && MAX_DB=$a
  fi
fi
MAX_RAW=$(awk -v d="$MAX_DB" 'BEGIN{ if (d !~ /^-?[0-9]+(\.[0-9]+)?$/ || d > 0 || d < -60) exit 1; printf "%d", 207 + d*2 + 0.5 }') \
  || { echo "Cap must be a number from -60 to 0 (dB)"; exit 1; }
printf '%s\n' "# Pi Amp settings, read by librespot.service and pi-amp-knob.service." \
  "# MAX_RAW: loudest hardware Digital level (207 = 0 dB, 0.5 dB/step). Change with: sudo pi-amp-volume set-cap DB" \
  "MAX_RAW=$MAX_RAW" | sudo tee /etc/default/pi-amp >/dev/null
echo "Cap: $MAX_DB dB (raw $MAX_RAW) in /etc/default/pi-amp"
sudo install -m 755 pi-amp-volume /usr/local/bin/pi-amp-volume
echo "=== Knob ==="
sudo install -m 755 pi-amp-knob.py /usr/local/bin/pi-amp-knob.py
sudo install -m 644 librespot.service pi-amp-knob.service /etc/systemd/system/
echo "=== Debug power logger (installed, not enabled: sudo systemctl enable --now pi-amp-powerlog) ==="
sudo install -m 755 pi-amp-powerlog.sh /usr/local/bin/pi-amp-powerlog.sh
sudo install -m 644 pi-amp-powerlog.service /etc/systemd/system/
sudo install -m 644 pi-amp-powerlog.logrotate /etc/logrotate.d/pi-amp-powerlog   # cap: 10 MB x 10 files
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
echo "To find the loudest level your supply handles: pi-amp-volume guide"

#!/bin/bash
CFG=/boot/firmware/config.txt; [ -f "$CFG" ] || CFG=/boot/config.txt
sudo systemctl disable --now librespot.service pi-amp-knob.service pi-amp-powerlog.service 2>/dev/null
sudo rm -f /etc/systemd/system/pi-amp-powerlog.service /usr/local/bin/pi-amp-powerlog.sh /usr/local/bin/pi-amp-onevent /usr/local/bin/pi-amp-volume /etc/default/pi-amp
sudo rm -rf /etc/systemd/system/pi-amp-powerlog.service.d
sudo rm -f /etc/logrotate.d/pi-amp-powerlog /etc/apt/apt.conf.d/52pi-amp-auto-upgrades
sudo rm -rf /etc/systemd/system/apt-daily-upgrade.timer.d/pi-amp.conf   # unattended-upgrades package is left installed
sudo rm -f /etc/systemd/system/librespot.service /etc/systemd/system/pi-amp-knob.service /usr/local/bin/pi-amp-spotify /usr/local/bin/pi-amp-knob.py
sudo rm -rf /etc/systemd/system/librespot.service.d
sudo rm -rf /usr/local/lib/librespot /var/cache/librespot
sudo userdel librespot 2>/dev/null
[ -e "$CFG.pi-amp.bak" ] && sudo mv "$CFG.pi-amp.bak" "$CFG"
sudo systemctl daemon-reload
echo "Removed. Reboot to finish."

#!/bin/bash
# SD-friendly power/playback logger for debugging.
# Samples into RAM; appends to disk every FLUSH_SECS (default 300).
# On a power dip (kernel rpi_volt alarm or firmware throttled flag) or an audio
# underrun it writes immediately and fsyncs, so the evidence survives a brownout.
# Run as the pi-amp-powerlog service (starts on boot, so a brownout reboot shows
# up as a new "START" line). Log: /var/log/pi-amp-power.log
#
# Built for a single-core Pi 1: the 1-second checks use only bash builtins
# (no forks). The firmware flag (vcgencmd) is read every 5 s; its "has occurred"
# bits latch, so a dip between reads is still caught.
#
# Only monitors while music plays. While idle it just checks every IDLE_POLL s
# whether the sound card is open (one builtin file read, no disk writes). Playback
# starts a session; IDLE_GRACE s after the card closes (librespot closes it on
# pause/stop) the session ends with a one-line summary and a single disk write.
LOG="${LOG:-/var/log/pi-amp-power.log}"
FLUSH_SECS="${FLUSH_SECS:-300}"
SAMPLE_EVERY="${SAMPLE_EVERY:-30}"   # routine sample line every N s (events are always logged)
IDLE_POLL="${IDLE_POLL:-2}"          # seconds between "is music playing?" checks while idle
IDLE_GRACE="${IDLE_GRACE:-30}"       # seconds of silence before a session ends
ALARM=""
for h in /sys/class/hwmon/hwmon*; do read -r nm < "$h/name"; [ "$nm" = rpi_volt ] && ALARM="$h/in0_lcrit_alarm"; done
PCM=/proc/asound/card0/pcm0p/sub0/status

exec {SLP}<> <(:)                      # builtin sleep: read with timeout on an idle fd
nap() { read -r -t "$1" -u "$SLP" _; }
now() { printf -v NOW '%(%F %T)T' -1; }

buf=""
log()   { now; buf+="$NOW $*"$'\n'; }
flush() { [ -n "$buf" ] || return 0; printf '%s' "$buf" >> "$LOG"; buf=""; [ "$1" = sync ] && sync "$LOG"; }
trap 'log "STOP (signal)"; flush sync; exit 0' TERM INT

pcm_state() { ST=closed; [ -r "$PCM" ] || return; local k v; while read -r k v; do [ "$k" = "state:" ] && { ST=$v; return; }; done < "$PCM"; }
cpu_ticks() { local -a f; read -ra f < "/proc/$1/stat" 2>/dev/null && TICKS=$(( f[13]+f[14] )) || TICKS=0; }
digital()   { amixer -c 0 sget Digital | sed -nE 's/.*Playback ([0-9]+) \[.*/\1/p' | head -1; }

T=$(vcgencmd get_throttled); T=${T#*=}
log "START boot=$(uptime -s) throttled=$T kernel=$(uname -r) alarm_file=${ALARM:-none}"
flush sync

prev_t=$T; prev_al=0; active=0

dip() {  # $1 = reason
  log "*** POWER DIP ($1) throttled=$T lcrit_alarm=$AL pcm=$ST digital=$(digital)"
  dmesg | grep -i volt | tail -2 | while read -r l; do log "    dmesg: $l"; done
  flush sync
}

start_session() {
  active=1; n=0; xruns=0; max_cpu=0; prev_st=""; sess_start=$SECONDS; last_play=$SECONDS; last_flush=$SECONDS
  L=$(systemctl show -p MainPID --value librespot); cpu_ticks "$L"; c0=$TICKS
  log "PLAYBACK START digital=$(digital)"
}

end_session() {
  T=$(vcgencmd get_throttled); T=${T#*=}
  log "PLAYBACK END after $(( last_play - sess_start + IDLE_POLL ))s: max librespot cpu ${max_cpu}%, xruns $xruns, throttled=$T"
  flush sync; active=0
}

while :; do
  if (( !active )); then
    nap "$IDLE_POLL"; pcm_state
    [ "$ST" = closed ] && continue
    start_session
  fi

  nap 1; n=$((n+1))
  AL=0; [ -n "$ALARM" ] && read -r AL < "$ALARM"
  pcm_state
  (( n % 5 == 0 )) && { T=$(vcgencmd get_throttled); T=${T#*=}; }

  if [ "$AL" != "$prev_al" ]; then
    [ "$AL" = 1 ] && dip "kernel rpi_volt alarm" || { log "kernel alarm cleared"; flush sync; }
    prev_al=$AL
  fi
  if [ "$T" != "$prev_t" ]; then
    [ "$T" != 0x0 ] && dip "firmware flag" || { log "firmware flag cleared"; flush sync; }
    prev_t=$T
  fi

  if [ "$ST" = XRUN ] && [ "$prev_st" != XRUN ]; then
    xruns=$((xruns+1)); read -r la _ < /proc/loadavg
    log "*** XRUN (audio underrun #$xruns) load=$la"; flush sync
  fi
  prev_st=$ST

  if (( n % SAMPLE_EVERY == 0 )) && [ "$ST" != closed ]; then
    L2=$(systemctl show -p MainPID --value librespot)
    if [ "$L2" != "$L" ]; then L=$L2; cpu_ticks "$L"; c0=$TICKS; fi
    cpu_ticks "$L"; pct=$(( (TICKS-c0)*100/(SAMPLE_EVERY*100) )); c0=$TICKS
    (( pct > max_cpu )) && max_cpu=$pct
    read -r tm < /sys/class/thermal/thermal_zone0/temp; read -r la _ < /proc/loadavg
    log "ok throttled=$T alarm=$AL pcm=$ST librespot_cpu=${pct}% temp=$((tm/1000))C load=$la digital=$(digital)"
  fi

  if (( SECONDS - last_flush >= FLUSH_SECS )); then
    log "--- flush: max librespot cpu ${max_cpu}% xruns so far $xruns"
    flush; last_flush=$SECONDS
  fi

  [ "$ST" != closed ] && last_play=$SECONDS
  (( SECONDS - last_play >= IDLE_GRACE )) && end_session
done

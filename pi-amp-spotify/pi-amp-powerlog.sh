#!/bin/bash
# SD-friendly power/playback logger for debugging. Log: /var/log/pi-amp-power.log
#
# Only works while music plays. While idle it checks every IDLE_POLL s whether
# the sound card is open (one builtin file read, no disk writes). Playback starts
# a session; IDLE_GRACE s after the card closes (librespot closes it on pause or
# stop) the session ends with a one-line summary.
#
# During a session it samples every second: power (kernel rpi_volt alarm, and the
# firmware throttled flag every 5 s; its "has occurred" bits latch, so nothing is
# missed between reads), audio underruns, CPU (whole system and librespot),
# temperature, load, and volume (Spotify slider + the amp's hardware Digital).
#
# LOG_MODE picks how samples reach the SD card (set by install.sh):
#   live      one line per second, appended every second (default; this box
#             plays a few hours a month, so ~0.3 MB/hour of playback is fine)
#   buffered  one line every SAMPLE_EVERY s, kept in RAM, appended every FLUSH_SECS
# In both modes a power dip, underrun, session start/end or STOP is written at
# once and fsynced, with full CPU and volume context, so it survives a brownout.
#
# Runs as the pi-amp-powerlog service (starts on boot, so a brownout reboot shows
# up as a new "START" line). Built for a single-core Pi 1: the 1-second path uses
# only bash builtins (no forks); amixer runs every 5 s and on events.
LOG="${LOG:-/var/log/pi-amp-power.log}"
LOG_MODE="${LOG_MODE:-live}"
if [ "$LOG_MODE" = buffered ]; then
  FLUSH_SECS="${FLUSH_SECS:-300}"; SAMPLE_EVERY="${SAMPLE_EVERY:-30}"
else
  LOG_MODE=live; FLUSH_SECS=1; SAMPLE_EVERY="${SAMPLE_EVERY:-1}"
fi
IDLE_POLL="${IDLE_POLL:-2}"          # seconds between "is music playing?" checks while idle
IDLE_GRACE="${IDLE_GRACE:-30}"       # seconds of silence before a session ends
VOLFILE="${VOLFILE:-/run/librespot/volume}"   # Spotify volume 0-65535, written by pi-amp-onevent
ALARM=""
for h in /sys/class/hwmon/hwmon*; do read -r nm < "$h/name"; [ "$nm" = rpi_volt ] && ALARM="$h/in0_lcrit_alarm"; done
PCM=/proc/asound/card0/pcm0p/sub0/status
NCPU=$(nproc)

exec {SLP}<> <(:)                      # builtin sleep: read with timeout on an idle fd
nap() { read -r -t "$1" -u "$SLP" _; }
now() { printf -v NOW '%(%F %T)T' -1; }

buf=""
log()   { now; buf+="$NOW $*"$'\n'; }
flush() { [ -n "$buf" ] || return 0; printf '%s' "$buf" >> "$LOG"; buf=""; [ "$1" = sync ] && sync "$LOG"; }
trap 'log "STOP (signal)"; flush sync; exit 0' TERM INT

pcm_state() { ST=closed; [ -r "$PCM" ] || return; local k v; while read -r k v; do [ "$k" = "state:" ] && { ST=$v; return; }; done < "$PCM"; }
throttled() { T=$(vcgencmd get_throttled); T=${T#*=}; }

# --- volume ---------------------------------------------------------------
digital() {  # hardware Digital: DIG=raw, DIGDB=dB (207 = 0 dB, 0.5 dB per step). One fork.
  local out; out=$(amixer -c 0 sget Digital 2>/dev/null)
  [[ $out =~ Playback\ ([0-9]+)\ \[ ]] || { DIG="?"; DIGDB="?"; return; }
  DIG=${BASH_REMATCH[1]}
  local t=$(( (DIG-207)*5 )) s=""; (( t < 0 )) && { s=-; t=$(( -t )); }
  DIGDB="$s$((t/10)).$((t%10))dB"
}
spotify_vol() { SPV="?"; local v; [ -r "$VOLFILE" ] && read -r v < "$VOLFILE" && [[ $v =~ ^[0-9]+$ ]] && SPV=$(( (v*100+32767)/65535 )); }
vol() { VOL="spotify_volume=${SPV}% digital=$DIG($DIGDB)"; }   # sets VOL (no subshell)

# --- CPU (deltas between calls; jiffies) ----------------------------------
sys_prev_tot=0; sys_prev_idle=0; ls_prev=0; L=""
librespot_pid() { L=$(systemctl show -p MainPID --value librespot); }
cpu_sample() {  # sets CPU (system %), LCPU (librespot %, of one core)
  local -a c f; read -ra c < /proc/stat
  local tot=$(( c[1]+c[2]+c[3]+c[4]+c[5]+c[6]+c[7]+c[8] )) idle=$(( c[4]+c[5] ))
  local lt=0; read -ra f < "/proc/$L/stat" 2>/dev/null && lt=$(( f[13]+f[14] ))
  local dt=$(( tot-sys_prev_tot )) di=$(( idle-sys_prev_idle )) dl=$(( lt-ls_prev ))
  if (( dt > 0 && sys_prev_tot > 0 )); then
    CPU=$(( (dt-di)*100/dt )); LCPU=$(( dl*100*NCPU/dt )); (( LCPU < 0 )) && LCPU=0
  else CPU=0; LCPU=0; fi
  sys_prev_tot=$tot; sys_prev_idle=$idle; ls_prev=$lt
}
misc() { read -r tm < /sys/class/thermal/thermal_zone0/temp; TEMP=$((tm/1000)); read -r LA _ < /proc/loadavg; }

# Context for event lines: everything we know right now, volume read fresh.
ctx() { digital; spotify_vol; misc; vol; CTX="cpu=${CPU}% librespot=${LCPU}% $VOL temp=${TEMP}C load=$LA pcm=$ST throttled=$T alarm=$AL"; }   # sets CTX

throttled; AL=0; ST=closed; CPU=0; LCPU=0
log "START mode=$LOG_MODE boot=$(uptime -s) throttled=$T kernel=$(uname -r) alarm_file=${ALARM:-none}"
flush sync

prev_t=$T; prev_al=0; active=0

event() { ctx; log "$1 $CTX"; flush sync; }

dip() {  # $1 = reason
  ctx; log "*** POWER DIP ($1) $CTX"
  dmesg | grep -i volt | tail -2 | while read -r l; do log "    dmesg: $l"; done
  flush sync
}

start_session() {
  active=1; n=0; xruns=0; max_cpu=0; max_lcpu=0; max_spv=0; prev_st=""
  sess_start=$SECONDS; last_play=$SECONDS; last_flush=$SECONDS
  librespot_pid; cpu_sample; digital
  event "PLAYBACK START"
}

end_session() {
  throttled
  log "PLAYBACK END after $(( last_play - sess_start + IDLE_POLL ))s: peak cpu ${max_cpu}%, peak librespot ${max_lcpu}%, peak spotify_volume ${max_spv}%, digital=$DIG($DIGDB), xruns $xruns, throttled=$T"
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
  pcm_state; spotify_vol; cpu_sample
  (( n % 5 == 0 )) && { throttled; digital; L2=$(systemctl show -p MainPID --value librespot); [ "$L2" != "$L" ] && L=$L2; }
  (( CPU > max_cpu )) && max_cpu=$CPU
  (( LCPU > max_lcpu )) && max_lcpu=$LCPU
  [[ $SPV =~ ^[0-9]+$ ]] && (( SPV > max_spv )) && max_spv=$SPV

  if [ "$AL" != "$prev_al" ]; then
    [ "$AL" = 1 ] && dip "kernel rpi_volt alarm" || event "kernel alarm cleared"
    prev_al=$AL
  fi
  if [ "$T" != "$prev_t" ]; then
    [ "$T" != 0x0 ] && dip "firmware flag" || event "firmware flag cleared"
    prev_t=$T
  fi

  if [ "$ST" = XRUN ] && [ "$prev_st" != XRUN ]; then
    xruns=$((xruns+1)); event "*** XRUN (audio underrun #$xruns)"
  fi
  prev_st=$ST

  if (( n % SAMPLE_EVERY == 0 )) && [ "$ST" != closed ]; then
    misc; vol
    log "ok cpu=${CPU}% librespot=${LCPU}% $VOL temp=${TEMP}C load=$LA pcm=$ST throttled=$T alarm=$AL"
  fi

  if (( SECONDS - last_flush >= FLUSH_SECS )); then
    [ "$LOG_MODE" = buffered ] && log "--- flush: peak cpu ${max_cpu}% librespot ${max_lcpu}% xruns so far $xruns"
    flush; last_flush=$SECONDS
  fi

  [ "$ST" != closed ] && last_play=$SECONDS
  (( SECONDS - last_play >= IDLE_GRACE )) && end_session
done

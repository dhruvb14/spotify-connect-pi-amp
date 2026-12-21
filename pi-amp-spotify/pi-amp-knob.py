#!/usr/bin/env python3
# Volume knob for the DigiAMP+: turn = volume, press = mute/unmute.
#
# Uses libgpiod (kernel edge events) instead of gpiozero/lgpio: lgpio's alert
# thread polls ~570x/s and costs 8-15% of the Pi 1's single core even when idle.
# Here the process sleeps in the kernel until an edge arrives, and the kernel
# queues timestamped edges, so fast spins are not lost on the slow CPU.
#
# Works on the amp's hardware "Digital" control, never above MAX_RAW (from
# /etc/default/pi-amp via the service, shared with pi-amp-spotify). Spotify's slider is a separate software stage
# below this, so the two multiply rather than sync.
import os, re, subprocess, sys
from datetime import timedelta

CLK, DT, SW = 23, 24, 25   # GPIO numbers (header pins 16, 18, 22); swap CLK/DT if backwards
STEP = 6                   # raw steps per detent; 0.5 dB each, so 3 dB
MAX_RAW = int(os.environ.get("MAX_RAW", "199"))   # 207 = 0 dB; 199 = -4 dB
CHIP = "/dev/gpiochip0"
PRESS_GAP_NS = 250_000_000  # ignore button bounces within 250 ms


class Quadrature:
    """Gray-code decoder. Feed it (a, b) levels; it returns +1/-1 per detent.
    Pull-ups make the rest (detent) state a=1, b=1. Counting transitions and only
    emitting at the rest state makes it tolerant of contact bounce."""
    # index = prev_state << 2 | new_state, state = a << 1 | b
    TABLE = (0, -1, 1, 0, 1, 0, 0, -1, -1, 0, 0, 1, 0, 1, -1, 0)

    def __init__(self, a=1, b=1):
        self.state = (a << 1) | b
        self.acc = 0

    def update(self, a, b):
        new = (a << 1) | b
        self.acc += self.TABLE[(self.state << 2) | new]
        self.state = new
        if new == 3:                      # back at a detent
            step = 1 if self.acc >= 2 else -1 if self.acc <= -2 else 0
            self.acc = 0
            return step
        return 0


def find_card():
    out = subprocess.run(["aplay", "-l"], capture_output=True, text=True).stdout
    m = re.search(r"^card (\d+):.*(digiamp|iqaudio|pcm512|tas5756)", out, re.I | re.M)
    return m.group(1) if m else "0"


def main():
    import gpiod
    from gpiod.line import Bias, Direction, Edge, Value

    card = find_card()

    def amixer(raw):
        subprocess.run(["amixer", "-q", "-c", card, "sset", "Digital", str(raw)])

    def current():
        out = subprocess.run(["amixer", "-c", card, "sget", "Digital"],
                             capture_output=True, text=True).stdout
        m = re.search(r"Playback (\d+) \[", out)
        return int(m.group(1)) if m else MAX_RAW // 2

    enc = gpiod.LineSettings(direction=Direction.INPUT, bias=Bias.PULL_UP,
                             edge_detection=Edge.BOTH)
    btn = gpiod.LineSettings(direction=Direction.INPUT, bias=Bias.PULL_UP,
                             edge_detection=Edge.FALLING,
                             debounce_period=timedelta(milliseconds=5))
    req = gpiod.request_lines(CHIP, consumer="pi-amp-knob",
                              config={(CLK, DT): enc, SW: btn})

    v = req.get_values([CLK, DT])
    level = {CLK: int(v[0] == Value.ACTIVE), DT: int(v[1] == Value.ACTIVE)}
    quad = Quadrature(level[CLK], level[DT])
    saved = None          # volume before mute, or None when not muted
    last_press = 0
    print(f"Knob ready on card {card}, max raw {MAX_RAW}", flush=True)

    while True:
        req.wait_edge_events()            # blocks in the kernel; no polling
        steps, pressed = 0, False
        for ev in req.read_edge_events():
            rising = ev.event_type == ev.Type.RISING_EDGE
            if ev.line_offset == SW:
                if ev.timestamp_ns - last_press > PRESS_GAP_NS:
                    pressed = True
                    last_press = ev.timestamp_ns
            else:
                level[ev.line_offset] = int(rising)
                steps += quad.update(level[CLK], level[DT])

        if pressed:
            if saved is None:
                saved = current(); amixer(0)
            else:
                amixer(min(saved, MAX_RAW)); saved = None
        if steps:
            saved = None                  # turning the knob cancels mute
            amixer(max(0, min(current() + steps * STEP, MAX_RAW)))


if __name__ == "__main__":
    sys.exit(main())

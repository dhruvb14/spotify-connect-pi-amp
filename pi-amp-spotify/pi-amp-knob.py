#!/usr/bin/env python3
# Volume knob for the DigiAMP+: turn = volume, press = mute/unmute.
#
# Uses libgpiod (kernel edge events) instead of gpiozero/lgpio: lgpio's alert
# thread polls ~570x/s and costs 8-15% of the Pi 1's single core even when idle.
# Here the process sleeps in the kernel until an edge arrives, and the kernel
# queues timestamped edges, so fast spins are not lost on the slow CPU.
#
# Drives the Spotify Connect volume, the same volume as the slider in the Spotify
# app, so the two stay in sync: the knob moves the app's slider and vice versa.
# It sends commands to librespot's control socket (our build/patches/0001 patch):
# "up"/"down" per detent (step = 1/VOLUME_STEPS of the range, set in
# pi-amp-spotify), "set N" for mute/unmute, "playpause" on a long press.
# The hardware cap is separate: pi-amp-spotify pins the amp's Digital control at
# MAX_RAW, so 100% in Spotify (or on the knob) is the cap and never louder.
# Commands are ignored while no phone/computer is connected to "Pi Amp".
import os, socket, sys
from datetime import timedelta

CLK, DT, SW = 23, 24, 25   # GPIO numbers (header pins 16, 18, 22); swap CLK/DT if backwards
CONTROL = os.environ.get("PI_AMP_CONTROL_SOCKET", "/run/librespot/control")
VOLFILE = "/run/librespot/volume"   # current Spotify volume 0-65535, kept by pi-amp-onevent
CHIP = "/dev/gpiochip0"
PRESS_GAP_NS = 250_000_000  # ignore button bounces within 250 ms
LONG_PRESS_NS = 600_000_000 # held this long = play/pause instead of mute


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


def spotify_volume():
    try:
        with open(VOLFILE) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return None


def main():
    import gpiod
    from gpiod.line import Bias, Direction, Edge, Value

    sock = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)

    def send(cmd):
        try:
            sock.sendto(cmd.encode(), CONTROL)
        except OSError as e:          # librespot restarting, or not running
            print(f"control socket: {e}", flush=True)

    enc = gpiod.LineSettings(direction=Direction.INPUT, bias=Bias.PULL_UP,
                             edge_detection=Edge.BOTH)
    btn = gpiod.LineSettings(direction=Direction.INPUT, bias=Bias.PULL_UP,
                             edge_detection=Edge.BOTH,
                             debounce_period=timedelta(milliseconds=5))
    req = gpiod.request_lines(CHIP, consumer="pi-amp-knob",
                              config={(CLK, DT): enc, SW: btn})

    v = req.get_values([CLK, DT])
    level = {CLK: int(v[0] == Value.ACTIVE), DT: int(v[1] == Value.ACTIVE)}
    quad = Quadrature(level[CLK], level[DT])
    saved = None          # Spotify volume before mute, or None when not muted
    down_at = None        # timestamp of the current button press
    last_press = 0
    print(f"Knob ready, controlling Spotify volume via {CONTROL}", flush=True)

    while True:
        req.wait_edge_events()            # blocks in the kernel; no polling
        steps, short, long_ = 0, False, False
        for ev in req.read_edge_events():
            rising = ev.event_type == ev.Type.RISING_EDGE
            if ev.line_offset == SW:
                if not rising:            # pressed (pull-up: falls)
                    if ev.timestamp_ns - last_press > PRESS_GAP_NS:
                        down_at = last_press = ev.timestamp_ns
                elif down_at is not None:  # released
                    if ev.timestamp_ns - down_at >= LONG_PRESS_NS: long_ = True
                    else: short = True
                    down_at = None
            else:
                level[ev.line_offset] = int(rising)
                steps += quad.update(level[CLK], level[DT])

        if long_:
            send("playpause")
        if short:
            if saved is None:
                saved = spotify_volume(); send("set 0")
            else:
                send(f"set {saved or 19660}"); saved = None
        if steps:
            if saved is not None:         # turning the knob unmutes from the saved level
                send(f"set {saved}"); saved = None
            for _ in range(abs(steps)):
                send("up" if steps > 0 else "down")


if __name__ == "__main__":
    sys.exit(main())

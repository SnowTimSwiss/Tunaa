"""Plays strings into the microphone of a running Android emulator and checks
what Tunaa shows. This covers what the Dart tests cannot: MainActivity.kt.

Needs: an emulator started with "-grpc 8554", the release APK installed,
pip packages grpcio and protobuf, and the generated emulator_controller stubs
on PYTHONPATH.
"""

import html
import math
import re
import struct
import subprocess
import sys
import threading
import time

import emulator_controller_pb2 as pb
import emulator_controller_pb2_grpc as rpc
import grpc

RATE = 48000


def adb(*args):
    return subprocess.run(["adb", *args], capture_output=True, timeout=60).stdout


def shell(cmd):
    return adb("shell", cmd).decode(errors="replace")


def pluck(hz, seconds):
    n, out = int(seconds * RATE), []
    parts = [(k, math.sin(math.pi * k * 0.18) / k, 0.25 + 0.1 * k) for k in range(1, 13)]
    for i in range(n):
        t = i / RATE
        out.append(sum(a * math.exp(-d * t) * math.sin(2 * math.pi * k * hz * t) for k, a, d in parts))
    peak = max(map(abs, out))
    return b"".join(struct.pack("<h", int(v / peak * 14000)) for v in out)


class Room:
    """What the microphone hears: one endless stream, silent between notes."""

    STEP = RATE // 50 * 2

    def __init__(self):
        self.sound = b""
        threading.Thread(target=self._run, daemon=True).start()

    def _packets(self):
        fmt = pb.AudioFormat(samplingRate=RATE, channels=pb.AudioFormat.Mono, format=pb.AudioFormat.AUD_FMT_S16)
        start, n = time.time(), 0
        while True:
            chunk, self.sound = self.sound[: self.STEP], self.sound[self.STEP :]
            yield pb.AudioPacket(format=fmt, audio=chunk.ljust(self.STEP, b"\0"))
            n += 1
            time.sleep(max(0, start + n * 0.02 - time.time()))

    def _run(self):
        try:
            rpc.EmulatorControllerStub(grpc.insecure_channel("127.0.0.1:8554")).injectAudio(self._packets())
        except grpc.RpcError as e:
            print(f"::warning::injectAudio: {e.code()} {e.details()}")

    def play(self, hz):
        self.sound = pluck(hz, 9)

    def quiet(self):
        self.sound = b""
        time.sleep(3)


def screen():
    """Everything on screen that has a name: {text: centre}."""
    shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml")
    found = {}
    for node in re.findall(r"<node [^>]*>", shell("cat /sdcard/ui.xml")):
        box = [int(v) for v in re.findall(r"\d+", re.search(r'bounds="([^"]*)"', node)[1])]
        for key in ("text", "content-desc"):
            for line in html.unescape(re.search(rf' {key}="([^"]*)"', node)[1]).split("\n"):
                if line:
                    found.setdefault(line, ((box[0] + box[2]) // 2, (box[1] + box[3]) // 2))
    return found


def wait_for(pattern, seconds=40):
    end, seen = time.time() + seconds, {}
    while time.time() < end:
        seen = screen()
        if "Wait" in seen and any("responding" in t for t in seen):
            # The emulator itself is overloaded, not Tunaa.
            shell("input tap %d %d" % seen["Wait"])
            continue
        print(f"looking for /{pattern}/ in {list(seen)}", flush=True)
        for text, centre in seen.items():
            if re.search(pattern, text, re.I):
                return text, centre
    fail(f"never saw /{pattern}/, but: {list(seen)}")


def tap(pattern):
    text, (x, y) = wait_for(pattern)
    shell(f"input tap {x} {y}")
    return text


def fail(why):
    crash = adb("logcat", "-d", "-t", "300").decode(errors="replace")
    lines = [l for l in crash.splitlines() if re.search(r"FATAL|AndroidRuntime|flutter *:|tunaa.*xception", l)]
    print(f"::error::{why} | {' | '.join(lines[-6:])}")
    sys.exit(1)


def ok(what):
    print(f"::notice::{what}")


def recording():
    """True while Android itself says that Tunaa holds the microphone."""
    dump = shell("dumpsys audio").split("RecordActivityMonitor", 1)
    live = re.split(r"[Ee]vents? log", dump[-1], maxsplit=1)[0]
    return "app.tunaa" in live


def main():
    adb("logcat", "-c")
    started = shell("am start -W -n app.tunaa/.MainActivity")
    ok("cold start in the emulator: " + " ".join(re.findall(r"TotalTime: \d+", started)) + " ms")

    tap("allow microphone")
    tap(r"^(allow|while using the app)$")
    wait_for("pluck a string")
    if not recording():
        fail("microphone is not open")
    ok("permission granted, microphone open")

    room = Room()
    room.play(110 * 2 ** (-20 / 1200))
    wait_for("^tune up$")
    ok("A string 20 cents flat: 'Tune up'")
    room.quiet()

    room.play(146.83)
    wait_for("^in tune$")
    ok("D string in tune: 'In tune'")
    room.quiet()

    room.play(41.2)
    wait_for("bass detected")
    ok("bass E: smart switch to bass")
    room.quiet()

    tap("^string 3, a")
    tap("^play note$")
    time.sleep(1)
    if recording():
        fail("microphone still open while the reference tone plays")
    wait_for("^play note$")
    time.sleep(1)
    if not recording():
        fail("microphone did not come back after the reference tone")
    ok("reference tone played, microphone paused and came back")

    shell("input keyevent HOME")
    time.sleep(3)
    if recording():
        fail("microphone still open in the background")
    ok("microphone released in the background")

    shell("am start -n app.tunaa/.MainActivity")
    time.sleep(3)
    if not recording():
        fail("microphone did not come back in the foreground")
    if "FATAL" in adb("logcat", "-d").decode(errors="replace"):
        fail("something crashed")
    ok("back in the foreground, listening again, no crash")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Records the README's GIFs: runs each DemoRecordings test on a simulator while `simctl io recordVideo` films it,
then cuts each video from the moment the inbox is up and turns it into docs/media/<name>.gif.

Needs ffmpeg and a booted simulator. Build the tests first:
    xcodebuild build-for-testing -project Example/HostingRouterExample.xcodeproj -scheme HostingRouterExample \
        -destination "platform=iOS Simulator,id=$UDID"
then:
    scripts/record-demos.py $UDID [demo ...]
"""
import datetime as dt
import pathlib
import re
import signal
import subprocess
import sys
import tempfile
import time

DEMOS = {
    "testDemoPushPop": "push-pop",
    "testDemoSheetStack": "sheet-stack",
    "testDemoClearStack": "clear-stack",
    "testDemoLink": "links",
    "testDemoTabs": "tabs",
}
root = pathlib.Path(__file__).resolve().parent.parent
out = root / "docs" / "media"
udid = sys.argv[1]
names = sys.argv[2:] or list(DEMOS)
out.mkdir(parents=True, exist_ok=True)
work = pathlib.Path(tempfile.mkdtemp())

for test in names:
    video = work / f"{test}.mp4"
    test_run = subprocess.Popen(
        ["xcodebuild", "test-without-building", "-project", "Example/HostingRouterExample.xcodeproj",
         "-scheme", "HostingRouterExample", "-destination", f"platform=iOS Simulator,id={udid}",
         f"-only-testing:HostingRouterExampleUITests/DemoRecordings/{test}"],
        cwd=root, env={**__import__("os").environ, "TEST_RUNNER_DEMO": "1"},
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    # Start recording once the app is up: launching it resets the display, which ends a recording already running.
    lines = []
    for line in test_run.stdout:
        lines.append(line)
        if re.search(r"Waiting .*Inbox", line):
            break
    recorder = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--mask=ignored",
                                 "--force", str(video)], stderr=subprocess.PIPE, text=True)
    # recordVideo prints "Recording started" once frames flow.
    while "Recording started" not in (recorder.stderr.readline() or "Recording started"):
        pass
    started = time.time()
    lines += test_run.stdout.readlines()
    test_run.wait()
    log = "".join(lines)
    recorder.send_signal(signal.SIGINT)
    recorder.wait()
    if "TEST EXECUTE SUCCEEDED" not in log:
        sys.exit(f"{test} failed:\n{log[-3000:]}")

    # "t = 0.00s Start Test at 2026-12-11 10:22:33.123" and the time the inbox was found give where the demo begins.
    begin = dt.datetime.strptime(re.search(r"Start Test at (\S+ \S+)", log).group(1), "%Y-%m-%d %H:%M:%S.%f").timestamp()
    ready = float(re.findall(r"t = +([\d.]+)s +Waiting .*Inbox", log)[0])
    skip = max(0.0, begin + ready + 4.3 - started)

    gif = out / f"{DEMOS[test]}.gif"
    palette = work / "palette.png"
    scale = "fps=20,scale=300:-1:flags=lanczos"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{skip:.2f}", "-i", str(video),
                    "-vf", f"{scale},palettegen=stats_mode=diff", str(palette)], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{skip:.2f}", "-i", str(video), "-i", str(palette),
                    "-lavfi", f"{scale}[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle",
                    str(gif)], check=True)
    print(f"{gif.relative_to(root)}  {gif.stat().st_size // 1024} KB  (cut {skip:.1f}s)")

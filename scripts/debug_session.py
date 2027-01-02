#!/usr/bin/env python3
"""Collects data of a debug run on a device: log, memory, threads, open files.

collect  writes logcat.log, app.log and metrics.csv until the device is gone
report   prints errors grouped by text and the growth of the resources
"""

import csv
import re
import subprocess
import sys
import time
from collections import Counter
from collections.abc import Iterable
from pathlib import Path

INTERVAL = 5
APP_LOG = "files/logs/glibusta.log"
FIELDS = ("time", "pid", "pss_mb", "native_mb", "threads", "files", "cpu_ticks")
PROBLEM = re.compile(
    r"EXCEPTION CAUGHT|overflowed by|Unhandled Exception|FATAL EXCEPTION|Fatal signal|ANR in"
    r"|has died|Skipped \d+ frames|lowmemorykiller.*{package}"
    r"|^\[\S+\] (?:WARNING|SEVERE|SHOUT) "
)


def adb(serial: str, *args: str) -> str:
    done = subprocess.run(
        ["adb", "-s", serial, *args], capture_output=True, text=True, errors="replace"
    )
    return done.stdout.strip() if done.returncode == 0 else ""


def sample(serial: str, package: str) -> tuple | None:
    pid = adb(serial, "shell", "pidof", package).split(" ")[0]
    if not pid:
        return None
    memory = adb(serial, "shell", "dumpsys", "meminfo", package)
    total = re.search(r"TOTAL(?: PSS:)?\s+(\d+)", memory)
    native = re.search(r"Native Heap\s+(\d+)", memory)
    # The command name is in brackets and may hold spaces, so count after it.
    stat = adb(serial, "shell", "cat", f"/proc/{pid}/stat").rpartition(")")[2].split()
    if not total or not native or len(stat) < 18:
        return None
    files = adb(serial, "shell", "run-as", package, "ls", f"/proc/{pid}/fd")
    return (
        time.strftime("%H:%M:%S"),
        pid,
        int(total[1]) // 1024,
        int(native[1]) // 1024,
        int(stat[17]),
        len(files.splitlines()),
        int(stat[11]) + int(stat[12]),
    )


def collect(folder: Path, serial: str, package: str) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    if adb(serial, "get-state") != "device":
        sys.exit(f"{serial} is not connected")
    shell = ["adb", "-s", serial]
    with (
        (folder / "logcat.log").open("wb") as log,
        (folder / "app.log").open("wb") as app_log,
        (folder / "metrics.csv").open("w") as table,
    ):
        streams = [
            subprocess.Popen([*shell, "logcat", "-v", "time"], stdout=log),
            # The log of the app itself does not reach logcat. Android 11 knows neither
            # "-n 0" nor "-F". shortcut: lost after a rotation of the log, start again then.
            subprocess.Popen(
                [*shell, "shell", "run-as", package, "tail", "-n", "1", "-f", APP_LOG],
                stdout=app_log,
                stderr=subprocess.DEVNULL,
            ),
        ]
        rows = csv.writer(table)
        rows.writerow(FIELDS)
        try:
            while adb(serial, "get-state") == "device":
                row = sample(serial, package)
                if row:
                    rows.writerow(row)
                    table.flush()
                time.sleep(INTERVAL)
        except KeyboardInterrupt:
            pass
        finally:
            for stream in streams:
                stream.terminate()


def problems(lines: Iterable[str], package: str) -> Counter:
    """Counts the lines with a problem; numbers are dropped to group repeats."""
    pattern = re.compile(PROBLEM.pattern.replace("{package}", re.escape(package)))
    found = Counter()
    for line in lines:
        if pattern.search(line):
            text = re.sub(r"^(?:\[\S+\]|\S+ \S+) ", "", line.strip())
            found[re.sub(r"\d+(?:\.\d+)?", "#", text)[:180]] += 1
    return found


def report(folder: Path, package: str) -> None:
    with (folder / "metrics.csv").open() as table:
        rows = list(csv.DictReader(table))
    # A restart gives a new process, its numbers cannot be compared with the old one.
    for pid in dict.fromkeys(row["pid"] for row in rows):
        own = [row for row in rows if row["pid"] == pid]
        print(f"process {pid}: {own[0]['time']}-{own[-1]['time']}, {len(own)} samples")
        for field in FIELDS[2:6]:
            values = [int(row[field]) for row in own]
            print(f"  {field:<10} first {values[0]:>5}  max {max(values):>5}  last {values[-1]:>5}")
    found = Counter()
    for name in ("logcat.log", "app.log"):
        with (folder / name).open(errors="replace") as log:
            found += problems(log, package)
    print(f"problems: {sum(found.values())}")
    for text, count in found.most_common(25):
        print(f"  {count:>4} x {text}")


def self_check() -> None:
    found = problems(
        [
            "01-02 10:00:00.1 I/flutter ( 12): A RenderFlex overflowed by 148 pixels",
            "01-02 10:00:09.7 I/flutter ( 12): A RenderFlex overflowed by 6.5 pixels",
            "01-02 10:00:10.0 I/flutter ( 12): page opened",
            "[2027-01-02T10:00:11.1] SEVERE   Db: failed for book 7",
            "[2027-01-02T10:00:12.1] INFO     Db: opened",
        ],
        "org.example.app",
    )
    assert list(found.values()) == [2, 1], found


if __name__ == "__main__":
    self_check()
    if len(sys.argv) == 5 and sys.argv[1] == "collect":
        collect(Path(sys.argv[2]), sys.argv[3], sys.argv[4])
    elif len(sys.argv) == 4 and sys.argv[1] == "report":
        report(Path(sys.argv[2]), sys.argv[3])
    else:
        sys.exit("usage: debug_session.py collect FOLDER SERIAL PACKAGE | report FOLDER PACKAGE")

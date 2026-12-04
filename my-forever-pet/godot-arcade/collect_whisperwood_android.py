"""ADB-assisted Android benchmark capture; no root, no logcat clearing.

Run capture once per laboratory window, then export the session's benchmark log.
The user launches the corresponding in-game laboratory button after the prompt.
"""
import argparse
import hashlib
import json
import os
import re
import shlex
import subprocess
import tempfile
import time
import uuid
from pathlib import Path

from compare_whisperwood_bench import ABLATIONS, MARKER, compare_ablation, require, validate

PACKAGE = "org.myforeverpet.godot.v29"
# Three rounds, rotating order to reduce systematic order bias.
# Full rendering brackets the entire session, with a midpoint reference.
PLAN = ("full", "wildlife", "air", "water_fx", "sun_shadows", "botanical_detail",
        "water_fx", "sun_shadows", "botanical_detail", "full", "wildlife", "air",
        "botanical_detail", "sun_shadows", "water_fx", "air", "wildlife", "full")


def completed_prefix(manifest):
    runs = sorted(manifest["runs"].values(), key=lambda run: run["start_epoch"])
    groups = tuple(run["benchmark"]["ablation"] for run in runs)
    require(len(groups) <= len(PLAN) and groups == PLAN[:len(groups)],
            "existing session does not match the ordered benchmark plan")
    return len(groups)


def thermal_trace_valid(samples, expected):
    return bool(samples) and expected in (0, 1) and all(
        sample["status"] == expected for sample in samples)


def poll_window(serial, pid, before, timeout, interval, initial):
    require(0 < interval <= timeout, "invalid polling interval")
    deadline = time.monotonic() + timeout
    trace = []
    while time.monotonic() < deadline:
        require(process_id(serial) == pid, "game process changed")
        status = thermal_status(shell(serial, "dumpsys", "thermalservice"))
        trace.append({"epoch": device_epoch(serial), "status": status})
        require(thermal_trace_valid(trace[-1:], initial), "thermal state changed; retry after cooldown")
        after = log_rows(serial, pid)
        fresh = set(after) - set(before)
        if fresh:
            require(len(fresh) == 1, "multiple new benchmarks")
            return after, trace
        time.sleep(min(interval, max(0, deadline - time.monotonic())))
    raise ValueError("benchmark timed out; no window recorded")


def adb(serial, *args):
    return subprocess.run(["adb", "-s", serial, *args], check=True,
                          capture_output=True, text=True, encoding="utf-8",
                          errors="replace", timeout=60).stdout


def shell(serial, *args):
    return adb(serial, "shell", shlex.join(args))


def installed_digest(serial):
    paths = [line[8:].strip() for line in shell(serial, "pm", "path", PACKAGE).splitlines()
             if line.startswith("package:")]
    require(len(paths) == 1 and paths[0].endswith("/base.apk"),
            "expected a single installed base APK; split packages not supported")
    digest = shell(serial, "sha256sum", paths[0]).split()
    require(bool(digest) and re.fullmatch(r"[0-9a-f]{64}", digest[0]) is not None,
            "could not hash installed APK")
    return digest[0]


def thermal_status(raw):
    matches = re.findall(r"(?im)^\s*Thermal Status:\s*([0-6])\s*$", raw)
    require(len(matches) == 1, "Android thermal status unavailable or ambiguous")
    return int(matches[0])


def power_state(raw):
    flags = re.findall(r"(?im)^\s*(AC|USB|Wireless|Dock) powered:\s*(true|false)\s*$", raw)
    found = dict((key.lower(), value) for key, value in flags)
    require(len(found) == len(flags) and {"ac", "usb", "wireless"} <= set(found),
            "Android power state unavailable or ambiguous")
    return "charging" if "true" in found.values() else "battery"


def memory_kib(raw):
    pss = re.search(r"\bTOTAL PSS:\s*(\d+)", raw)
    rss = re.search(r"\bTOTAL RSS:\s*(\d+)", raw)
    if not pss:
        pss = re.search(r"(?m)^\s*TOTAL\s+(\d+)\s+", raw)
    require(pss is not None, "process PSS unavailable")
    return {"pss_kib": int(pss.group(1)), "rss_kib": int(rss.group(1)) if rss else None}


def device_epoch(serial):
    raw = shell(serial, "date", "+%s.%N").strip()
    require(re.fullmatch(r"\d+\.\d{9}", raw) is not None, "device nanosecond clock unavailable")
    return float(raw)


def process_id(serial):
    ids = shell(serial, "pidof", PACKAGE).split()
    require(len(ids) == 1 and ids[0].isdigit(), "launch the game; expected one process")
    return ids[0]


def snapshot(serial, pid):
    return {"thermal": thermal_status(shell(serial, "dumpsys", "thermalservice")),
            "power": power_state(shell(serial, "dumpsys", "battery")),
            "memory": memory_kib(shell(serial, "dumpsys", "meminfo", pid))}


def benchmark_rows(raw):
    rows = {}
    for line in raw.splitlines():
        if MARKER not in line:
            continue
        row, _ = json.JSONDecoder().raw_decode(line.split(MARKER, 1)[1].lstrip())
        run_id = row["run_id"]
        require(isinstance(run_id, str) and bool(run_id), "invalid run ID")
        require(run_id not in rows, "duplicate benchmark output")
        rows[run_id] = row
    return rows


def log_rows(serial, pid):
    return benchmark_rows(adb(serial, "logcat", "-d", "--pid=" + pid))


def select_window(before, after, group, start, end):
    candidates = [row for key, row in after.items() if key not in before]
    require(len(candidates) == 1, "expected exactly one new benchmark; retry window")
    row = candidates[0]
    require(validate(row) == 0 and row["scenario"] == "woods_stationary_v1"
            and row.get("ablation") == group, "wrong benchmark scenario or group")
    epoch, ticks = row["run_id"].rsplit("-", 1)
    require(ticks.isdecimal() and start <= float(epoch) <= end,
            "benchmark timestamp outside capture window")
    return row


def atomic_write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     delete=False) as stream:
        temp = Path(stream.name)
        try:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        except BaseException:
            temp.unlink(missing_ok=True)
            raise
    try:
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def capture(args):
    path = args.session
    # Exclusive lock prevents two collectors from modifying one session.
    path.parent.mkdir(parents=True, exist_ok=True)
    lock = path.with_name(path.name + ".lock")
    with lock.open("x"):
        pass
    try:
        serial = args.serial
        digest = installed_digest(serial)
        if args.apk:
            with args.apk.open("rb") as stream:
                actual = hashlib.file_digest(stream, "sha256").hexdigest()
            require(actual == digest, "provided APK differs from installed APK")
        manifest = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {
            "schema": 1, "session_id": uuid.uuid4().hex, "build_sha256": digest,
            "device_serial_sha256": hashlib.sha256(serial.encode()).hexdigest(), "runs": {}}
        require(manifest["build_sha256"] == digest, "APK changed; start a new session")
        require(manifest["device_serial_sha256"] == hashlib.sha256(serial.encode()).hexdigest(),
                "device changed; start a new session")
        if getattr(args, "ordered", False):
            index = completed_prefix(manifest)
            require(index < len(PLAN) and PLAN[index] == args.group, "unexpected next benchmark group")
        pid = process_id(serial)
        input("Keep the game on its lab menu. Press Enter to arm capture: ")
        before = log_rows(serial, pid)
        first = snapshot(serial, pid)
        start = device_epoch(serial)
        require(all(run["end_epoch"] <= start for run in manifest["runs"].values()),
                "capture overlaps previous run or device clock changed")
        if getattr(args, "ordered", False):
            require(first["thermal"] in (0, 1), "device too warm; cool down before capture")
            previous = list(manifest["runs"].values())
            require(all(run["thermal_start"] == first["thermal"] and
                        run["thermal_end"] == first["thermal"] and run["power_state"] == first["power"]
                        for run in previous), "session thermal or power conditions changed")
        print("Launch exactly one stationary Ultra benchmark:", args.group, flush=True)
        trace = []
        if getattr(args, "ordered", False):
            after, trace = poll_window(serial, pid, before, args.timeout, args.interval, first["thermal"])
        else:
            input("After the benchmark completes, press Enter: ")
            after = log_rows(serial, pid)
        end = device_epoch(serial)
        last = snapshot(serial, pid)
        require(process_id(serial) == pid, "game process changed during capture")
        require(installed_digest(serial) == digest, "APK changed during capture")
        require(first["power"] == last["power"], "power state changed between snapshots")
        if getattr(args, "ordered", False):
            require(last["thermal"] == first["thermal"], "thermal state changed at end")
        row = select_window(before, after, args.group, start, end)
        key = row["run_id"]
        require(key not in manifest["runs"], "run already recorded")
        manifest["runs"][key] = {"session_id": manifest["session_id"], "build_sha256": digest,
            "start_epoch": start, "end_epoch": end, "thermal_start": first["thermal"],
            "thermal_end": last["thermal"], "power_state": first["power"],
            "memory_start": first["memory"], "memory_end": last["memory"], "benchmark": row,
            "thermal_samples": trace, "thermal_poll_interval_seconds": args.interval if trace else None}
        atomic_write(path, json.dumps(manifest, indent=2, allow_nan=False) + "\n")
        print("Recorded", key, "thermal", first["thermal"], "->", last["thermal"],
              "PSS KiB", first["memory"]["pss_kib"], "->", last["memory"]["pss_kib"])
    finally:
        lock.unlink(missing_ok=True)


def export_log(args):
    require(args.session.resolve() != args.log.resolve(), "log and manifest must be different files")
    manifest = json.loads(args.session.read_text(encoding="utf-8"))
    runs = sorted(manifest["runs"].values(), key=lambda run: run["start_epoch"])
    require(bool(runs), "session is empty")
    atomic_write(args.log, "".join(MARKER + json.dumps(run["benchmark"], allow_nan=False) + "\n"
                                   for run in runs))


def orchestrate(args):
    outputs = [args.session.resolve(), args.log.resolve(), args.report.resolve()]
    require(len(set(outputs)) == 3, "session, log and report must be different files")
    require(1 <= args.interval <= 30 and args.timeout >= args.interval, "invalid polling configuration")
    while True:
        manifest = json.loads(args.session.read_text(encoding="utf-8")) if args.session.exists() else {"runs": {}}
        index = completed_prefix(manifest)
        # Do not mix legacy manually captured runs with monitored runs.
        require(all(thermal_trace_valid(run.get("thermal_samples", []), run["thermal_start"])
                    for run in manifest["runs"].values()), "session contains unmonitored or unstable runs")
        if index == len(PLAN):
            break
        args.group = PLAN[index]
        args.ordered = True
        print(f"Window {index + 1}/{len(PLAN)}: {args.group}", flush=True)
        capture(args)
    require(installed_digest(args.serial) == manifest["build_sha256"], "installed APK changed")
    require(manifest["device_serial_sha256"] == hashlib.sha256(args.serial.encode()).hexdigest(),
            "session belongs to another device")
    export_log(args)
    rows = [run["benchmark"] for run in manifest["runs"].values()]
    report = compare_ablation(rows, manifest=manifest)
    report["capture_method"] = "periodic ADB thermal polling; may perturb performance"
    atomic_write(args.report, json.dumps(report, indent=2, allow_nan=False) + "\n")
    print("Complete:", args.report)


def self_test():
    assert thermal_status("header\n Thermal Status: 1\n") == 1
    assert power_state("AC powered: false\nUSB powered: true\nWireless powered: false") == "charging"
    assert power_state("AC powered: false\nUSB powered: false\nWireless powered: false") == "battery"
    assert memory_kib(" TOTAL PSS: 123 TOTAL RSS: 456") == {"pss_kib": 123, "rss_kib": 456}
    assert memory_kib(" TOTAL 789 1 2") == {"pss_kib": 789, "rss_kib": None}
    assert benchmark_rows("noise\n" + MARKER + '{"run_id":"a"}') == {"a": {"run_id": "a"}}
    for fn, raw in ((thermal_status, "Thermal Status: 7"), (power_state, "USB powered: false"),
                    (memory_kib, "no process"), (benchmark_rows, MARKER + '{"run_id":"a"}\n' + MARKER + '{"run_id":"a"}')):
        try:
            fn(raw)
        except ValueError:
            pass
        else:
            raise AssertionError("invalid input accepted")
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "evidence.json"
        atomic_write(path, '{"ok":true}')
        assert json.loads(path.read_text()) == {"ok": True}
    assert len(PLAN) == 18 and PLAN[0] == PLAN[-1] == PLAN[9] == "full"
    assert all(PLAN.count(group) == 3 for group in ABLATIONS)
    assert completed_prefix({"runs": {}}) == 0
    partial = {"runs": {str(i): {"start_epoch": i, "benchmark": {"ablation": group}}
                        for i, group in enumerate(PLAN[:5])}}
    assert completed_prefix(partial) == 5
    partial["runs"]["4"]["benchmark"]["ablation"] = "full"
    try:
        completed_prefix(partial)
    except ValueError:
        pass
    else:
        raise AssertionError("accepted incorrect capture order")
    assert thermal_trace_valid([{"status": 1}, {"status": 1}], 1)
    assert not thermal_trace_valid([{"status": 1}, {"status": 2}], 1)
    assert not thermal_trace_valid([], 0)
    print("KINDRIA_ANDROID_EVIDENCE_SELFTEST PASS synthetic_only=true")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    cap = sub.add_parser("capture")
    cap.add_argument("--serial", required=True)
    cap.add_argument("--session", type=Path, required=True)
    cap.add_argument("--group", choices=ABLATIONS, required=True)
    cap.add_argument("--apk", type=Path, help="optional original APK to verify against installed hash")
    exp = sub.add_parser("export")
    exp.add_argument("--session", type=Path, required=True)
    exp.add_argument("--log", type=Path, required=True)
    auto = sub.add_parser("orchestrate", help="resume the ordered 18-window capture")
    auto.add_argument("--serial", required=True)
    auto.add_argument("--session", type=Path, required=True)
    auto.add_argument("--apk", type=Path)
    auto.add_argument("--log", type=Path, required=True)
    auto.add_argument("--report", type=Path, required=True)
    auto.add_argument("--timeout", type=float, default=180)
    auto.add_argument("--interval", type=float, default=5)
    sub.add_parser("self-test")
    args = parser.parse_args()
    try:
        if args.command == "capture":
            capture(args)
        elif args.command == "export":
            export_log(args)
        elif args.command == "orchestrate":
            orchestrate(args)
        else:
            self_test()
    except (ValueError, KeyError, OSError, subprocess.SubprocessError, EOFError) as exc:
        parser.exit(1, "capture rejected: " + str(exc) + "\n")


if __name__ == "__main__":
    main()

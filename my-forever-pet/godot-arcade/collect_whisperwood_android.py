"""ADB-assisted Android benchmark capture; no root, no logcat clearing.

Run capture once per laboratory window, then export the session's benchmark log.
The user launches the corresponding in-game laboratory button after the prompt.
"""
import argparse
import hashlib
import json
import math
import statistics
import os
import queue
import re
import shlex
import subprocess
import tempfile
import threading
import time
import uuid
from pathlib import Path

from compare_whisperwood_bench import ABLATIONS, MARKER, MATCH, compare_ablation, require, validate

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


POLL_POLICY = "stream_logcat_batched_thermal_v2"
ZERO_POLICY = "stream_logcat_endpoint_only_v1"
CONTROL_PLAN = (ZERO_POLICY, POLL_POLICY, POLL_POLICY, ZERO_POLICY,
                POLL_POLICY, ZERO_POLICY, ZERO_POLICY, POLL_POLICY,
                ZERO_POLICY, POLL_POLICY, POLL_POLICY, ZERO_POLICY)
POLL_SEPARATOR = "__KINDRIA_POLL_SEPARATOR__"


def parse_poll_snapshot(raw, pid):
    fields = raw.split(POLL_SEPARATOR)
    require(len(fields) == 3, "invalid batched ADB response")
    require(fields[0].strip() == pid, "game process changed")
    stamp = fields[2].strip()
    require(re.fullmatch(r"\d+\.\d{9}", stamp) is not None, "invalid device clock")
    return {"epoch": float(stamp), "status": thermal_status(fields[1])}


def poll_snapshot(serial, pid):
    # Constant shell command; package and delimiter are not supplied by the user.
    sep = shlex.quote(POLL_SEPARATOR)
    command = (f"pidof {shlex.quote(PACKAGE)} && printf '\\n%s\\n' {sep} && "
               f"dumpsys thermalservice && printf '\\n%s\\n' {sep} && date +%s.%N")
    start = time.monotonic()
    sample = parse_poll_snapshot(adb(serial, "shell", command), pid)
    sample["adb_roundtrip_ms"] = (time.monotonic() - start) * 1000
    return sample


def poll_window(serial, pid, before, timeout, interval, initial, group, polling=True):
    require(0 < interval <= timeout, "invalid polling interval")
    # One persistent reader replaces repeated logcat ring-buffer dumps.
    process = subprocess.Popen(
        ["adb", "-s", serial, "logcat", "--pid=" + pid, "-T", "1"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
        encoding="utf-8", errors="replace", bufsize=1)
    events = queue.Queue()

    def reader():
        try:
            for line in process.stdout:
                if MARKER in line:
                    events.put(line)
        finally:
            events.put(None)

    worker = threading.Thread(target=reader, daemon=True)
    worker.start()
    try:
        print("Launch exactly one stationary Ultra benchmark:", group, flush=True)
        deadline = time.monotonic() + timeout
        trace = []
        next_poll = time.monotonic() if polling else deadline
        while time.monotonic() < deadline:
            now = time.monotonic()
            if polling and now >= next_poll:
                sample = poll_snapshot(serial, pid)
                require(thermal_trace_valid([sample], initial), "thermal state changed; retry after cooldown")
                require(not trace or sample["epoch"] >= trace[-1]["epoch"], "device clock moved backwards")
                trace.append(sample)
                next_poll = time.monotonic() + interval
            try:
                event = events.get(timeout=max(0, min(next_poll, deadline) - time.monotonic()))
            except queue.Empty:
                continue
            require(event is not None, "ADB log stream interrupted")
            fresh = benchmark_rows(event)
            fresh = {key: row for key, row in fresh.items() if key not in before}
            if fresh:
                return fresh, trace
        raise ValueError("benchmark timed out; no window recorded")
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        worker.join(timeout=3)
        process.stdout.close()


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
        control = getattr(args, "control", False)
        policy = getattr(args, "policy", POLL_POLICY)
        ordered = getattr(args, "ordered", False)
        if control:
            require(manifest.get("purpose", "instrumentation_control") == "instrumentation_control" and
                    (not manifest["runs"] or manifest.get("purpose") == "instrumentation_control"),
                    "control requires a separate session")
            manifest["purpose"] = "instrumentation_control"
            index = control_prefix(manifest, args.interval)
            require(index < len(CONTROL_PLAN) and CONTROL_PLAN[index] == policy and args.group == "full",
                    "unexpected control window")
        else:
            require(manifest.get("purpose", "ablation") == "ablation", "cannot mix control and ablation sessions")
            manifest["purpose"] = "ablation"
        if ordered:
            index = completed_prefix(manifest)
            require(index < len(PLAN) and PLAN[index] == args.group, "unexpected next benchmark group")
        pid = process_id(serial)
        input("Keep the game on its lab menu. Press Enter to arm capture: ")
        before = log_rows(serial, pid)
        first = snapshot(serial, pid)
        start = device_epoch(serial)
        require(all(run["end_epoch"] <= start for run in manifest["runs"].values()),
                "capture overlaps previous run or device clock changed")
        if ordered or control:
            require(first["thermal"] in (0, 1), "device too warm; cool down before capture")
            previous = list(manifest["runs"].values())
            require(all(run["thermal_start"] == first["thermal"] and
                        run["thermal_end"] == first["thermal"] and run["power_state"] == first["power"]
                        for run in previous), "session thermal or power conditions changed")
        trace = []
        if ordered or control:
            after, trace = poll_window(serial, pid, before, args.timeout, args.interval,
                                       first["thermal"], args.group, polling=policy == POLL_POLICY)
        else:
            print("Launch exactly one stationary Ultra benchmark:", args.group, flush=True)
            input("After the benchmark completes, press Enter: ")
            after = log_rows(serial, pid)
        end = device_epoch(serial)
        last = snapshot(serial, pid)
        require(process_id(serial) == pid, "game process changed during capture")
        require(installed_digest(serial) == digest, "APK changed during capture")
        require(first["power"] == last["power"], "power state changed between snapshots")
        if ordered or control:
            require(last["thermal"] == first["thermal"], "thermal state changed at end")
        if ordered or control:
            # Reconcile the streaming result with one post-window dump. Never
            # accept lost or duplicated evidence, even if the reader saw a row.
            final_rows = log_rows(serial, pid)
            require(set(final_rows) - set(before) == set(after), "stream and final log disagree")
            require(all(final_rows[key] == row for key, row in after.items()), "stream payload changed")
            after = final_rows
        row = select_window(before, after, args.group, start, end)
        key = row["run_id"]
        require(key not in manifest["runs"], "run already recorded")
        manifest["runs"][key] = {"session_id": manifest["session_id"], "build_sha256": digest,
            "start_epoch": start, "end_epoch": end, "thermal_start": first["thermal"],
            "thermal_end": last["thermal"], "power_state": first["power"],
            "memory_start": first["memory"], "memory_end": last["memory"], "benchmark": row,
            "thermal_samples": trace, "thermal_poll_interval_seconds": args.interval if trace else None,
            "poll_policy": policy if ordered or control else "manual",
            "poll_roundtrip_total_ms": sum(sample["adb_roundtrip_ms"] for sample in trace)}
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
        require(manifest.get("purpose", "ablation") == "ablation", "control session cannot certify ablations")
        index = completed_prefix(manifest)
        # Do not mix legacy manually captured runs with monitored runs.
        require(all(thermal_trace_valid(run.get("thermal_samples", []), run["thermal_start"])
                    for run in manifest["runs"].values()), "session contains unmonitored or unstable runs")
        require(all(run.get("poll_policy") == POLL_POLICY and
                    run.get("thermal_poll_interval_seconds") == args.interval
                    for run in manifest["runs"].values()), "session uses different instrumentation; start a new session")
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
    report["capture_method"] = POLL_POLICY
    report["instrumentation"] = {
        "poll_interval_seconds": args.interval,
        "poll_samples": sum(len(run["thermal_samples"]) for run in manifest["runs"].values()),
        "adb_roundtrip_total_ms": sum(run["poll_roundtrip_total_ms"] for run in manifest["runs"].values()),
        "limitations": "Host roundtrip time is not device CPU or GPU overhead; periodic polling may perturb frames."}
    atomic_write(args.report, json.dumps(report, indent=2, allow_nan=False) + "\n")
    print("Complete:", args.report)


def control_prefix(manifest, interval):
    runs = sorted(manifest["runs"].values(), key=lambda run: run["start_epoch"])
    require(not runs or manifest.get("purpose") == "instrumentation_control", "not a control session")
    require(tuple(run["poll_policy"] for run in runs) == CONTROL_PLAN[:len(runs)],
            "control order mismatch")
    require(all(run["benchmark"]["ablation"] == "full" and
                (run["thermal_poll_interval_seconds"] == interval and
                 thermal_trace_valid(run["thermal_samples"], run["thermal_start"])
                 if run["poll_policy"] == POLL_POLICY else
                 run["thermal_poll_interval_seconds"] is None and not run["thermal_samples"])
                for run in runs), "mixed control instrumentation")
    return len(runs)


def control_report(manifest, interval):
    require(control_prefix(manifest, interval) == len(CONTROL_PLAN), "control session incomplete")
    runs = sorted(manifest["runs"].values(), key=lambda run: run["start_epoch"])
    base = runs[0]["benchmark"]
    thermal = set()
    power = set()
    seen = set()
    for run in runs:
        row = run["benchmark"]
        require(validate(row) == 0 and row["scenario"] == "woods_stationary_v1" and
                row.get("ablation") == "full" and row["sun_shadows_enabled"] is True and
                row["ablation_hidden_nodes"] == [], "control requires complete Ultra rendering")
        require(all(row[k] == base[k] for k in MATCH + ("width", "height", "msaa")), "control conditions differ")
        require(run["session_id"] == manifest["session_id"] and run["build_sha256"] == manifest["build_sha256"],
                "mixed control session or build")
        require(row["run_id"] not in seen, "duplicate control window")
        seen.add(row["run_id"])
        start, end = run["start_epoch"], run["end_epoch"]
        epoch, ticks = row["run_id"].rsplit("-", 1)
        require(ticks.isdecimal() and 0 < start <= float(epoch) <= end and start < end, "invalid control timing")
        thermal.update((run["thermal_start"], run["thermal_end"]))
        power.add(run["power_state"])
    require(all(a["end_epoch"] <= b["start_epoch"] for a, b in zip(runs, runs[1:])), "overlapping control windows")
    require(len(thermal) == 1 and thermal <= {0, 1} and len(power) == 1, "unstable control endpoints")
    pairs = []
    for i in range(0, len(runs), 2):
        pair = {run["poll_policy"]: run["benchmark"]["frame_intervals"]["p95_usec"] for run in runs[i:i+2]}
        zero, monitored = pair[ZERO_POLICY], pair[POLL_POLICY]
        require(zero > 0 and monitored > 0, "invalid control p95")
        pairs.append({"pair": i//2+1, "endpoint_only_p95_usec": zero, "monitored_p95_usec": monitored,
                      "delta_usec": monitored-zero, "delta_pct": 100*(monitored-zero)/zero})
    delta = [p["delta_pct"] for p in pairs]
    return {"purpose": "instrumentation_control", "session_id": manifest["session_id"],
            "pairs": pairs, "median_delta_pct": statistics.median(delta),
            "min_delta_pct": min(delta), "max_delta_pct": max(delta),
            "poll_interval_seconds": interval,
            "limitations": "Descriptive paired differences only. Both modes stream Logcat; endpoint-only mode has no periodic ADB queries or thermal samples. Transient thermal changes may be missed. Not GPU time or total instrumentation overhead."}


def control_orchestrate(args):
    require(args.session.resolve() != args.report.resolve(), "session and report must differ")
    require(math.isfinite(args.interval) and math.isfinite(args.timeout) and
            1 <= args.interval <= 30 and args.timeout >= args.interval, "invalid control timing")
    args.control = True
    args.group = "full"
    while True:
        manifest = json.loads(args.session.read_text(encoding="utf-8")) if args.session.exists() else {"runs": {}}
        index = control_prefix(manifest, args.interval)
        if index == len(CONTROL_PLAN):
            break
        args.policy = CONTROL_PLAN[index]
        print(f"Control {index+1}/{len(CONTROL_PLAN)}: {args.policy}", flush=True)
        capture(args)
    require(installed_digest(args.serial) == manifest["build_sha256"], "installed APK changed")
    require(manifest["device_serial_sha256"] == hashlib.sha256(args.serial.encode()).hexdigest(),
            "session belongs to another device")
    atomic_write(args.report, json.dumps(control_report(manifest, args.interval), indent=2, allow_nan=False) + "\n")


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
    raw = "42\n" + POLL_SEPARATOR + "\n Thermal Status: 1\n" + POLL_SEPARATOR + "\n1800000000.123456789\n"
    sample = parse_poll_snapshot(raw, "42")
    assert sample["status"] == 1 and abs(sample["epoch"] - 1800000000.123456789) < .001
    for malformed, expected in ((raw, "43"), (raw.replace("123456789", "N"), "42"), ("bad", "42")):
        try:
            parse_poll_snapshot(malformed, expected)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted invalid batched snapshot")
    assert len(CONTROL_PLAN) == 12 and CONTROL_PLAN.count(ZERO_POLICY) == CONTROL_PLAN.count(POLL_POLICY) == 6
    assert all(set(CONTROL_PLAN[i:i+2]) == {ZERO_POLICY, POLL_POLICY} for i in range(0, 12, 2))
    assert sum(CONTROL_PLAN[i] == ZERO_POLICY for i in range(0, 12, 2)) == 3
    assert control_prefix({"runs": {}}, 5) == 0
    example = {"purpose": "instrumentation_control", "runs": {"a": {"start_epoch": 1,
               "poll_policy": ZERO_POLICY, "benchmark": {"ablation": "full"},
               "thermal_poll_interval_seconds": None, "thermal_samples": []}}}
    assert control_prefix(example, 5) == 1
    example["runs"]["a"]["thermal_samples"] = [{"status": 0}]
    try:
        control_prefix(example, 5)
    except ValueError:
        pass
    else:
        raise AssertionError("accepted polling in endpoint-only control")
    # Exercise paired reporting with valid synthetic benchmark rows.
    from compare_whisperwood_bench import PHASES, BATCHES
    stats = {"samples": 600, "p50_usec": 8000, "p95_usec": 10000,
             "p99_usec": 14000, "max_usec": 18000, "mean_usec": 10000}
    manifest = {"purpose": "instrumentation_control", "session_id": "synthetic",
                "build_sha256": "a"*64, "runs": {}}
    for i, policy in enumerate(CONTROL_PLAN):
        epoch = 1800000000 + 20*i
        key = f"{epoch}-1"
        row = dict.fromkeys(MATCH, "same")
        row.update(schema=2, fixed_adaptive_tier=0, scenario="woods_stationary_v1",
                   seed=440514, floor=1, daylight_hour=12, width=1000, height=2000,
                   camera_travel=0, mean_fps=100, msaa=2, run_id=key,
                   ablation="full", ablation_hidden_nodes=[], sun_shadows_enabled=True,
                   frame_intervals={**stats, "p95_usec": 10200 if policy == POLL_POLICY else 10000},
                   exterior_cpu_submission=stats,
                   exterior_cpu_phases={p: {k: v if k == "samples" else v/5
                                             for k,v in stats.items()} for p in PHASES},
                   living_batches_end={n: {"allocated": 10, "submitted": 5} for n in BATCHES})
        manifest["runs"][key] = {"session_id": "synthetic", "build_sha256": "a"*64,
            "start_epoch": epoch-10, "end_epoch": epoch+1, "thermal_start": 0, "thermal_end": 0,
            "power_state": "battery", "benchmark": row, "poll_policy": policy,
            "thermal_poll_interval_seconds": 5 if policy == POLL_POLICY else None,
            "thermal_samples": [{"status": 0}] if policy == POLL_POLICY else []}
    report = control_report(manifest, 5)
    assert len(report["pairs"]) == 6 and report["median_delta_pct"] == 2
    assert report["min_delta_pct"] == report["max_delta_pct"] == 2
    manifest["runs"][key]["thermal_end"] = 2
    try:
        control_report(manifest, 5)
    except ValueError:
        pass
    else:
        raise AssertionError("accepted unstable control endpoints")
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
    control = sub.add_parser("instrumentation-control", help="run a separate paired 12-window control")
    control.add_argument("--serial", required=True)
    control.add_argument("--session", type=Path, required=True)
    control.add_argument("--apk", type=Path)
    control.add_argument("--report", type=Path, required=True)
    control.add_argument("--timeout", type=float, default=180)
    control.add_argument("--interval", type=float, default=5)
    sub.add_parser("self-test")
    args = parser.parse_args()
    try:
        if args.command == "capture":
            capture(args)
        elif args.command == "export":
            export_log(args)
        elif args.command == "orchestrate":
            orchestrate(args)
        elif args.command == "instrumentation-control":
            control_orchestrate(args)
        else:
            self_test()
    except (ValueError, KeyError, OSError, subprocess.SubprocessError, EOFError) as exc:
        parser.exit(1, "capture rejected: " + str(exc) + "\n")


if __name__ == "__main__":
    main()

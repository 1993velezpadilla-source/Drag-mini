"""Compare A44.51 benchmark logs; never infer GPU timings from frame intervals."""
import argparse
import json
import math
import statistics
from pathlib import Path

MARKER = "KINDRIA_A44_45_RENDER_BENCH "
SCALES = (1.0, .85, .70, .55)
BATCHES = ("butterflies", "dragonflies", "airborne", "atmosphere", "cascade", "spray")
ABLATIONS = ("full", "wildlife", "air", "water_fx", "sun_shadows", "botanical_detail")
# Must match dungeon_view.gd woods_bench_apply_ablation candidate counts.
ABLATION_TARGET_COUNTS = {"full": 0, "wildlife": 2, "air": 2, "water_fx": 3,
                          "sun_shadows": 0, "botanical_detail": 3}
PHASES = ("wildlife_proximity", "ambient_uniforms", "reaction_scope", "material_uniforms", "legacy_life_and_overhead")
MATCH = ("os", "engine", "renderer", "driver", "gpu", "vsync", "max_fps",
         "seed", "floor", "quality", "start_cell", "end_cell",
         "premium_instances", "premium_triangles", "lod_pairs", "scenario", "layout_signature", "daylight_hour")

def require(ok, message):
    if not ok:
        raise ValueError(message)

def number(value):
    return type(value) in (int, float) and math.isfinite(value)

def read_logs(paths):
    rows = []
    for path in paths:
        for line in Path(path).read_text(encoding="utf-8", errors="replace").splitlines():
            if MARKER in line:
                obj, _ = json.JSONDecoder().raw_decode(line.split(MARKER, 1)[1].lstrip())
                rows.append(obj)
    return rows

def validate(row):
    require(row["schema"] == 2, "schema 2 required")
    tier = row["fixed_adaptive_tier"]
    require(type(tier) is int and 0 <= tier <= 3, "explicit tier 0–3 required")
    for key in MATCH:
        require(key in row, "missing comparison field: " + key)
    require(row["scenario"] in ("woods_stationary_v1", "woods_camera_route_v1"), "laboratory evidence required")
    require(row["seed"] == 440514 and row["floor"] == 1 and row["daylight_hour"] == 12, "incorrect lab scenario")
    require(isinstance(row["layout_signature"], str) and bool(row["layout_signature"]), "missing layout signature")
    require(row["start_cell"] == row["end_cell"], "laboratory Moxie moved")
    if row["scenario"] == "woods_camera_route_v1":
        route = row["camera_route_cells"]
        require(isinstance(route, list) and len(route) == 13, "invalid camera route length")
        require(all(isinstance(c, list) and len(c) == 2 and all(type(v) is int for v in c) for c in route), "invalid camera route cells")
        require(route[0] == row["start_cell"] and route == route[::-1], "camera route must return to spawn")
        require(all(sum(abs(a-b) for a,b in zip(p,q)) == 1 for p,q in zip(route,route[1:])), "camera route not cardinal")
    for key in ("width", "height"):
        require(number(row[key]) and row[key] > 0, "invalid resolution")
    phases = row["exterior_cpu_phases"]
    require(set(phases) == set(PHASES), "missing or unknown CPU phase")
    for key, stats in [(k, row[k]) for k in ("frame_intervals", "exterior_cpu_submission")] + list(phases.items()):
        require(stats["samples"] == 600, "incomplete measurement: " + key)
        values = [stats[k] for k in ("p50_usec", "p95_usec", "p99_usec", "max_usec")]
        require(all(number(v) and v >= 0 for v in values) and values == sorted(values),
                "invalid percentiles: " + key)
        require(number(stats["mean_usec"]) and 0 <= stats["mean_usec"] <= values[-1],
                "invalid mean: " + key)
    require(math.isclose(sum(phases[p]["mean_usec"] for p in PHASES), row["exterior_cpu_submission"]["mean_usec"], abs_tol=.01), "CPU phase totals do not reconcile")
    require(row["frame_intervals"]["mean_usec"] > 0, "zero frame time")
    require(number(row["mean_fps"]) and math.isclose(row["mean_fps"],
            1e6 / row["frame_intervals"]["mean_usec"], rel_tol=1e-5), "inconsistent FPS")
    require(number(row["camera_travel"]) and row["camera_travel"] >= 0, "invalid travel")
    expected_travel = 16.8 if row["scenario"] == "woods_camera_route_v1" else 0.0
    require(abs(row["camera_travel"] - expected_travel) <= .1, "incomplete camera route or moving stationary scenario")
    for name in BATCHES:
        batch = row["living_batches_end"][name]
        a, b = batch["allocated"], batch["submitted"]
        require(type(a) is int and type(b) is int and 0 <= b <= a, "invalid batch: " + name)
    return tier

def compare(rows, minimum=3):
    require(minimum >= 1, "minimum repetitions must be positive")
    groups = [[] for _ in SCALES]
    seen = set()
    for row in rows:
        tier = validate(row)
        require(row.get("ablation", "full") == "full", "quality comparison requires full rendering")
        run_id = row.get("run_id")
        require(isinstance(run_id, str) and bool(run_id), "missing unique run ID; use A44.51.3 or newer")
        require(run_id not in seen, "duplicate benchmark run")
        seen.add(run_id)
        groups[tier].append(row)
    require(all(len(g) >= minimum for g in groups), "insufficient repetitions per tier")
    base = groups[0][0]
    for tier, group in enumerate(groups):
        for row in group:
            for key in MATCH:
                require(row[key] == base[key], "incomparable condition: " + key)
            require(row.get("camera_route_cells") == base.get("camera_route_cells"), "different camera route")
            for key in ("width", "height"):
                require(abs(row[key] - base[key] * SCALES[tier]) <= 2, "unexpected tier resolution")
            require(abs(row["camera_travel"] - base["camera_travel"]) <= max(.1, base["camera_travel"] * .02),
                    "incomparable camera travel")
    def median(group, path):
        vals = []
        for row in group:
            value = row
            for key in path:
                value = value[key]
            vals.append(value)
        require(all(number(v) and v >= 0 for v in vals), "invalid metric")
        return statistics.median(vals)
    output = []
    for tier, group in enumerate(groups):
        result = {"tier": tier, "runs": len(group), "resolution": [group[0]["width"], group[0]["height"]]}
        for name, path in {
            "mean_fps": ("mean_fps",), "frame_p95_usec": ("frame_intervals", "p95_usec"),
            "frame_p99_usec": ("frame_intervals", "p99_usec"),
            "exterior_cpu_p95_usec": ("exterior_cpu_submission", "p95_usec"),
            "draws_p95": ("viewport_visible_draws", "p95"),
            "primitives_p95": ("viewport_visible_primitives", "p95"),
            "sampled_peak_video_bytes": ("sampled_peak_video_bytes",)
        }.items():
            result[name] = median(group, path)
        result["exterior_cpu_phases"] = {p: {"mean_usec": median(group, ("exterior_cpu_phases", p, "mean_usec")), "p95_usec": median(group, ("exterior_cpu_phases", p, "p95_usec"))} for p in PHASES}
        result["submitted_end"] = {name: median(group, ("living_batches_end", name, "submitted")) for name in BATCHES}
        output.append(result)
    for result in output:
        result["frame_p95_reduction_pct"] = (100 * (1 - result["frame_p95_usec"] / output[0]["frame_p95_usec"])
                                            if output[0]["frame_p95_usec"] else None)
    return {"schema": 1, "evidence": "frame intervals and CPU submission; not GPU timestamps",
            "limitations": "Route shape, thermal state, background load and build identity require manual verification; end counts are snapshots; percentiles are medians of run percentiles.",
            "renderer": base["renderer"], "gpu": base["gpu"], "scenario": base["scenario"], "tiers": output}

# Descriptive guardrails, not confidence intervals or significance tests.
ABLATION_MAX_SPREAD_PCT = 10.0
ABLATION_MIN_EFFECT_PCT = 2.0
ABLATION_MAX_BASELINE_DRIFT_PCT = 5.0

def ablation_variability(group):
    values = [row["frame_intervals"]["p95_usec"] for row in group]
    center = statistics.median(values)
    require(center > 0 and all(v > 0 for v in values), "nonpositive frame p95")
    mad = statistics.median(abs(v - center) for v in values)
    # Zero MAD is common with capped FPS; retain every run and flag deviations.
    cutoff = max(3 * 1.4826 * mad, center * .02)
    return {"min_usec": min(values), "max_usec": max(values), "mad_usec": mad,
            "spread_pct": 100 * (max(values) - min(values)) / center,
            "flagged_run_ids": [row["run_id"] for row, value in zip(group, values)
                                if abs(value - center) > cutoff]}

def ablation_baseline_drift(group):
    # Godot run IDs contain Unix wall-clock seconds followed by monotonic ticks.
    timestamps = []
    for row in group:
        try:
            epoch, ticks = row["run_id"].rsplit("-", 1)
            epoch = float(epoch)
            if not math.isfinite(epoch) or epoch <= 0 or not ticks.isdecimal():
                return None
            timestamps.append((epoch, row["frame_intervals"]["p95_usec"]))
        except (ValueError, AttributeError):
            return None
    if len(timestamps) < 3 or len({t for t, _ in timestamps}) != len(timestamps):
        return None
    timestamps.sort()
    center = statistics.median(v for _, v in timestamps)
    return 100 * (timestamps[-1][1] - timestamps[0][1]) / center

def ablation_evidence_status(baseline, candidate, drift):
    if baseline["runs"] < 3 or candidate["runs"] < 3:
        return "insufficient_repetitions"
    b, c = baseline["variability"], candidate["variability"]
    if (b["spread_pct"] > ABLATION_MAX_SPREAD_PCT or
            c["spread_pct"] > ABLATION_MAX_SPREAD_PCT or
            b["flagged_run_ids"] or c["flagged_run_ids"]):
        return "variable"
    if drift is None:
        return "baseline_order_unverified"
    if abs(drift) > ABLATION_MAX_BASELINE_DRIFT_PCT:
        return "baseline_drift"
    margin = baseline["frame_p95_usec"] * ABLATION_MIN_EFFECT_PCT / 100
    if b["min_usec"] - c["max_usec"] >= margin:
        return "consistent_improvement"
    if c["min_usec"] - b["max_usec"] >= margin:
        return "consistent_regression"
    return "inconclusive"

def session_evidence(rows, manifest):
    # External capture record: provenance is operator-supplied, not attestation.
    if manifest is None:
        return {"status": "unverified", "reason": "session manifest missing"}
    require(isinstance(manifest, dict) and manifest.get("schema") == 1, "invalid session manifest")
    session = manifest.get("session_id")
    digest = manifest.get("build_sha256")
    require(isinstance(session, str) and bool(session.strip()), "missing session ID")
    require(isinstance(digest, str) and len(digest) == 64 and
            all(c in "0123456789abcdef" for c in digest), "invalid APK SHA256")
    runs = manifest.get("runs")
    require(isinstance(runs, dict) and set(runs) == {row["run_id"] for row in rows},
            "manifest must cover exactly the compared runs")
    order = []
    thermal = set()
    power = set()
    for row in rows:
        run = runs[row["run_id"]]
        require(isinstance(run, dict), "invalid run metadata")
        require(run.get("session_id") == session and run.get("build_sha256") == digest,
                "mixed session or APK identity")
        start, end = run.get("start_epoch"), run.get("end_epoch")
        require(number(start) and number(end) and 0 < start < end, "invalid capture interval")
        try:
            epoch, ticks = row["run_id"].rsplit("-", 1)
            epoch = float(epoch)
        except (ValueError, AttributeError):
            raise ValueError("invalid runtime timestamp")
        require(math.isfinite(epoch) and ticks.isdecimal() and start <= epoch <= end,
                "runtime timestamp outside capture interval")
        for key in ("thermal_start", "thermal_end"):
            status = run.get(key)
            require(type(status) is int and 0 <= status <= 6, "missing or invalid Android thermal status")
            thermal.add(status)
        state = run.get("power_state")
        require(state in ("battery", "charging"), "unknown power state")
        power.add(state)
        order.append((start, end, row["ablation"]))
    order.sort()
    require(all(a[1] <= b[0] for a, b in zip(order, order[1:])), "overlapping capture intervals")
    require(len(power) == 1, "mixed power state")
    stable = len(thermal) == 1 and max(thermal) <= 1
    bracketed = order[0][2] == "full" and order[-1][2] == "full"
    return {"status": "eligible" if stable and bracketed else "ineligible",
            "session_id": session, "build_sha256": digest, "thermal_statuses": sorted(thermal),
            "power_state": next(iter(power)), "baseline_bracketed": bracketed,
            "thermal_stable": stable, "source": "operator-supplied external capture metadata"}

def compare_ablation(rows, minimum=3, manifest=None):
    require(minimum >= 1, "minimum repetitions must be positive")
    groups = {name: [] for name in ABLATIONS}
    seen = set()
    for row in rows:
        require(validate(row) == 0 and row["scenario"] == "woods_stationary_v1",
                "isolation requires stationary Ultra")
        group = row.get("ablation")
        require(group in groups, "missing or unknown isolation group")
        run_id = row.get("run_id")
        require(isinstance(run_id, str) and bool(run_id) and run_id not in seen, "missing or duplicate run ID")
        seen.add(run_id)
        names = row["ablation_hidden_nodes"]
        require(isinstance(names, list) and all(isinstance(n, str) and n for n in names), "invalid hidden nodes")
        require(len(names) == len(set(names)), "duplicate hidden nodes")
        require(len(names) == ABLATION_TARGET_COUNTS[group], "incomplete or unexpected isolation targets: " + group)
        for metric in ("viewport_visible_draws", "viewport_visible_primitives"):
            value = row[metric]["p95"]
            require(number(value) and value >= 0, "invalid isolation metric: " + metric)
        require(row["sun_shadows_enabled"] is (group != "sun_shadows"), "incorrect shadow state")
        groups[group].append(row)
    require(all(len(g) >= minimum for g in groups.values()), "insufficient isolation repetitions")
    base = groups["full"][0]
    for group in groups.values():
        for row in group:
            for key in MATCH + ("width", "height", "msaa"):
                require(row[key] == base[key], "incomparable isolation condition: " + key)
            require(row["ablation_hidden_nodes"] == group[0]["ablation_hidden_nodes"], "changed isolation targets")
    result = []
    for name, group in groups.items():
        p95 = statistics.median(row["frame_intervals"]["p95_usec"] for row in group)
        result.append({"group": name, "runs": len(group), "frame_p95_usec": p95,
                       "hidden_nodes": group[0]["ablation_hidden_nodes"],
                       "variability": ablation_variability(group),
                       "draws_p95": statistics.median(row["viewport_visible_draws"]["p95"] for row in group),
                       "primitives_p95": statistics.median(row["viewport_visible_primitives"]["p95"] for row in group)})
    session = session_evidence(rows, manifest)
    drift = ablation_baseline_drift(groups["full"])
    for row in result:
        row["frame_p95_delta_usec"] = result[0]["frame_p95_usec"] - row["frame_p95_usec"]
        row["evidence_status"] = ("reference" if row["group"] == "full" else
                                  ablation_evidence_status(result[0], row, drift))
    ranked = sorted((row for row in result if row["evidence_status"] == "consistent_improvement"),
                    key=lambda row: (-row["frame_p95_delta_usec"], row["group"]))
    return {"scenario": "woods_stationary_v1", "tier": 0, "groups": result,
            "baseline_drift_pct": drift,
            "session": session,
            "provisional_candidates": [row["group"] for row in ranked],
            "priority_candidates": [row["group"] for row in ranked] if session["status"] == "eligible" else [],
            "guardrails": {"min_runs": 3, "max_spread_pct": ABLATION_MAX_SPREAD_PCT,
                           "min_effect_pct": ABLATION_MIN_EFFECT_PCT,
                           "max_baseline_drift_pct": ABLATION_MAX_BASELINE_DRIFT_PCT},
            "limitations": "Descriptive guardrails only; no significance test or GPU timestamps. All runs retained. Baseline drift is a time-order proxy, not a temperature measurement. Session metadata is operator supplied; no automatic sensor capture or APK attestation. Effects interact; deltas are not additive."}

def self_test():
    from copy import deepcopy
    stats = {"samples": 600, "p50_usec": 10000, "p95_usec": 12000,
             "p99_usec": 14000, "max_usec": 20000, "mean_usec": 10000}
    base = dict.fromkeys(MATCH, "same")
    base.update(schema=2, width=1000, height=2000, camera_travel=0.0, mean_fps=100,
                scenario="woods_stationary_v1", seed=440514, floor=1, daylight_hour=12,
                frame_intervals=stats, exterior_cpu_submission=stats,
                exterior_cpu_phases={p: {**stats, **{k: stats[k]/5 for k in ("mean_usec","p50_usec","p95_usec","p99_usec","max_usec")}} for p in PHASES},
                viewport_visible_draws={"p95": 10}, viewport_visible_primitives={"p95": 100},
                sampled_peak_video_bytes=1000,
                living_batches_end={n: {"allocated": 10, "submitted": 5} for n in BATCHES})
    rows = []
    for t, scale in enumerate(SCALES):
        row = deepcopy(base)
        row.update(fixed_adaptive_tier=t, width=round(1000*scale), height=round(2000*scale))
        for rep in range(3):
            run = deepcopy(row)
            run["run_id"] = f"{t}-{rep}"
            rows.append(run)
    assert compare(rows)["tiers"][3]["frame_p95_reduction_pct"] == 0
    for key, value in [("gpu", "different"), ("width", 9999), ("camera_travel", 100),
                       ("fixed_adaptive_tier", -1), ("mean_fps", 1), ("seed", 123),
                       ("layout_signature", "different"), ("daylight_hour", 18), ("scenario", "manual")]:
        bad = deepcopy(rows)
        bad[-1][key] = value
        try:
            compare(bad)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted invalid " + key)
    try:
        compare(rows[:-1])
    except ValueError:
        pass
    else:
        raise AssertionError("accepted missing repetition")
    bad = deepcopy(rows)
    bad[-1]["run_id"] = bad[0]["run_id"]
    try:
        compare(bad)
    except ValueError:
        pass
    else:
        raise AssertionError("accepted duplicated run")
    moving = deepcopy(rows)
    route = [[i, 0] for i in range(7)] + [[i, 0] for i in range(5,-1,-1)]
    for row in moving:
        row.update(scenario="woods_camera_route_v1", camera_route_cells=route,
                   camera_travel=16.8, start_cell=[0,0], end_cell=[0,0])
    assert compare(moving)["scenario"] == "woods_camera_route_v1"
    for key, value in [("camera_travel", 8.4), ("camera_route_cells", route[:-1])]:
        bad = deepcopy(moving)
        bad[-1][key] = value
        try:
            compare(bad)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted incomplete camera route")
    bad = deepcopy(rows)
    bad[-1]["exterior_cpu_phases"]["material_uniforms"]["mean_usec"] += 100
    try:
        compare(bad)
    except ValueError:
        pass
    else:
        raise AssertionError("accepted unreconciled CPU phases")
    isolated = []
    for name in ABLATIONS:
        for rep in range(3):
            row = deepcopy(rows[0])
            row.update(run_id=f"{name}-{rep}", ablation=name, msaa=2,
                       ablation_hidden_nodes=[f"{name}-{i}" for i in range(ABLATION_TARGET_COUNTS[name])],
                       sun_shadows_enabled=name != "sun_shadows")
            isolated.append(row)
    assert len(compare_ablation(isolated)["groups"]) == 6
    for key, value in [("sun_shadows_enabled", False), ("ablation_hidden_nodes", []), ("width", 900)]:
        bad = deepcopy(isolated)
        bad[-1][key] = value
        try:
            compare_ablation(bad)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted invalid isolation")
    # Reject partially hidden groups even when every repetition reports the same subset.
    for name in ("wildlife", "air", "water_fx", "botanical_detail"):
        bad = deepcopy(isolated)
        for row in bad:
            if row["ablation"] == name:
                row["ablation_hidden_nodes"].pop()
        try:
            compare_ablation(bad)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted partial isolation: " + name)
    for metric, value in (("viewport_visible_draws", -1), ("viewport_visible_primitives", float("nan"))):
        bad = deepcopy(isolated)
        bad[-1][metric]["p95"] = value
        try:
            compare_ablation(bad)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted invalid isolation metric: " + metric)
    stable = deepcopy(isolated)
    for i, row in enumerate(stable):
        row["run_id"] = f"{1800000000 + i}-1"
        if row["ablation"] == "wildlife":
            row["frame_intervals"]["p95_usec"] = 11000
    report = compare_ablation(stable)
    assert report["provisional_candidates"] == ["wildlife"]
    assert not report["priority_candidates"] and report["session"]["status"] == "unverified"
    assert report["groups"][1]["evidence_status"] == "consistent_improvement"
    assert report["groups"][2]["evidence_status"] == "inconclusive"
    noisy = deepcopy(stable)
    noisy[3]["frame_intervals"]["p95_usec"] = 14000
    report = compare_ablation(noisy)
    assert report["groups"][1]["evidence_status"] == "variable" and report["groups"][1]["runs"] == 3
    assert report["groups"][1]["variability"]["flagged_run_ids"] == [noisy[3]["run_id"]]
    drifting = deepcopy(stable)
    drifting[2]["frame_intervals"]["p95_usec"] = 12700
    report = compare_ablation(drifting)
    assert not report["provisional_candidates"] and report["baseline_drift_pct"] > 5
    # Direct guardrail tests: drift ordering is independent of input ordering.
    assert ablation_baseline_drift(list(reversed(drifting[:3]))) == report["baseline_drift_pct"]
    assert compare_ablation(isolated)["groups"][1]["evidence_status"] == "baseline_order_unverified"
    regression = deepcopy(stable)
    for row in regression:
        if row["ablation"] == "wildlife":
            row["frame_intervals"]["p95_usec"] = 13000
    assert compare_ablation(regression)["groups"][1]["evidence_status"] == "consistent_regression"
    # A controlled capture begins and ends with full rendering.
    controlled = deepcopy(stable)
    controlled.append(controlled.pop(2))
    manifest = {"schema": 1, "session_id": "synthetic-session", "build_sha256": "a" * 64, "runs": {}}
    for i, row in enumerate(controlled):
        epoch = 1800000000 + i * 20
        row["run_id"] = f"{epoch}-1"
        manifest["runs"][row["run_id"]] = {"session_id": manifest["session_id"],
            "build_sha256": manifest["build_sha256"], "start_epoch": epoch - 10, "end_epoch": epoch + 1,
            "thermal_start": 0, "thermal_end": 0, "power_state": "battery"}
    report = compare_ablation(controlled, manifest=manifest)
    assert report["priority_candidates"] == ["wildlife"]
    assert report["session"]["status"] == "eligible"
    key = controlled[3]["run_id"]
    for field, value in (("session_id", "other"), ("build_sha256", "b" * 64),
                         ("start_epoch", 1), ("end_epoch", 2), ("power_state", "charging"),
                         ("thermal_start", 7)):
        invalid = deepcopy(manifest)
        invalid["runs"][key][field] = value
        try:
            compare_ablation(controlled, manifest=invalid)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted invalid session metadata: " + field)
    invalid = deepcopy(manifest)
    del invalid["runs"][key]
    try:
        compare_ablation(controlled, manifest=invalid)
    except ValueError:
        pass
    else:
        raise AssertionError("accepted incomplete session manifest")
    heated = deepcopy(manifest)
    heated["runs"][key]["thermal_end"] = 2
    report = compare_ablation(controlled, manifest=heated)
    assert report["session"]["status"] == "ineligible" and not report["priority_candidates"]
    unbracketed = deepcopy(controlled)
    unbracketed[-1]["run_id"], unbracketed[-2]["run_id"] = unbracketed[-2]["run_id"], unbracketed[-1]["run_id"]
    report = compare_ablation(unbracketed, manifest=manifest)
    assert not report["session"]["baseline_bracketed"] and not report["priority_candidates"]
    print("KINDRIA_A44_51_COMPARE_SELFTEST PASS synthetic_only=true")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="*")
    parser.add_argument("--minimum", type=int, default=3)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--ablation", action="store_true", help="compare stationary Ultra render isolation")
    parser.add_argument("--session-manifest", type=Path, help="external Android capture metadata JSON (ablation only)")
    parser.add_argument("--scenario", choices=("woods_stationary_v1", "woods_camera_route_v1"))
    args = parser.parse_args()
    if args.self_test:
        self_test()
    else:
        try:
            rows = read_logs(args.logs)
            if args.scenario: rows = [row for row in rows if row.get("scenario") == args.scenario]
            if args.ablation:
                rows = [row for row in rows if row.get("scenario") == "woods_stationary_v1" and row.get("fixed_adaptive_tier") == 0 and "ablation" in row]
                manifest = json.loads(args.session_manifest.read_text(encoding="utf-8")) if args.session_manifest else None
                report = compare_ablation(rows, args.minimum, manifest)
            else:
                require(args.session_manifest is None, "session manifest currently supports ablation only")
                rows = [row for row in rows if row.get("ablation", "full") == "full"]
                report = compare(rows, args.minimum)
            print(json.dumps(report, indent=2, allow_nan=False))
        except (ValueError, KeyError, TypeError, OSError) as exc:
            parser.exit(1, "comparison rejected: " + str(exc) + "\n")

#!/usr/bin/env python3
"""Read-only audit of Kindria's exported combat catalog; no proprietary inputs.

Run: python3 roadmap/combat-vfx/tools/audit_move_evidence.py
Optional: --output /path/to/report.json
A passing structural audit does NOT certify reference fidelity or visual quality.
"""
import argparse
import collections
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GENERIC_CONDITION = "None beyond target and accuracy checks."
CATEGORIES = {"physical", "special", "status"}
SOURCES = {
    "eos": "https://github.com/UsernameFodder/pmdsky-debug",
    "eos_animation": "https://wiki.skytemple.org/index.php/Animation_Tables",
    "eos_effects": "https://wiki.skytemple.org/index.php/List_of_Effect_Animations",
    "eos_moves": "https://mysterydungeonwiki.com/wiki/Explorers_of_Sky:List_of_Moves",
    "dx_moves": "https://mysterydungeonwiki.com/wiki/Rescue_Team_DX:List_of_Moves",
    "dx_tools": "https://github.com/tech-ticks/DreamNexus",
    "darkness_moves": "https://mysterydungeonwiki.com/wiki/Explorers_TD:Move",
}
PENDING_EVIDENCE = [
    "source_version_and_move_identity", "source_mechanics_and_targeting",
    "conditional_effects_and_probability", "accuracy_critical_damage_modifiers",
    "charge_turns_and_recovery_turns", "caster_pose_and_attachment",
    "startup_release_travel_impact_recovery_timing",
    "hit_miss_immunity_and_multihit_choreography",
    "room_floor_corridor_and_occlusion_behavior",
    "original_audio_layers_and_world_reactions", "rendered_review_and_android",
]

def audit(catalog, profiles):
    errors = []
    moves = catalog["moves"]
    index = {m["id"]: m for m in moves}
    ids = [p["id"] for p in profiles]
    if len(moves) != len(index):
        errors.append("Duplicate catalog IDs")
    if len(ids) != len(set(ids)):
        errors.append("Duplicate runtime IDs")
    if set(ids) != set(index):
        errors.append("Catalog/runtime IDs differ")
    if len(moves) != catalog["total_moves"]:
        errors.append("Declared total differs from catalog")
    report = []
    for row in profiles:
        mid, rec, profile = row["id"], row["record"], row["profile"]
        cat = index.get(mid, {})
        flags = []
        for key, val in (("category", rec.get("category")),
                         ("pattern", rec.get("pattern")),
                         ("family", rec.get("type"))):
            if cat.get(key) != val:
                errors.append(f"{mid}: catalog {key} mismatch")
        if rec.get("category") not in CATEGORIES:
            errors.append(f"{mid}: unknown category")
        for key, other in (("pattern", "pattern"), ("range", "reach"),
                           ("element", "type")):
            if profile.get(key) != rec.get(other):
                errors.append(f"{mid}: runtime {key} mismatch")
        for key in ("what_it_does", "target_rule", "condition_text"):
            if not rec.get(key):
                errors.append(f"{mid}: missing {key}")
        duration, impact = profile.get("duration"), profile.get("impact")
        if not isinstance(duration, (int, float)) or not math.isfinite(duration) or duration <= 0:
            errors.append(f"{mid}: invalid duration")
        if not isinstance(impact, (int, float)) or not math.isfinite(impact) or not 0 <= impact <= 1:
            errors.append(f"{mid}: invalid normalized impact")
        if rec.get("condition_text") == GENERIC_CONDITION:
            flags.append("generic_condition_requires_review")
        if rec.get("reference_id") is None:
            flags.append("no_eos_reference_id")
        scope = rec.get("pattern")
        if scope in ("room", "floor"):
            flags.append("full_scope_coverage_fixture_required")
        if rec.get("reference_strikes", 1) != 1:
            flags.append("per_strike_ledger_fixture_required")
        if rec.get("category") == "status":
            flags.append("status_only_no_assumed_damage")
        report.append({
            "id": mid, "name": rec.get("name"), "category": rec.get("category"),
            "pattern": scope, "reach": rec.get("reach"),
            "reference_id": rec.get("reference_id"),
            "existing_visual_profile": profile, "flags": flags,
            "independent_source_verification": "pending",
            "pending_evidence": PENDING_EVIDENCE,
        })
    return {
        "scope": "Export consistency only; no ROM/binary analysis or artistic approval",
        "sources_for_future_review": SOURCES,
        "total": len(report),
        "categories": dict(collections.Counter(r["category"] for r in report)),
        "patterns": dict(collections.Counter(r["pattern"] for r in report)),
        "flags": dict(collections.Counter(f for r in report for f in r["flags"])),
        "errors": errors,
        "moves": report,
    }

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = audit(json.loads((ROOT / "catalog.json").read_text(encoding="utf-8")),
                   json.loads((ROOT / "resolved-runtime-profiles.json").read_text(encoding="utf-8")))
    if args.output:
        args.output.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({k: v for k, v in result.items() if k != "moves"}, indent=2))
    return bool(result["errors"])

if __name__ == "__main__":
    raise SystemExit(main())

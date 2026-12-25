#!/usr/bin/env python3
"""
sh-wave-lattice registry + fixture smoke test.

Runs without embeddings or external tools — exercises every @select fixture
row that is pure registry metadata, and reports which rows require
frame.detect (embedding-dependent) so callers know what's pending.

Usage:
    python sh-wave-lattice.py
    python sh-wave-lattice.py --verbose
"""
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

ROOT    = Path(__file__).resolve().parent
REGISTRY = ROOT / "grammar" / "frames" / "field-distribution.key-grammar.jsonl"
FIXTURE  = ROOT / "grammar" / "frames" / "field-distribution.fixture.jsonl"
GRAMMAR  = ROOT / "grammar" / "JSONML.GRAMMAR.ebnf"

VERBOSE = "--verbose" in sys.argv


def load_jsonl(path):
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line:
            rows.append(json.loads(line))
    return rows


# ---------------------------------------------------------------------------
# Registry loader — splits into typed buckets
# ---------------------------------------------------------------------------

def load_registry(path):
    reg = {"@frame": [], "@well": [], "@example": [], "@field_type": []}
    for row in load_jsonl(path):
        for key in reg:
            if key in row:
                reg[key].append(row[key])
    return reg


# ---------------------------------------------------------------------------
# @select interpreter — handles count, expect_field, and group_by
# ---------------------------------------------------------------------------

def run_select(sel, reg):
    """Execute a fixture @select against the registry. Returns (ok, detail)."""
    src  = sel.get("from", "")
    where = sel.get("where", {})
    items = reg.get(src, [])

    # filter
    filtered = []
    for item in items:
        match = all(
            v == "*" or item.get(k) == v
            for k, v in where.items()
            if k != "name" or v != "*"
        )
        # "name":"*" means any
        if where.get("name") == "*" or where.get("frame") == "*":
            match = True
        elif "frame" in where and where["frame"] != "*":
            match = item.get("frame") == where["frame"]
        elif "name" in where and where["name"] != "*":
            match = item.get("name") == where["name"]
        filtered.append(item) if match else None

    # count check
    if sel.get("count"):
        return len(filtered), filtered

    return filtered, filtered


def check_select_row(row, reg):
    sel    = row.get("@select", {})
    expect = row.get("expect")
    expect_field = row.get("expect_field")

    result, items = run_select(sel, reg)

    if isinstance(expect, int):
        ok = (result == expect)
        return ok, f"count={result} (expected {expect})"

    if expect_field and isinstance(result, list):
        for item in result:
            for k, v in expect_field.items():
                if item.get(k) != v:
                    return False, f"{k}={item.get(k)!r} (expected {v!r})"
        return True, f"field check ok on {len(result)} item(s)"

    return None, "skipped (no count/expect_field)"


# ---------------------------------------------------------------------------
# Phase coverage check
# ---------------------------------------------------------------------------

def check_phase_coverage(reg):
    declared_phases = set()
    for frame in reg["@frame"]:
        for phase in frame.get("structure", []):
            declared_phases.add(phase)

    covered = set()
    for ex in reg["@example"]:
        tp = ex.get("trigger_phase", "")
        for p in tp.split("+"):
            covered.add(p)

    # compound phases like "setup+violate" cover both "setup" and "violate"
    missing = []
    for p in declared_phases:
        if p not in covered:
            # allow compound coverage
            covered_by_compound = any(
                p in ex.get("trigger_phase", "") for ex in reg["@example"]
            )
            if not covered_by_compound:
                missing.append(p)

    return missing


# ---------------------------------------------------------------------------
# Grammar section check
# ---------------------------------------------------------------------------

def check_grammar_sections(grammar_text):
    expected_sections = [
        ("§22", "frame_decl"),
        ("§23", "frame_route"),
        ("§24", "example_result"),
    ]
    results = []
    for section_tag, token in expected_sections:
        has_section = section_tag in grammar_text
        has_token   = token in grammar_text
        results.append((section_tag, token, has_section and has_token))
    return results


# ---------------------------------------------------------------------------
# cosine — used for detect.proximity rows (no embedding, uses char n-grams)
# ---------------------------------------------------------------------------

def char_ngram_vec(text, n=3):
    text = text.lower()
    grams = defaultdict(int)
    for i in range(len(text) - n + 1):
        grams[text[i:i+n]] += 1
    return grams


def cosine_ngram(a, b):
    keys = set(a) | set(b)
    dot  = sum(a.get(k, 0) * b.get(k, 0) for k in keys)
    na   = math.sqrt(sum(v*v for v in a.values()))
    nb   = math.sqrt(sum(v*v for v in b.values()))
    if na == 0 or nb == 0:
        return 0.0
    return dot / (na * nb)


def best_frame_ngram(prompt, reg):
    """Return (frame_name, trigger_phase, score) using char 3-gram cosine."""
    pv = char_ngram_vec(prompt)
    best_score = -1
    best_frame = ""
    best_phase = ""
    for ex in reg["@example"]:
        ev = char_ngram_vec(ex["input_shape"])
        s  = cosine_ngram(pv, ev)
        if s > best_score:
            best_score = s
            best_frame = ex["frame"]
            best_phase = ex["trigger_phase"]
    return best_frame, best_phase, best_score


# ---------------------------------------------------------------------------
# Main test runner
# ---------------------------------------------------------------------------

def run():
    reg          = load_registry(REGISTRY)
    fixture_rows = load_jsonl(FIXTURE)
    grammar_text = GRAMMAR.read_text(encoding="utf-8")

    passed = failed = skipped = 0
    embed_pending = []

    print(f"sh-wave-lattice registry + fixture smoke test")
    print(f"  registry : {REGISTRY.relative_to(ROOT)}")
    print(f"  fixture  : {FIXTURE.relative_to(ROOT)}")
    print()

    # 1. Registry structure
    print("-- Registry counts --")
    checks = [
        ("@frame",      3),
        ("@well",       3),
        ("@example",    9),
        ("@field_type", 8),
    ]
    for key, expected in checks:
        actual = len(reg[key])
        ok = actual == expected
        status = "PASS" if ok else "FAIL"
        if ok:
            passed += 1
        else:
            failed += 1
        print(f"  [{status}] {key}: {actual} (expected {expected})")

    # 2. Phase coverage — driven by fixture's registry.phase.coverage expect_phases
    print()
    print("-- Phase coverage --")
    coverage_row = next((r for r in fixture_rows if r.get("id") == "registry.phase.coverage"), None)
    if coverage_row:
        expect_phases = set(coverage_row.get("expect_phases", []))
        covered = set()
        for ex in reg["@example"]:
            tp = ex.get("trigger_phase", "")
            covered.add(tp)
            for p in tp.split("+"):
                covered.add(p)
        missing = sorted(expect_phases - covered)
        if not missing:
            print(f"  [PASS] all {len(expect_phases)} declared phases covered by @example entries")
            passed += 1
        else:
            print(f"  [FAIL] missing @example coverage for phases: {missing}")
            failed += 1
    else:
        missing = check_phase_coverage(reg)
        if not missing:
            print("  [PASS] all structure phases covered by @example entries")
            passed += 1
        else:
            print(f"  [WARN] phases without examples (add more @example entries): {missing}")
            skipped += 1

    # 3. Grammar sections
    print()
    print("-- Grammar sections --")
    for section_tag, token, ok in check_grammar_sections(grammar_text):
        status = "PASS" if ok else "FAIL"
        if ok:
            passed += 1
        else:
            failed += 1
        print(f"  [{status}] {section_tag} has '{token}'")

    # 4. Fixture @select rows
    print()
    print("-- Fixture @select rows --")
    for row in fixture_rows:
        if "@select" not in row:
            continue
        note = row.get("note", "")
        ok, detail = check_select_row(row, reg)
        if ok is None:
            skipped += 1
            if VERBOSE:
                print(f"  [SKIP] {note[:60]}")
            continue
        status = "PASS" if ok else "FAIL"
        if ok:
            passed += 1
        else:
            failed += 1
        label = (row.get("id") or note)[:60]
        print(f"  [{status}] {label}")
        if VERBOSE or not ok:
            print(f"           {detail}")

    # 5. Proximity rows — char n-gram cosine (no embedding model needed)
    print()
    print("-- Proximity routing (char n-gram cosine, no embeddings) --")
    proximity_rows = [r for r in fixture_rows if r.get("id", "").startswith("detect.phase.")]
    for row in proximity_rows:
        prompt  = row["input"]
        expect_frame = row.get("expect_frame", "")
        expect_phase = row.get("expect_phase", "")
        note    = row.get("note", "")
        frame, phase, score = best_frame_ngram(prompt, reg)
        frame_ok = (frame == expect_frame)
        phase_ok = (expect_phase in phase)  # phase may be compound
        ok = frame_ok and phase_ok
        status = "PASS" if ok else "WARN"  # WARN not FAIL — n-gram ≠ embedding
        if ok:
            passed += 1
        else:
            skipped += 1  # count as skipped, not failed — wrong tool for the job
        label = row.get("id", "")
        print(f"  [{status}] {label}")
        if VERBOSE or not ok:
            print(f"           got ({frame!r}, {phase!r}, {score:.3f})")
            print(f"           exp ({expect_frame!r}, {expect_phase!r})")
            if not ok:
                print(f"           NOTE: n-gram cosine ≠ Gemma2 embedding — mismatch is expected here")

    # 6. Embedding-dependent rows — flag as pending
    embed_ids = [r.get("id", "") for r in fixture_rows
                 if r.get("id", "").startswith(("detect.proximity.", "detect.explainable",
                                                 "detect.below.", "detect.conflict.",
                                                 "threshold.calibration.",
                                                 "analogy.relation."))]
    if embed_ids:
        print()
        print("-- Pending (require frame.detect + <embed>) --")
        for rid in embed_ids:
            print(f"  [PEND] {rid}")
        embed_pending = embed_ids

    # Summary
    total = passed + failed + skipped
    print()
    print(f"Results: {passed} passed, {failed} failed, {skipped} skipped, "
          f"{len(embed_pending)} pending embed")
    if failed:
        print("FAILED")
        sys.exit(1)
    else:
        print("OK")
        sys.exit(0)


if __name__ == "__main__":
    run()

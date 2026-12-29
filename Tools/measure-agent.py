#!/usr/bin/env python3
"""Measure a fresh independent generation or a separately scoped repair.

Run only on your own authorized Codex account. This is a local scratch experiment;
it does not touch the checked-in implementations or run Xcode.
"""
import argparse
import datetime as dt
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("framework", choices=["SwiftUI", "UIKit"])
    parser.add_argument("--phase", choices=["initial", "pinch", "repair"], default="initial")
    parser.add_argument("--model", default="gpt-6.2-sol")
    parser.add_argument("--effort", default="high")
    parser.add_argument("--workspace", type=Path, help="Existing isolated scratch from initial generation (pinch/repair only)")
    parser.add_argument("--diagnostic", type=Path, help="A sanitized, relevant compiler or runtime failure for repair")
    args = parser.parse_args()
    base = Path(__file__).resolve().parents[1]
    if args.phase == "initial":
        if args.workspace is not None:
            parser.error("initial generation requires a new scratch workspace")
        d = Path(tempfile.mkdtemp(prefix="ui-benchmark-agent-"))
        shutil.copy2(base / "PROTOCOL.md", d / "PROTOCOL.md")
        shutil.copy2(base / "Harness/Common/BenchFixture.swift", d / "BenchFixture.swift")
        (d / ".benchmark.json").write_text(json.dumps({"framework":args.framework,"model":args.model,"effort":args.effort}))
        prompt = f"""Implement only the {args.framework} variant of the benchmark in PROTOCOL.md.
Read PROTOCOL.md and BenchFixture.swift in this scratch directory. Produce a complete compilable Swift source named Variant.swift exporting @MainActor func makeBenchmarkViewController() -> UIViewController. All shared types come from BenchFixture.swift. Follow the exact specification, including variable-height rows with optional 0-3 explicit description lines, accessibility, real gestures and state/scroll preservation. Import the native framework as needed. Do not copy previous benchmark source or inspect any project, source file, app data, other implementation, or other folder outside this scratch directory. Do not edit the fixture/spec. Do not generate any other file, invoke additional agents, access network/services, run Xcode builds, launch simulators, or deploy. Source generation only; independent common harness will build and verify later. Before ending verify Variant.swift exists and briefly report the result."""
    else:
        if args.workspace is None:
            parser.error("refinement or repair requires your previous scratch workspace")
        d = args.workspace.resolve()
        marker = d / ".benchmark.json"
        if not marker.is_file() or not (d / "Variant.swift").is_file():
            parser.error("not a recognized benchmark workspace")
        info = json.loads(marker.read_text())
        if info != {"framework":args.framework,"model":args.model,"effort":args.effort}:
            parser.error("framework/model/effort mismatch")
        if args.phase == "pinch":
            shutil.copy2(base / "PINCH-ADDENDUM.md", d / "PINCH-ADDENDUM.md")
            prompt = f"""Implement only the new identical PINCH-ADDENDUM.md requirement for the existing {args.framework} Variant.swift.
Read PROTOCOL.md, PINCH-ADDENDUM.md, BenchFixture.swift and your own Variant.swift. Make the smallest complete changes needed to satisfy continuous live feed scaling, stable pinned controls, reversal/cancel reset and adjacent commit, preserving all prior variable-height, accessibility, interaction and correctness constraints. Only edit Variant.swift. Keep gestures real, no hidden or synthetic test shortcuts. Do not inspect other implementation, other directories, previous app source or user files. Do not change any shared spec/fixture. Do not invoke additional agents, access network/services, run Xcode builds, launch simulators or deploy. Source refinement only; independent common harness will build and verify later. Briefly report what changed."""
        else:
            if args.diagnostic is None or not args.diagnostic.is_file():
                parser.error("repair requires a sanitized local diagnostic")
            shutil.copy2(args.diagnostic, d / "DIAGNOSTIC.txt")
            prompt = f"""Repair the reproduced failure in your own existing {args.framework} Variant.swift.
Read PROTOCOL.md, PINCH-ADDENDUM.md, BenchFixture.swift, Variant.swift and DIAGNOSTIC.txt. Fix only the actual reproduced failure, retaining continuous live pinch scaling and all prior variable-height, accessibility, interaction and correctness constraints. Only edit Variant.swift. Do not inspect other implementation, other directories, earlier app code or user files. Do not change shared spec/fixture. Do not invoke additional agents, access network/services, run Xcode builds, launch simulators or deploy. Source repair only; independent common harness will build and verify later. Briefly report what changed."""
    variant = d / "Variant.swift"
    prior = hashlib.sha256(variant.read_bytes()).hexdigest() if variant.exists() else None
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    # Keep snapshots/diagnostics in the caller's separate evidence directory, not the worktree provided to the agent.
    evidence = Path(tempfile.mkdtemp(prefix=f"ui-agent-evidence-{args.framework}-{args.phase}-"))
    if variant.exists():
        shutil.copy2(variant, evidence / "before.swift")
    cmd=["codex","exec","--json","--ephemeral","--ignore-user-config","--sandbox","workspace-write","--skip-git-repo-check","-m",args.model,"-c",f'model_reasoning_effort="{args.effort}"',"-C",str(d),prompt]
    start = dt.datetime.now(dt.timezone.utc)
    t = time.monotonic()
    usage = []
    print(f"Scratch workspace: {d}\nEvidence directory: {evidence}", flush=True)
    # Raw stderr can contain local paths; keep it private. Do not store raw model reasoning or tool trace.
    with (evidence / "private-stderr.log").open("w") as stderr:
        proc=subprocess.Popen(cmd,cwd=d,stdout=subprocess.PIPE,stderr=stderr,text=True,bufsize=1)
        for line in proc.stdout:
            try: event=json.loads(line)
            except json.JSONDecodeError: continue
            if event.get("type") == "turn.completed":
                usage.append(event.get("usage"))
        rc=proc.wait()
    record={"framework":args.framework,"model":args.model,"reasoning_effort":args.effort,"phase":args.phase,"start_utc":start.isoformat(),"finish_utc":dt.datetime.now(dt.timezone.utc).isoformat(),"wall_s":round(time.monotonic()-t,3),"exit_code":rc,"usage":usage,
            "prior_sha256":prior,"source_sha256":hashlib.sha256(variant.read_bytes()).hexdigest() if variant.exists() else None,"source_lines":len(variant.read_text().splitlines()) if variant.exists() else None}
    (evidence / f"{stamp}.usage.json").write_text(json.dumps(record,indent=2))
    if variant.exists(): shutil.copy2(variant,evidence / "after.swift")
    print(json.dumps(record,indent=2))
    if rc or not variant.exists() or len(usage)!=1 or not isinstance(usage[0],dict) or not usage[0].get("input_tokens") or not usage[0].get("output_tokens"):
        raise SystemExit("Unsuccessful/incomplete usage. Do not treat missing values as zero or publish this as a completed implementation.")

if __name__=="__main__":
    main()

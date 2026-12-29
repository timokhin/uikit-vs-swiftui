#!/usr/bin/env python3
"""Validate actual completed-turn JSON records and emit phase/total token CSV."""
from pathlib import Path
import csv, json, sys

base=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]/"AgentUsage"
rows=[]
for path in sorted(base.glob("*.json")):
    d=json.loads(path.read_text())
    assert d["exit_code"]==0 and len(d["usage"])==1 and isinstance(d["usage"][0],dict), f"incomplete: {path.name}"
    u=d["usage"][0]
    for key in ("input_tokens","cached_input_tokens","output_tokens"):
        assert isinstance(u.get(key),int), f"missing {key}: {path.name}"
    inp,cache,out=u["input_tokens"],u["cached_input_tokens"],u["output_tokens"]
    assert inp>0 and out>0 and 0<=cache<=inp
    rows.append({"framework":d["framework"],"phase":d["phase"],"input_tokens":inp,"cache_read_tokens":cache,"input_not_recorded_as_cache_read":inp-cache,"cache_write_tokens":u.get("cache_write_input_tokens"),"output_tokens":out,"reasoning_output_tokens":u.get("reasoning_output_tokens"),"total_input_plus_output":inp+out,"wall_s":d["wall_s"],"source_sha256":d["source_sha256"]})
assert rows
writer=csv.DictWriter(sys.stdout,fieldnames=list(rows[0]),lineterminator="\n");writer.writeheader()
writer.writerows(rows)
for framework in sorted({r["framework"] for r in rows}):
    subset=[r for r in rows if r["framework"]==framework]
    total={"framework":framework,"phase":"total","source_sha256":""}
    for key in rows[0]:
        if key in total:continue
        vals=[r[key] for r in subset]; total[key]=round(sum(vals),3) if all(isinstance(x,(int,float)) for x in vals) else None
    writer.writerow(total)

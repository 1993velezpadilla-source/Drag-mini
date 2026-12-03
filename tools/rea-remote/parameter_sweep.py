"""Build bounded, one-control-at-a-time REA plans from native host inventory."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import tempfile

def require(ok, msg):
    if not ok:
        raise ValueError(msg)

def number(v):
    return type(v) in (float,int) and math.isfinite(v)

def inventory(log):
    rows=[json.loads(line[len("PARAMETERS_INITIAL "):]) for line in log.splitlines()
          if line.startswith("PARAMETERS_INITIAL ")]
    selected=[line for line in log.splitlines() if line.startswith("SELECTED name=")]
    require(len(rows)==1 and isinstance(rows[0],list),"expected one parameter inventory")
    require(len(selected)==1,"expected one selected class record")
    seen=set()
    for p in rows[0]:
        require(isinstance(p,dict),"invalid parameter row")
        i=p.get("index")
        require(type(i) is int and i>=0 and i not in seen,"invalid or duplicate index")
        seen.add(i)
        require(isinstance(p.get("name"),str),"missing parameter name")
        require(type(p.get("automatable")) is bool and type(p.get("discrete")) is bool,"missing parameter flags")
        require(number(p.get("value")) and 0<=p["value"]<=1,"invalid initial value")
        require(type(p.get("steps")) is int and p["steps"]>=0,"invalid step count")
    return selected[0],rows[0]

def build(log, indices, frames, limit=64):
    require(type(frames) is int and frames>=1024,"need at least 1024 frames")
    require(type(limit) is int and 1<=limit<=256,"limit must be 1..256")
    selected,params=inventory(log)
    by_index={p["index"]:p for p in params}
    require(len(set(indices))==len(indices),"duplicate requested index")
    require(all(i in by_index for i in indices),"unknown parameter index")
    # Explicit opt-in prevents unexpectedly triggering bypass, transport or preset switches.
    out=[]; skipped=[]
    for i in indices:
        p=by_index[i]
        if not p["automatable"]:
            skipped.append({"index":i,"reason":"not automatable"}); continue
        if p["discrete"]:
            n=p["steps"]
            if not 2<=n<=16:
                skipped.append({"index":i,"reason":"discrete step count outside 2..16"}); continue
            values=[k/(n-1) for k in range(n)]
        else:
            values=[0.0,0.25,0.5,0.75,1.0]
        for v in values:
            if abs(v-p["value"])<1e-7: continue
            require(len(out)<limit,"capture budget exceeded; select fewer parameters")
            out.append({"id":f"p{i:04d}-v{len(out):04d}","index":i,"name":p["name"],
                        "baseline":p["value"],"target":v,
                        "plan":{"initial":[{"index":i,"value":p["value"]}],
                                "events":[{"index":i,"sample":frames//2,"value":v}]}})
    return {"schema":"rea-parameter-sweep-v1","selected_class":selected,
            "source_log_sha256":hashlib.sha256(log.encode("utf-8")).hexdigest(),
            "frames":frames,"captures":out,"skipped":skipped,
            "scope":"plans only; not plugin measurements; fresh instance per capture required"}

def self_test():
    rows=[dict(index=0,name="Gain",automatable=True,discrete=False,value=.5,steps=2147483647),
          dict(index=1,name="Mode",automatable=True,discrete=True,value=0,steps=3),
          dict(index=2,name="Meter",automatable=False,discrete=False,value=0,steps=0),
          dict(index=3,name="Large",automatable=True,discrete=True,value=0,steps=128)]
    log="SELECTED name=Reference uid=1\nPARAMETERS_INITIAL "+json.dumps(rows)
    r=build(log,[0,1,2,3],44100)
    require(len(r["captures"])==6,"capture count")
    require([x["target"] for x in r["captures"] if x["index"]==1]==[.5,1],"discrete steps")
    require(len(r["skipped"])==2,"skip unsupported")
    require(all(x["plan"]["events"][0]["sample"]==22050 for x in r["captures"]),"event position")
    require(not build(log,[],44100)["captures"],"empty selection")
    require(r==build(log,[0,1,2,3],44100),"determinism")
    for args in [(log,[99],44100,64),(log,[0,0],44100,64),(log,[0],100,64),(log,[0],44100,1),
                 ("bad",[0],44100,64),(log+"\n"+log,[0],44100,64)]:
        try: build(*args)
        except ValueError: pass
        else: raise AssertionError("accepted invalid plan")
    print("12/12 parameter planning checks PASS (synthetic inventories only)")

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--self-test",action="store_true")
    p.add_argument("--log",type=Path)
    p.add_argument("--output",type=Path)
    p.add_argument("--index",type=int,action="append",default=[])
    p.add_argument("--frames",type=int,default=44100)
    p.add_argument("--limit",type=int,default=64)
    a=p.parse_args()
    if a.self_test: self_test(); return
    if not a.log or not a.output or not a.index: p.error("--log, --output and explicit --index required")
    r=build(a.log.read_text(encoding="utf-8-sig"),a.index,a.frames,a.limit)
    a.output.mkdir(parents=True,exist_ok=False)
    for row in r["captures"]:
        (a.output/(row["id"]+".json")).write_text(json.dumps(row["plan"],indent=2),encoding="utf-8")
    (a.output/"manifest.json").write_text(json.dumps(r,indent=2),encoding="utf-8")
    print(json.dumps({"planned":len(r["captures"]),"skipped":r["skipped"]}))
if __name__=="__main__": main()

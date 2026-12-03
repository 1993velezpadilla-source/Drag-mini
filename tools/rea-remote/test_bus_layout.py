"""Qualify main stereo capture of the SDK's actual sidechain effect."""
import argparse
import json
import os
import math
from pathlib import Path
import struct
import subprocess
import hashlib

def require(ok, why):
    if not ok:
        raise RuntimeError(why)

def one_record(log, tag):
    rows=[json.loads(x[len(tag)+1:]) for x in log.splitlines() if x.startswith(tag+" ")]
    require(len(rows)==1, "missing or duplicate "+tag)
    return rows[0]

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--host",type=Path,required=True)
    p.add_argument("--plugin",type=Path,required=True)
    p.add_argument("--evidence",type=Path,required=True)
    a=p.parse_args()
    out=a.evidence.resolve()
    out.mkdir(parents=True)
    env=dict(os.environ,REA_PLUGIN_CLASS="AGain SideChain VST3")
    env.pop("REA_PARAMETER_PLAN",None)
    captures=[]
    for rate in (44100,48000):
        for block in (128,512):
            stem=f"{rate}-{block}"
            wav=out/(stem+".wav")
            result=subprocess.run([str(a.host.resolve()),str(a.plugin.resolve()),
                                   "effect",str(rate),str(block),str(wav)],
                                  env=env,capture_output=True,text=True,timeout=90)
            (out/(stem+".log")).write_text(result.stdout+"\n"+result.stderr,encoding="utf-8")
            require(result.returncode==0,"native sidechain reference failed")
            require("SELECTED name=AGain SideChain VST3 uid=" in result.stdout,"wrong reference class")
            initial=one_record(result.stdout,"BUSES_INITIAL")
            configured=one_record(result.stdout,"BUSES_CONFIGURED")
            require(any(b["input"] and b["index"]>0 for b in initial),"no auxiliary input exposed by reference")
            require(len(initial)==len(configured),"bus inventory changed unexpectedly")
            for direction in (True,False):
                main=[b for b in configured if b["input"]==direction and b["index"]==0]
                require(len(main)==1 and main[0]["channels"]==2 and main[0]["enabled"],"invalid stereo main bus")
            require(all(not b["enabled"] and b["channels"]==0 for b in configured if b["index"]>0),"auxiliary bus active")
            data=wav.read_bytes()
            require(data[:4]==b"RIFF" and data[48:52]==b"data" and len(data)==56+rate*8,"invalid output WAV")
            require(struct.unpack_from("<HHI",data,20)==(3,2,rate),"invalid output format")
            values=[v[0] for v in struct.iter_unpack("<f",data[56:])]
            require(all(math.isfinite(x) for x in values),"nonfinite signal")
            rms=[math.sqrt(math.fsum(x*x for x in values[ch::2])/rate) for ch in (0,1)]
            require(min(rms)>1e-6,"silent main output")
            captures.append(dict(rate=rate,block=block,initial=initial,configured=configured,
                                 rms=rms,sha256=hashlib.sha256(data).hexdigest()))
            print("PASS main stereo / auxiliary disabled",rate,block,flush=True)
    report={"scope":"public AGain SideChain reference; no external sidechain audio; not FabFilter",
            "status":"passed","captures":captures}
    (out/"bus-report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
if __name__=="__main__":
    main()

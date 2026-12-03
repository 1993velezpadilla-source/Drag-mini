"""Qualify combined external stereo Float32 WAV and parameter automation with public AGain."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess

def require(ok, msg):
    if not ok:
        raise RuntimeError(msg)

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def write_probe(path, rate):
    data = b"".join(struct.pack("<ff", .1*math.sin(2*math.pi*1000*i/rate),
                               .08*math.sin(2*math.pi*700*i/rate)) for i in range(rate))
    fmt = struct.pack("<HHIIHH",3,2,rate,rate*8,8,32)
    chunks = b"fmt "+struct.pack("<I",len(fmt))+fmt+b"fact"+struct.pack("<II",4,rate)+b"data"+struct.pack("<I",len(data))+data
    path.write_bytes(b"RIFF"+struct.pack("<I",len(chunks)+4)+b"WAVE"+chunks)

def read_probe(path, rate):
    b=path.read_bytes()
    require(b[:4]==b"RIFF" and b[8:12]==b"WAVE" and struct.unpack_from("<I",b,4)[0]==len(b)-8,"RIFF mismatch")
    pos=12
    chunks={}
    while pos<len(b):
        require(pos+8<=len(b),"truncated chunk header")
        tag,n=struct.unpack_from("<4sI",b,pos)
        pos+=8
        require(pos+n<=len(b) and tag not in chunks,"invalid chunk")
        chunks[tag]=b[pos:pos+n]
        pos+=n+(n&1)
    require(pos==len(b) and struct.unpack_from("<HHIIHH",chunks[b"fmt "])==(3,2,rate,rate*8,8,32),"not stereo Float32")
    require(len(chunks[b"data"])==rate*8,"frame count mismatch")
    samples=list(struct.unpack("<"+"f"*(rate*2),chunks[b"data"]))
    require(all(math.isfinite(x) for x in samples),"nonfinite sample")
    return samples

def rms(samples, start, end, channel):
    data=samples[start*2+channel:end*2:2]
    return math.sqrt(math.fsum(x*x for x in data)/len(data))

def records(log, tag):
    return [json.loads(x[len(tag)+1:]) for x in log.splitlines() if x.startswith(tag+" ")]

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--host",type=Path,required=True)
    p.add_argument("--plugin",type=Path,required=True)
    p.add_argument("--evidence",type=Path,required=True)
    a=p.parse_args()
    host=a.host.resolve(strict=True)
    plugin=a.plugin.resolve(strict=True)
    out=a.evidence.resolve()
    out.mkdir()
    rows=[]
    for rate in (44100,48000):
        for block in (128,512):
            folder=out/f"{rate}-{block}"
            folder.mkdir()
            dry=folder/"dry.wav"
            wet=folder/"wet.wav"
            plan=folder/"plan.json"
            write_probe(dry,rate)
            original=digest(dry)
            event=rate//2+3
            plan.write_text(json.dumps({"initial":[{"name":"Gain","value":.2}],"events":[{"name":"Gain","sample":event,"value":.8}]}),encoding="utf-8")
            plan_hash=digest(plan)
            env=dict(os.environ,REA_PLUGIN_CLASS="AGain VST3",REA_PARAMETER_PLAN=str(plan))
            result=subprocess.run([str(host),str(plugin),"effect",str(rate),str(block),str(wet),str(dry)],env=env,capture_output=True,text=True,timeout=90)
            (folder/"host.log").write_text(result.stdout+"\n"+result.stderr,encoding="utf-8")
            require(result.returncode==0,"native render failed")
            require("SELECTED name=AGain VST3 uid=" in result.stdout and "external_input=1" in result.stdout,"wrong processing route")
            initial=records(result.stdout,"PARAMETERS_INITIAL")
            final=records(result.stdout,"PARAMETERS_FINAL")
            changes=records(result.stdout,"PARAMETER_CHANGE")
            require(len(initial)==len(final)==1 and len(changes)==2,"missing snapshots or events")
            gain=[x for x in initial[0] if x["name"]=="Gain"]
            require(len(gain)==1,"gain identity")
            index=gain[0]["index"]
            for row,sample,value in zip(changes,(0,event),(.2,.8)):
                require(row["index"]==index and row["sample"]==sample and abs(row["requested"]-value)<1e-6 and abs(row["readback"]-value)<1e-5,"parameter event mismatch")
            final_gain=[x for x in final[0] if x["index"]==index]
            require(len(final_gain)==1 and abs(final_gain[0]["value"]-.8)<1e-5,"final gain mismatch")
            x=read_probe(dry,rate)
            y=read_probe(wet,rate)
            ratios=[]
            for ch in (0,1):
                lo,hi=rate//10,rate*4//10
                before=rms(y,lo,hi,ch)/rms(x,lo,hi,ch)
                lo,hi=rate*6//10,rate*9//10
                after=rms(y,lo,hi,ch)/rms(x,lo,hi,ch)
                require(before>0 and after>2*before,"gain automation not audible")
                ratios.append({"channel":ch,"before_gain":before,"after_gain":after,"ratio":after/before})
            require(digest(dry)==original and digest(plan)==plan_hash,"input mutated")
            rows.append({"rate":rate,"block":block,"frames":rate,"event_sample":event,"dry_sha256":original,"wet_sha256":digest(wet),"plan_sha256":plan_hash,"events":changes,"channels":ratios})
            print("PASS combined external Float32 and automation",rate,block,flush=True)
    report={"scope":"public AGain VST3 reference; not commercial plugin or sample-accurate DSP certification","status":"passed","host_sha256":digest(host),"captures":rows}
    (out/"combined-report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    print(json.dumps(report,indent=2))
if __name__=="__main__":
    main()

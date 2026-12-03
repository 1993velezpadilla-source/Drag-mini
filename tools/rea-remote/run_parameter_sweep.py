"""Run bounded parameter sweeps against an authorized VST3 effect via REA Native Host."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
from parameter_sweep import build, inventory
from audit_native import read_float_wave

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda:f.read(1048576),b""): h.update(b)
    return h.hexdigest()

def bundle_manifest(path):
    files=[path] if path.is_file() else sorted(p for p in path.rglob("*") if p.is_file())
    require(bool(files),"empty plugin bundle")
    return [{"name":p.name if path.is_file() else p.relative_to(path).as_posix(),
             "size":p.stat().st_size,"sha256":sha(p)} for p in files]

def rms(x):
    require(len(x)>0,"empty measurement window")
    return math.sqrt(math.fsum(v*v for v in x)/len(x))

def records(log,tag):
    return [json.loads(line[len(tag)+1:]) for line in log.splitlines() if line.startswith(tag+" ")]

def run_host(host,plugin,klass,rate,block,folder,label,plan=None):
    env=dict(os.environ,REA_PLUGIN_CLASS=klass)
    env.pop("REA_PARAMETER_PLAN",None)
    if plan is not None:
        p=folder/(label+".json")
        p.write_text(json.dumps(plan,indent=2),encoding="utf-8")
        env["REA_PARAMETER_PLAN"]=str(p)
    wav=folder/(label+".wav")
    require(not wav.exists(),"output already exists")
    result=subprocess.run([str(host),str(plugin),"effect",str(rate),str(block),str(wav)],
                          env=env,capture_output=True,encoding="utf-8",errors="replace",timeout=90)
    (folder/(label+".txt")).write_text(result.stdout+"\n"+result.stderr,encoding="utf-8")
    require(result.returncode==0,"host failed: "+label+" "+result.stderr[-1000:])
    require(wav.is_file(),"missing output WAV")
    return result.stdout,wav

def execute(a):
    host=a.host.resolve(strict=True)
    plugin=a.plugin.resolve(strict=True)
    require(host.is_file(),"host executable must be a file")
    folder=a.output.resolve()
    require(not folder.exists(),"output directory must not exist")
    folder.mkdir(parents=True)
    original=bundle_manifest(plugin)
    host_hash=sha(host)
    report=dict(schema="rea-parameter-capture-v1",scope="authorized effect only; not commercial equivalence",
                rate=a.rate,block=a.block,host_sha256=host_hash,plugin_files=original,
                captures=[],status="failed")
    try:
        log,wav=run_host(host,plugin,a.klass,a.rate,a.block,folder,"baseline")
        chosen,params=inventory(log)
        baseline,base_rms,base_hash=read_float_wave(wav,a.rate)
        indices=list(a.index)
        for name in a.name:
            matches=[p["index"] for p in params if p["name"]==name]
            require(len(matches)==1,"missing or ambiguous name: "+name)
            indices+=matches
        plan=build(log,indices,a.rate,a.limit)
        require(bool(plan["captures"]),"no eligible captures")
        report.update(selected_class=chosen,baseline_sha256=base_hash,baseline_rms=base_rms,
                      plan=plan,baseline_log_sha256=sha(folder/"baseline.txt"))
        (folder/"sweep-plan.json").write_text(json.dumps(plan,indent=2),encoding="utf-8")
        lo,mid,hi=a.rate//10,a.rate//2,9*a.rate//10
        base_before=rms(baseline[2*lo:2*(mid-a.rate//10)])
        base_after=rms(baseline[2*(mid+a.rate//10):2*hi])
        for row in plan["captures"]:
            stem=row["id"]
            capture_log,capture=run_host(host,plugin,a.klass,a.rate,a.block,folder,stem,row["plan"])
            selected,initial=inventory(capture_log)
            require(selected==chosen and initial==params,"fresh instance inventory changed")
            events=records(capture_log,"PARAMETER_CHANGE")
            require(len(events)==2,"missing parameter event")
            for event,wanted in zip(events,[row["plan"]["initial"][0],row["plan"]["events"][0]]):
                require(event["sample"]==wanted.get("sample",0) and event["index"]==wanted["index"],
                        "wrong event identity")
                require(abs(event["requested"]-wanted["value"])<1e-6,"wrong requested value")
                require(math.isfinite(event["readback"]) and 0<=event["readback"]<=1,"invalid readback")
            signal,total,digest=read_float_wave(capture,a.rate)
            before=rms(signal[2*lo:2*(mid-a.rate//10)])
            after=rms(signal[2*(mid+a.rate//10):2*hi])
            delta=rms([x-y for x,y in zip(signal[2*(mid+a.rate//10):2*hi],baseline[2*(mid+a.rate//10):2*hi])])
            report["captures"].append(dict(id=stem,index=row["index"],name=row["name"],target=row["target"],
                events=events,rms=total,rms_before=before,rms_after=after,baseline_before=base_before,
                baseline_after=base_after,delta_rms_after=delta,wav_sha256=digest,
                log_sha256=sha(folder/(stem+".txt")),plan_sha256=sha(folder/(stem+".json"))))
        require(sha(host)==host_hash and bundle_manifest(plugin)==original,"host or plugin changed during capture")
        if a.reference_gain:
            require(len(indices)==1 and next(p for p in params if p["index"]==indices[0])["name"]=="Gain",
                    "reference gain assertion requires only Gain")
            ordered=sorted(report["captures"],key=lambda r:r["target"])
            require(len(ordered)>=3,"insufficient reference sweep")
            require(all(abs(r["events"][-1]["readback"]-r["target"])<1e-5 for r in ordered),"gain readback mismatch")
            require(all(x["rms_after"]<y["rms_after"] for x,y in zip(ordered,ordered[1:])),"gain response not increasing")
            require(ordered[-1]["rms_after"]>ordered[0]["rms_after"]*2,"gain response too small")
        report["status"]="passed"
    except Exception as e:
        report["error"]=str(e)
        raise
    finally:
        (folder/"sweep-report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    print(json.dumps({"status":report["status"],"captures":len(report["captures"]),
                      "selected_class":report["selected_class"]}))

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--host",type=Path,required=True)
    p.add_argument("--plugin",type=Path,required=True)
    p.add_argument("--class",dest="klass",required=True)
    p.add_argument("--output",type=Path,required=True)
    p.add_argument("--index",type=int,action="append",default=[])
    p.add_argument("--name",action="append",default=[])
    p.add_argument("--rate",type=int,choices=[44100,48000],default=44100)
    p.add_argument("--block",type=int,choices=[128,512],default=128)
    p.add_argument("--limit",type=int,default=16)
    p.add_argument("--reference-gain",action="store_true")
    a=p.parse_args()
    if not a.index and not a.name: p.error("select parameters explicitly")
    execute(a)
if __name__=="__main__": main()

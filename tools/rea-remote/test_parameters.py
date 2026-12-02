"""Validate real VST3 parameter readback and audio response using public AGain."""
import argparse
import json
import math
import os
from pathlib import Path
import struct
import subprocess

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def run(host, plugin, evidence, label, plan, expected_success):
    plan_path=evidence/(label+"-plan.json")
    plan_path.write_text(json.dumps(plan),encoding="utf-8")
    output=evidence/(label+".wav")
    env=dict(os.environ,REA_PLUGIN_CLASS="AGain VST3",REA_PARAMETER_PLAN=str(plan_path.resolve()))
    p=subprocess.run([str(host),str(plugin),"effect","44100","128",str(output)],env=env,capture_output=True,text=True,timeout=90)
    (evidence/(label+".txt")).write_text(p.stdout+"\n"+p.stderr,encoding="utf-8")
    require((p.returncode==0)==expected_success,label+" unexpected exit: "+p.stderr)
    require(output.exists()==expected_success,label+" unexpected WAV output")
    return p.stdout,output

def read_records(log,tag):
    return [json.loads(line[len(tag)+1:]) for line in log.splitlines() if line.startswith(tag+" ")]

def rms(raw,lo,hi):
    values=[v[0] for v in struct.iter_unpack("<f",raw[lo*8:hi*8])]
    require(all(math.isfinite(x) for x in values),"nonfinite samples")
    return math.sqrt(math.fsum(x*x for x in values)/len(values))

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--host",type=Path,required=True)
    p.add_argument("--plugin",type=Path,required=True)
    p.add_argument("--evidence",type=Path,required=True)
    a=p.parse_args()
    a.evidence.mkdir(parents=True,exist_ok=True)
    plan={"initial":[{"name":"Gain","value":0.2}],"events":[{"sample":22051,"name":"Gain","value":0.8}]}
    log,wav=run(a.host,a.plugin,a.evidence,"automation",plan,True)
    initial,final=read_records(log,"PARAMETERS_INITIAL"),read_records(log,"PARAMETERS_FINAL")
    require(len(initial)==len(final)==1,"missing parameter snapshots")
    gain=[x for x in initial[0] if x["name"]=="Gain"]
    require(len(gain)==1 and gain[0]["automatable"],"gain inventory missing")
    changes=read_records(log,"PARAMETER_CHANGE")
    require([x["sample"] for x in changes]==[0,22051],"unexpected scheduled positions")
    require(all(x["index"]==gain[0]["index"] for x in changes),"wrong parameter")
    require(all(abs(x["readback"]-v)<1e-5 for x,v in zip(changes,[0.2,0.8])),"parameter readback mismatch")
    require(abs(final[0][gain[0]["index"]]["value"]-0.8)<1e-5,"final gain mismatch")
    data=wav.read_bytes()
    require(data[:4]==b"RIFF" and data[48:52]==b"data" and len(data)==56+44100*8,"invalid native WAV")
    before,after=rms(data[56:],4410,17640),rms(data[56:],26460,39690)
    require(before>1e-7 and after>before*2,"gain change did not produce expected audio response")
    bad=[
        ("invalid-range",{"initial":[{"name":"Gain","value":1.1}]}),
        ("invalid-name",{"initial":[{"name":"no_such_parameter","value":0.5}]}),
        ("invalid-position",{"events":[{"sample":44100,"name":"Gain","value":0.5}]}),
        ("duplicate-event",{"initial":[{"name":"Gain","value":0.2},{"name":"Gain","value":0.8}]}),
    ]
    for label,plan in bad:
        run(a.host,a.plugin,a.evidence,label,plan,False)
    report=dict(scope="real AGain VST3 public reference only",initial=initial[0],changes=changes,final=final[0],rms_before=before,rms_after=after,ratio=after/before,negative_cases=len(bad),status="passed")
    (a.evidence/"parameter-audit.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    print(json.dumps(report,indent=2))

if __name__=="__main__":
    main()

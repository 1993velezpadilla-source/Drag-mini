"""Test independent sidechain WAV routing with the SDK AGain SideChain reference."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import wave

def require(ok, why):
    if not ok:
        raise RuntimeError(why)

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def probe(path, rate, channels, frequencies, amplitudes, frames=None):
    n=rate if frames is None else frames
    data=bytearray()
    for i in range(n):
        for f,a in zip(frequencies,amplitudes):
            data.extend(struct.pack("<h",round(a*32767*math.sin(2*math.pi*f*i/rate))))
    with wave.open(str(path),"wb") as w:
        w.setparams((channels,2,rate,0,"NONE","not compressed"))
        w.writeframes(data)

def read_output(path, rate):
    b=path.read_bytes()
    require(b[:4]==b"RIFF" and b[8:12]==b"WAVE" and b[48:52]==b"data","invalid RIFF")
    require(struct.unpack_from("<HHI",b,20)==(3,2,rate) and len(b)==56+8*rate,"invalid output format")
    x=[v[0] for v in struct.iter_unpack("<f",b[56:])]
    require(all(math.isfinite(v) for v in x),"nonfinite capture")
    return x

def record(log, tag):
    rows=[json.loads(s[len(tag)+1:]) for s in log.splitlines() if s.startswith(tag+" ")]
    require(len(rows)==1,"missing "+tag)
    return rows[0]

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--host",type=Path,required=True)
    p.add_argument("--plugin",type=Path,required=True)
    p.add_argument("--evidence",type=Path,required=True)
    a=p.parse_args()
    out=a.evidence.resolve()
    out.mkdir(parents=True)
    rows=[]
    for rate in (44100,48000):
        for block in (128,512):
            folder=out/f"{rate}-{block}"
            folder.mkdir()
            dry,quiet,key,bad,short,stereo=(folder/(n+".wav") for n in ("dry","quiet","key","wrong-rate","short","stereo-key"))
            probe(dry,rate,2,[1000,700],[.1,.08])
            probe(quiet,rate,1,[400],[0])
            probe(key,rate,1,[400],[.04])
            probe(bad,48000 if rate==44100 else 44100,1,[400],[.04],rate)
            probe(short,rate,1,[400],[.04],rate-1)
            probe(stereo,rate,2,[400,500],[.04,.04])
            originals={f:digest(f) for f in (dry,quiet,key,bad,short,stereo)}
            plan=folder/"plan.json"
            plan.write_text(json.dumps({"initial":[{"name":"Gain","value":.8}]}),encoding="utf-8")
            def run(label,side,ok,klass="AGain SideChain VST3"):
                env=dict(os.environ,REA_PLUGIN_CLASS=klass,REA_PARAMETER_PLAN=str(plan))
                env.pop("REA_SIDECHAIN_WAV",None)
                if side is not None:
                    env["REA_SIDECHAIN_WAV"]=str(side)
                wav=folder/(label+".wav")
                r=subprocess.run([str(a.host.resolve()),str(a.plugin.resolve()),"effect",str(rate),str(block),str(wav),str(dry)],env=env,capture_output=True,text=True,timeout=90)
                (folder/(label+".log")).write_text(r.stdout+"\n"+r.stderr,encoding="utf-8")
                require((r.returncode==0)==ok and wav.exists()==ok,"unexpected "+label+" result")
                if not ok:
                    require("FAIL " in r.stderr,"missing failure diagnostic")
                    return None
                buses=record(r.stdout,"BUSES_CONFIGURED")
                aux=[b for b in buses if b["input"] and b["index"]==1]
                require(len(aux)==1 and aux[0]["enabled"] and aux[0]["channels"]==1,"auxiliary routing not active")
                require("external_input=1 sidechain_channels=1" in r.stdout,"missing route evidence")
                return read_output(wav,rate)
            y0=run("quiet-render",quiet,True)
            y1=run("active-render",key,True)
            # The public SDK reference mixes the mono auxiliary into both
            # main channels. Recover gain from the quiet capture and check
            # the independently supplied key, not merely nonzero output.
            with wave.open(str(dry),"rb") as w:
                x=[v[0]/32768 for v in struct.iter_unpack("<h",w.readframes(rate))]
            with wave.open(str(key),"rb") as w:
                k=[v[0]/32768 for v in struct.iter_unpack("<h",w.readframes(rate))]
            ratios=[]
            for ch in (0,1):
                main=x[ch::2]
                zero=y0[ch::2]
                active=y1[ch::2]
                gain=math.fsum(v*w for v,w in zip(main,zero))/math.fsum(v*v for v in main)
                require(gain>.01,"silent main reference")
                error=math.sqrt(math.fsum((v-w-gain*q)**2 for v,w,q in zip(active,zero,k))/rate)
                require(error<2e-5,"auxiliary signal does not match known reference transfer")
                ratios.append({"channel":ch,"main_gain":gain,"sidechain_residual_rms":error})
            run("reject-rate",bad,False)
            run("reject-length",short,False)
            run("reject-layout",stereo,False)
            run("reject-no-aux",key,False,"AGain VST3")
            require(all(digest(f)==h for f,h in originals.items()),"probe mutated")
            rows.append({"rate":rate,"block":block,"channels":ratios,"negative_cases":4,
                         "dry_sha256":originals[dry],"key_sha256":originals[key],
                         "quiet_output_sha256":digest(folder/"quiet-render.wav"),
                         "active_output_sha256":digest(folder/"active-render.wav")})
            print("PASS independent mono sidechain",rate,block,flush=True)
    (out/"sidechain-report.json").write_text(json.dumps({"scope":"public SDK AGain SideChain reference only; stereo auxiliary path not qualified","status":"passed","captures":rows},indent=2),encoding="utf-8")
if __name__=="__main__":
    main()

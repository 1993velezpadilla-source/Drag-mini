"""Audit REA native-host reference captures. No commercial binaries needed."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import tempfile

CASES = [(kind, rate, block) for kind in ("effect", "instrument")
         for rate in (44100, 48000) for block in (128, 512)]

def check(ok, message):
    if not ok:
        raise ValueError(message)

def read_float_wave(path, rate):
    b = path.read_bytes()
    check(len(b) >= 12 and b[:4] == b"RIFF" and b[8:12] == b"WAVE", "invalid RIFF/WAVE")
    check(struct.unpack_from("<I", b, 4)[0] == len(b) - 8, "RIFF size mismatch")
    chunks = {}
    pos = 12
    while pos < len(b):
        check(pos + 8 <= len(b), "truncated chunk header")
        name, size = struct.unpack_from("<4sI", b, pos)
        pos += 8
        check(pos + size <= len(b), "truncated chunk payload")
        if name in (b"fmt ", b"data", b"fact"):
            check(name not in chunks, "duplicate critical chunk")
            chunks[name] = b[pos:pos+size]
        pos += size + (size & 1)
    check(pos == len(b), "invalid chunk alignment")
    check(b"fmt " in chunks and b"data" in chunks, "missing audio chunks")
    fmt = chunks[b"fmt "]
    check(len(fmt) >= 16, "short fmt")
    check(struct.unpack_from("<HHIIHH",fmt) == (3, 2, rate, rate*8, 8, 32),
          "expected stereo IEEE float32 at declared rate")
    raw = chunks[b"data"]
    check(len(raw) == rate*8, "expected exactly one second")
    if b"fact" in chunks:
        check(len(chunks[b"fact"]) >= 4 and struct.unpack_from("<I",chunks[b"fact"])[0] == rate, "fact frame count mismatch")
    samples = [s[0] for s in struct.iter_unpack("<f", raw)]
    check(all(math.isfinite(x) for x in samples), "nonfinite sample")
    rms = math.sqrt(math.fsum(x*x for x in samples)/len(samples))
    check(rms > 1e-6, "silent audio")
    return samples, rms, hashlib.sha256(b).hexdigest()

def tone_amplitude(samples, channel, freq, rate, lo, hi):
    xs = samples[2*lo+channel:2*hi:2]
    real = math.fsum(x*math.cos(2*math.pi*freq*(i+lo)/rate) for i,x in enumerate(xs))
    imag = math.fsum(x*math.sin(2*math.pi*freq*(i+lo)/rate) for i,x in enumerate(xs))
    return 2*math.hypot(real,imag)/len(xs)

def audit(folder):
    rows = []
    for kind, rate, block in CASES:
        stem = f"{kind}-{rate}-{block}"
        row = dict(kind=kind,rate=rate,block=block,status="failed")
        try:
            samples,rms,digest = read_float_wave(folder/(stem+".wav"),rate)
            log = (folder/(stem+".txt")).read_text(encoding="utf-8-sig",errors="replace")
            match = re.search(r"PASS sample_rate=(\d+) block=(\d+) rms=([0-9.eE+-]+) latency=(\d+)",log)
            check(match is not None, "missing native host PASS record")
            check((int(match[1]),int(match[2]))==(rate,block),"wrong rate/block in log")
            check(math.isclose(float(match[3]),rms,rel_tol=1e-5,abs_tol=1e-8),"RMS log mismatch")
            if kind=="effect":
                # Verify preservation of the two input frequencies in the public gain reference.
                a = tone_amplitude(samples,0,1000,rate,rate//5,4*rate//5)
                c = tone_amplitude(samples,1,700,rate,rate//5,4*rate//5)
                check(a>1e-5 and c>1e-5,"expected reference tones absent")
                row.update(left_1000_hz=a,right_700_hz=c)
            else:
                # MIDI note-on occurs at 0.05 s, note-off at 0.55 s.
                held = samples[2*(rate//5):2*(rate*45//100)]
                pre = samples[:2*(rate//25)]
                held_rms=math.sqrt(math.fsum(x*x for x in held)/len(held))
                pre_rms=math.sqrt(math.fsum(x*x for x in pre)/len(pre))
                check(held_rms>1e-5 and held_rms>pre_rms*5,"no clear MIDI-triggered audio")
                row.update(held_rms=held_rms,pre_rms=pre_rms)
            row.update(status="passed",rms=rms,sha256=digest,latency_samples=int(match[4]))
        except (OSError,ValueError,struct.error,OverflowError) as exc:
            row["error"]=str(exc)
        rows.append(row)
    return dict(scope="public reference effect and instrument; not commercial equivalence",
                cases=rows,passed=sum(r["status"]=="passed" for r in rows),expected=len(CASES))

def self_test():
    def make_wave(path,rate,frames):
        raw=b"".join(struct.pack("<ff",.1*math.sin(2*math.pi*1000*i/rate),.08*math.sin(2*math.pi*700*i/rate)) for i in range(frames))
        fmt=struct.pack("<HHIIHH",3,2,rate,rate*8,8,32)
        body=b"WAVEfmt "+struct.pack("<I",len(fmt))+fmt+b"data"+struct.pack("<I",len(raw))+raw
        path.write_bytes(b"RIFF"+struct.pack("<I",len(body))+body)
    with tempfile.TemporaryDirectory() as d:
        p=Path(d)/"a.wav"
        make_wave(p,44100,44100)
        s,rms,_=read_float_wave(p,44100)
        check(abs(rms-math.sqrt((.1**2+.08**2)/4))<1e-7,"RMS")
        check(abs(tone_amplitude(s,0,1000,44100,0,44100)-.1)<1e-7,"tone")
        for mode in ("wrong_rate","truncated","wrong_frames","nonfinite"):
            make_wave(p,44100,44099 if mode=="wrong_frames" else 44100)
            if mode=="truncated": p.write_bytes(p.read_bytes()[:-1])
            if mode=="nonfinite":
                data=bytearray(p.read_bytes());struct.pack_into("<f",data,44,float("nan"));p.write_bytes(data)
            try:
                read_float_wave(p,48000 if mode=="wrong_rate" else 44100)
            except ValueError:
                pass
            else:
                raise AssertionError(mode+" accepted")
    print("6/6 synthetic audit checks PASS; no plugin execution")

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--self-test",action="store_true")
    p.add_argument("--evidence",type=Path)
    a=p.parse_args()
    if a.self_test: self_test(); return
    if a.evidence is None: p.error("--evidence is required")
    report=audit(a.evidence)
    (a.evidence/"independent-audit.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    print(json.dumps(report,indent=2))
    raise SystemExit(0 if report["passed"]==report["expected"] else 1)
if __name__=="__main__": main()

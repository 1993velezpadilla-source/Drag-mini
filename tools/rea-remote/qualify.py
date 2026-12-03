"""REA remote reference qualification; use only authorized plugin paths."""
import argparse, hashlib, json, pathlib, platform, sys
PROFILES = {
    "eq": ["frequency", "phase", "dynamic_eq"],
    "dynamics": ["gain_curve", "attack", "release", "sidechain"],
    "pitch": ["pitch_tracking", "latency", "transitions"],
    "space": ["impulse", "decay", "stereo"],
    "distortion": ["harmonics", "gain_curve", "aliasing"],
    "instrument": ["midi_note", "velocity", "polyphony", "release"],
    "utility": ["gain", "phase", "routing", "bypass"],
    "restoration": ["noise", "transients", "latency"],
}
# Planned profiles are not implemented test suites in this qualification script.
FORMATS = {
    ".vst3": ("VST3", ("Windows", "Linux", "Darwin"), "pedalboard"),
    ".component": ("AUv2", ("Darwin",), "pedalboard"),
    ".dll": ("VST2 candidate", ("Windows",), None),
    ".vst": ("VST2 candidate", ("Darwin", "Linux"), None),
    ".clap": ("CLAP", ("Windows", "Linux", "Darwin"), None),
    ".lv2": ("LV2", ("Linux", "Darwin", "Windows"), None),
    ".aaxplugin": ("AAX", ("Windows", "Darwin"), None),
    ".appex": ("AUv3 candidate", ("Darwin",), None),
}
def route(path, system):
    fmt, systems, adapter = FORMATS.get(path.suffix.lower(), ("unknown", (), None))
    return {"format": fmt, "platform": system, "adapter": adapter,
            "status": "candidate" if adapter and system in systems else "unsupported"}
def self_test():
    cases = [("x.vst3","Windows","candidate"),("x.VST3","Linux","candidate"),
             ("x.vst3","Darwin","candidate"),("x.component","Darwin","candidate"),
             ("x.component","Windows","unsupported"),("x.dll","Windows","unsupported"),
             ("x.clap","Windows","unsupported"),("x.lv2","Linux","unsupported"),
             ("x.aaxplugin","Windows","unsupported"),("x.appex","Darwin","unsupported"),
             ("x.wav","Windows","unsupported"),("x.vst3","Android","unsupported")]
    for p,s,want in cases:
        assert route(pathlib.Path(p),s)["status"] == want,(p,s)
    print("12/12 routing checks PASS (not host tests)")
def bundle_manifest(path):
    files = [path] if path.is_file() else sorted(p for p in path.rglob("*") if p.is_file())
    return [{"name":p.name if path.is_file() else p.relative_to(path).as_posix(),
             "size":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()} for p in files]
def qualify(args):
    import numpy as np
    import pedalboard as pb
    import soundfile as sf
    path=pathlib.Path(args.plugin).resolve(strict=True)
    output=pathlib.Path(args.output)
    output.mkdir(parents=True,exist_ok=True)
    report={"scope":"public reference host qualification; no commercial plugin equivalence",
            "route":route(path,platform.system()),"platform":platform.platform(),
            "host_version":pb.__version__,"kind":args.kind,"files":bundle_manifest(path),
            "captures":[],"status":"failed"}
    try:
        if report["route"]["status"]!="candidate":
            raise RuntimeError("No implemented adapter for this format/platform")
        if not report["files"]:
            raise RuntimeError("Empty plugin bundle")
        # Try normal bundle first. For Windows VST3, record module-path fallback independently.
        candidates=[path]
        if platform.system()=="Windows" and path.is_dir() and path.suffix.lower()==".vst3":
            candidates += sorted(p for p in path.rglob("*.vst3") if p.is_file())
        errors=[]
        selected=None
        for candidate in candidates:
            try:
                fx=pb.load_plugin(str(candidate), initialization_timeout=30)
                selected=candidate
                break
            except Exception as e:
                errors.append({"candidate":str(candidate),"error":str(e)})
        report["load_attempt_errors"]=errors
        if selected is None:
            raise RuntimeError("All plugin load attempts failed")
        report["selected_path"]=str(selected)
        for rate in (44100,48000):
            for block in (128,512):
                fx=pb.load_plugin(str(selected),initialization_timeout=30)
                if args.kind=="instrument":
                    assert fx.is_instrument and not fx.is_effect
                    midi=[(bytes([0x90,60,100]),0.05),(bytes([0x80,60,0]),0.55)]
                    y=fx.process(midi,duration=1.0,sample_rate=rate,num_channels=2,buffer_size=block,reset=True)
                else:
                    assert fx.is_effect and not fx.is_instrument
                    t=np.arange(rate,dtype=np.float64)/rate
                    x=np.stack([0.1*np.sin(2*np.pi*1000*t),0.08*np.sin(2*np.pi*700*t)]).astype(np.float32)
                    y=fx.process(x,rate,buffer_size=block,reset=True)
                y=np.asarray(y,dtype=np.float32)
                assert y.ndim==2 and y.shape[0]==2 and y.shape[1]==rate, y.shape
                assert np.isfinite(y).all()
                rms=float(np.sqrt(np.mean(y*y,dtype=np.float64)))
                assert rms>1e-6,"silent reference output"
                wav=output/f"{args.kind}-{rate}-{block}.wav"
                sf.write(wav,y.T,rate,subtype="FLOAT")
                report["captures"].append(dict(rate=rate,buffer=block,rms=rms,
                    frames=y.shape[1],sha256=hashlib.sha256(wav.read_bytes()).hexdigest(),
                    parameters={k:float(v.raw_value) for k,v in fx.parameters.items()}))
        report["status"]="passed"
    except Exception as exc:
        report["error"]=str(exc)
        raise
    finally:
        (output/"qualification.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
def main():
    p=argparse.ArgumentParser()
    p.add_argument("--self-test",action="store_true")
    p.add_argument("--plugin")
    p.add_argument("--kind",choices=["effect","instrument"])
    p.add_argument("--output",default="evidence")
    a=p.parse_args()
    if a.self_test: self_test(); return
    if not a.plugin or not a.kind: p.error("--plugin and --kind are required")
    qualify(a)
if __name__=="__main__": main()

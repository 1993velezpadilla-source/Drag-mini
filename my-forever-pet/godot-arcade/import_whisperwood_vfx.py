"""A41.5: commercial CC0 Kenney mask intake, offline game resources.
Run at build time only. Retain upstream archive hash and per-file hashes.
"""
import argparse, hashlib, io, json, math, pathlib, re, stat, time, urllib.request, urllib.parse, zipfile
import urllib.error
from PIL import Image

PAGE="https://kenney.nl/assets/particle-pack"
URL="https://kenney.nl/media/pages/assets/particle-pack/f8fe0f8cb8-1677578741/kenney_particle-pack.zip"
LIMIT=64*1024*1024
def digest(data): return hashlib.sha256(data).hexdigest()
def validate_archive(data):
    if len(data)>LIMIT: raise ValueError("Archive size limit")
    if not zipfile.is_zipfile(io.BytesIO(data)): raise ValueError("Response is not a ZIP archive")
    return data

def fetch(attempts=3):
    last=None
    for attempt in range(attempts):
        try:
            req=urllib.request.Request(URL,headers={"User-Agent":"KindriaAssetBuild/1.1","Accept":"application/zip, application/octet-stream, */*"})
            with urllib.request.urlopen(req,timeout=90) as response:
                u=urllib.parse.urlparse(response.geturl())
                if u.scheme!="https" or u.hostname not in ("kenney.nl","www.kenney.nl"):
                    raise ValueError("Unapproved download host")
                data=response.read(LIMIT+1)
            return validate_archive(data)
        except (OSError, ValueError) as exc:
            last=exc
            print("KINDRIA_A41_DOWNLOAD_RETRY attempt="+str(attempt+1)+" reason="+type(exc).__name__,flush=True)
            if attempt+1<attempts: time.sleep(2**attempt)
    raise RuntimeError("Kenney archive unavailable after retries") from last

def prepare_original(dest):
    """Original deterministic test masks; not Kenney assets or artistic parity."""
    size=128
    rows=[]
    outputs={}
    for role in ("smoke","spark","glow"):
        im=Image.new("RGB",(size,size))
        pixels=[]
        for y in range(size):
            for x in range(size):
                u=(x+.5)*2/size-1
                v=(y+.5)*2/size-1
                r=math.hypot(u,v)
                edge=max(0.0,1.0-r)
                if role=="smoke":
                    value=edge**1.4*(.82+.18*math.cos(11*u+4*v)*math.sin(9*v-3*u))
                elif role=="spark":
                    value=max(edge**4, max(0.0,1-abs(u)*12)*max(0.0,1-abs(v))**3,
                              max(0.0,1-abs(v)*12)*max(0.0,1-abs(u))**3)
                    value*=max(0.0,min(1.0,(1-r)*5))
                else:
                    value=edge**2
                q=round(255*max(0,min(1,value)))
                pixels.append((q,q,q))
        im.putdata(pixels)
        out=io.BytesIO()
        im.save(out,format="PNG",optimize=True)
        blob=out.getvalue()
        outputs[role+".png"]=blob
        rows.append({"role":role,"file":role+".png","sha256":digest(blob),"dimensions":[size,size]})
    dest.mkdir(parents=True,exist_ok=False)
    for name,blob in outputs.items(): (dest/name).write_bytes(blob)
    (dest/"LICENSE.txt").write_text("Original Kindria test masks. Project-owned generated assets; no third-party source.\n")
    manifest={"source":"Kindria procedural test masks","author":"Kindria","license":"Project-owned","fallback":True,"files":rows}
    (dest/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("KINDRIA_A41_ORIGINAL_TEST_MASKS_PASS masks=3 fallback=true",flush=True)

def prepare(data,dest):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        entries=z.infolist()
        if len(entries)>1000 or sum(i.file_size for i in entries)>256*1024*1024:
            raise ValueError("Archive expansion limit")
        licenses=[]
        candidates={}
        for entry in entries:
            name=pathlib.PurePosixPath(entry.filename)
            if name.is_absolute() or ".." in name.parts or "\\" in entry.filename or stat.S_ISLNK(entry.external_attr>>16):
                raise ValueError("Unsafe archive member")
            if entry.is_dir(): continue
            if "license" in name.name.lower() and entry.file_size<65536:
                licenses.append(z.read(entry).decode("utf-8",errors="replace"))
            if name.suffix.lower()!=".png": continue
            key=name.stem.lower()
            if key in candidates:
                # Prefer highest-resolution duplicate, deterministically.
                if candidates[key].file_size>=entry.file_size: continue
            candidates[key]=entry
        notice="\n".join(licenses)
        if not re.search(r"cc0|creative commons zero",notice,re.I): raise ValueError("Missing CC0 notice")
        rows=[]
        outputs={}
        for role,pattern in (("smoke",r"^smoke"),("spark",r"^(spark|star)"),("glow",r"^(light|circle|flare)")):
            names=sorted(k for k in candidates if re.search(pattern,k))
            if not names: raise ValueError("No candidates for "+role+"; available: "+str(sorted(candidates)))
            entry=candidates[names[0]]
            raw=z.read(entry)
            with Image.open(io.BytesIO(raw)) as im:
                if max(im.size)>2048 or min(im.size)<32: raise ValueError("Unexpected mask dimensions")
                rgba=im.convert("RGBA")
                alpha=rgba.getchannel("A")
                if alpha.getextrema()==(255,255): alpha=rgba.convert("L")
                if alpha.getextrema()[0]==alpha.getextrema()[1]: raise ValueError("Uniform mask")
                # Red-channel opacity texture: no baked colors or sprite animation.
                mask=alpha.convert("RGB")
                mask.thumbnail((512,512),Image.Resampling.LANCZOS)
                out=io.BytesIO();mask.save(out,format="PNG",optimize=True)
                outputs[role+".png"]=out.getvalue()
                rows.append({"role":role,"source_member":entry.filename,"source_sha256":digest(raw),"file":role+".png","sha256":digest(outputs[role+".png"]),"dimensions":list(mask.size)})
        dest.mkdir(parents=True,exist_ok=False)
        for name,blob in outputs.items(): (dest/name).write_bytes(blob)
        (dest/"LICENSE.txt").write_text(notice)
        manifest={"source":PAGE,"archive_url":URL,"archive_sha256":digest(data),"license":"CC0-1.0","author":"Kenney","files":rows}
        (dest/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
        print("KINDRIA_A41_MASKS_PASS masks="+str(len(rows)),flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination",type=pathlib.Path)
    parser.add_argument("--archive",type=pathlib.Path,help="Previously obtained official ZIP; same validation applies")
    parser.add_argument("--allow-original-test-fallback",action="store_true",help="Debug only; never claims CC0 import success")
    args=parser.parse_args()
    try:
        if args.archive:
            with args.archive.open("rb") as handle: data=validate_archive(handle.read(LIMIT+1))
        else:
            data=fetch()
    except RuntimeError:
        if not args.allow_original_test_fallback: raise
        prepare_original(args.destination)
    else:
        prepare(data,args.destination)


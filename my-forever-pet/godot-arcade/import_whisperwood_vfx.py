"""A41.5: commercial CC0 Kenney mask intake, offline game resources.
Run at build time only. Retain upstream archive hash and per-file hashes.
"""
import hashlib, io, json, pathlib, re, stat, sys, urllib.request, urllib.parse, zipfile
from PIL import Image, ImageChops

PAGE="https://kenney.nl/assets/particle-pack"
URL="https://kenney.nl/media/pages/assets/particle-pack/f8fe0f8cb8-1677578741/kenney_particle-pack.zip"
LIMIT=64*1024*1024
def digest(data): return hashlib.sha256(data).hexdigest()
def fetch():
    req=urllib.request.Request(URL,headers={"User-Agent":"KindriaAssetBuild/1.0"})
    with urllib.request.urlopen(req,timeout=90) as response:
        u=urllib.parse.urlparse(response.geturl())
        if u.scheme!="https" or u.hostname not in ("kenney.nl","www.kenney.nl"):
            raise ValueError("Unapproved download host")
        data=response.read(LIMIT+1)
    if len(data)>LIMIT: raise ValueError("Archive size limit")
    return data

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
    prepare(fetch(),pathlib.Path(sys.argv[1]))

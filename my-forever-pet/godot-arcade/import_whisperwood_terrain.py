"""A35.11: prepare CC0 PBR forest floor textures for mobile review.
Uses official Poly Haven API, source size/MD5 checks and SHA256 provenance.
No displacement geometry, runtime downloads, or changes to game files.
"""
import hashlib, json, pathlib, sys
from PIL import Image
from import_whisperwood_polyhaven import fetch, save_record

SOURCES={"path":"forest_floor","moss":"forest_leaves_02","litter":"forrest_ground_01"}
ROLES=("diff","nor_gl","rough","ao")
OUT_EDGE={"diff":1024,"nor_gl":512,"rough":512,"ao":512}

def choose(meta,role):
    group=meta[role]["1k"]
    for extension in ("png","jpg"):
        if extension in group:
            return extension,group[extension]
    raise ValueError("No supported 1K map: "+role)

def main():
    root=pathlib.Path(sys.argv[1]).resolve()
    root.mkdir(parents=True,exist_ok=False)
    raw=root/"source"
    mobile=root/"mobile"
    raw.mkdir();mobile.mkdir()
    rows=[]
    for name,asset in SOURCES.items():
        meta=json.loads(fetch("https://api.polyhaven.com/files/"+asset,2*1024*1024,{"api.polyhaven.com"}))
        maps={}
        for role in ROLES:
            ext,entry=choose(meta,role)
            record=save_record(raw,name+"_"+role+"."+ext,entry,12*1024*1024)
            p=raw/record["file"]
            with Image.open(p) as src:
                src.load()
                assert src.width==src.height==1024,(asset,role,src.size)
                im=src.convert("L" if role in ("rough","ao") else "RGB")
                im.thumbnail((OUT_EDGE[role],OUT_EDGE[role]),Image.Resampling.LANCZOS)
                # Keep the OpenGL normal map in linear RGB; do not invert Y.
                if role=="nor_gl":
                    import numpy as np
                    v=np.asarray(im,dtype=np.float32)/127.5-1
                    n=np.linalg.norm(v,axis=2,keepdims=True)
                    v=v/np.maximum(n,1e-6)
                    im=Image.fromarray(np.clip(np.rint((v+1)*127.5),0,255).astype(np.uint8),"RGB")
                if role=="diff":
                    path=mobile/(name+"_albedo.jpg")
                    im.save(path,quality=90,optimize=True,subsampling=0)
                else:
                    path=mobile/(name+"_"+role+".png")
                    im.save(path,optimize=True)
                maps[role]={"file":path.name,"dimensions":list(im.size),"bytes":path.stat().st_size,"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"source":record}
        rows.append({"id":name,"asset":asset,"source_page":"https://polyhaven.com/a/"+asset,"license":"CC0-1.0","maps":maps})
        print("KINDRIA_A35_TERRAIN",name,asset,"maps",len(maps),flush=True)
    size=sum(m["bytes"] for r in rows for m in r["maps"].values())
    assert size<=12*1024*1024,size
    report={"license_page":"https://polyhaven.com/license","candidate_only":True,"active_gameplay":False,"total_bytes":size,"materials":rows}
    (mobile/"manifest.json").write_text(json.dumps(report,indent=2)+"\n")
    print("KINDRIA_A35_TERRAIN_PASS materials=3 maps=12 bytes="+str(size),flush=True)

if __name__=="__main__":
    main()

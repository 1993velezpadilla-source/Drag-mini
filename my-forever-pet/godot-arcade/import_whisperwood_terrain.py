"""A35.11: prepare CC0 PBR forest floor textures for mobile review.
Uses official Poly Haven API, source size/MD5 checks and SHA256 provenance.
No displacement geometry, runtime downloads, or changes to game files.
"""
import hashlib, json, pathlib, sys
from PIL import Image
from import_whisperwood_polyhaven import fetch, save_record

SOURCES={"path":"forest_leaves_04","moss":"forest_leaves_02","litter":"forrest_ground_01"}
ROLES=("diff","nor_gl","rough","ao")
SOURCE_EDGE=4096
SOURCE_KEY="4k"
OUT_EDGE={role:SOURCE_EDGE for role in ROLES}
PAYLOAD_LIMIT=400*1024*1024

# Poly Haven API uses display names (Diffuse, Rough, AO) for some
# maps and technical names (nor_gl) for others. Never use DX normals.
ALIASES={"diff":("Diffuse","diff","diffuse","albedo","base_color"),
         "nor_gl":("nor_gl","Normal (GL)","normal_gl"),
         "rough":("Rough","rough","roughness"),
         "ao":("AO","ao","ambient_occlusion","ambient occlusion")}

def choose(meta,role):
    if not isinstance(meta,dict):
        raise ValueError("Unexpected Poly Haven metadata type")
    keys={key.casefold():key for key in meta}
    for alias in ALIASES[role]:
        key=keys.get(alias.casefold())
        if key is None or not isinstance(meta[key],dict):
            continue
        group=meta[key].get(SOURCE_KEY,{})
        if not isinstance(group,dict):
            continue
        for extension in ("png","jpg"):
            entry=group.get(extension)
            if isinstance(entry,dict) and {"url","md5","size"}<=entry.keys():
                return extension,entry
    raise ValueError(f"No supported 4K map {role}; available keys: {sorted(meta)}")

def verify_selector():
    entry={"url":"https://example.invalid/map.png","md5":"0"*32,"size":1}
    fixture={k:{SOURCE_KEY:{"png":entry}} for k in ("Diffuse","nor_gl","Rough","AO")}
    for role in ROLES:
        assert choose(fixture,role)==("png",entry)
        assert choose({role:{SOURCE_KEY:{"jpg":entry}}},role)==("jpg",entry)
    for bad in ({"nor_dx":fixture["nor_gl"]},{"Normal":fixture["nor_gl"]},{}):
        try:
            choose(bad,"nor_gl")
        except ValueError:
            pass
        else:
            raise AssertionError("Accepted non-OpenGL or absent normal map")
    print("KINDRIA_A35_TERRAIN_SELECTOR_PASS",flush=True)

def main():
    verify_selector()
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
            try:
                ext,entry=choose(meta,role)
            except ValueError as error:
                raise ValueError(f"{asset}: {error}") from error
            record=save_record(raw,name+"_"+role+"."+ext,entry,120*1024*1024)
            p=raw/record["file"]
            with Image.open(p) as src:
                src.load()
                assert src.width==src.height==SOURCE_EDGE,(asset,role,src.size)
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
    assert size<=PAYLOAD_LIMIT,size
    report={"license_page":"https://polyhaven.com/license","candidate_only":True,"active_gameplay":False,"total_bytes":size,"source_edge":SOURCE_EDGE,"materials":rows}
    (mobile/"manifest.json").write_text(json.dumps(report,indent=2)+"\n")
    print("KINDRIA_A35_TERRAIN_PASS materials=3 maps=12 bytes="+str(size),flush=True)

if __name__=="__main__":
    main()

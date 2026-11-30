"""Development-only Poly Haven CC0 asset intake; no live API calls in the game.
Downloads 1K glTF source and published dependencies, recording hashes.
"""
import hashlib, json, pathlib, re, sys, urllib.request, urllib.parse
from import_whisperwood_cc0 import validate_uri

IDS=("root_cluster_01","tree_stump_02","rock_moss_set_01")
LIMIT=80*1024*1024
AGENT="Kindria-Whisperwood-DevAssetIntake/1.0"
LICENSE="https://polyhaven.com/license"
def fetch(url,limit,allowed):
    u=urllib.parse.urlparse(url)
    assert u.scheme=="https" and u.hostname in allowed and not u.username and not u.password,url
    request=urllib.request.Request(url,headers={"User-Agent":AGENT})
    with urllib.request.urlopen(request,timeout=90) as r:
        final=urllib.parse.urlparse(r.geturl())
        assert final.scheme=="https" and final.hostname in allowed
        data=r.read(limit+1)
        assert len(data)<=limit,"Download exceeds budget"
    return data
def safe_path(root,name):
    p=pathlib.PurePosixPath(name)
    assert not p.is_absolute() and ".." not in p.parts and "\\" not in name and ":" not in name
    path=root.joinpath(*p.parts)
    assert path.resolve().is_relative_to(root.resolve())
    return path
def save_record(root,name,entry,budget):
    assert isinstance(entry,dict) and "url" in entry and "md5" in entry and "size" in entry
    size=int(entry["size"])
    assert 0<size<=budget
    data=fetch(entry["url"],size,{"dl.polyhaven.org","cdn.polyhaven.com","dl.polyhaven.com"})
    assert len(data)==size and hashlib.md5(data).hexdigest()==entry["md5"].lower()
    p=safe_path(root,name)
    p.parent.mkdir(parents=True,exist_ok=True)
    assert not p.exists()
    p.write_bytes(data)
    return {"file":name,"url":entry["url"],"bytes":size,"md5":entry["md5"],"sha256":hashlib.sha256(data).hexdigest()}
def main():
    out=pathlib.Path(sys.argv[1]).resolve()
    root=out/"data"
    root.mkdir(parents=True,exist_ok=False)
    manifest={"author":"Poly Haven contributors","license":"CC0-1.0","license_page":LICENSE,"api_terms":"https://polyhaven.com/our-api","assets":{},"tree_candidates":{}}
    for asset in IDS:
        meta=json.loads(fetch("https://api.polyhaven.com/files/"+asset,2*1024*1024,{"api.polyhaven.com"}))
        entry=meta["gltf"]["1k"]["gltf"]
        model_name=urllib.parse.unquote(urllib.parse.urlparse(entry["url"]).path.rsplit("/",1)[-1])
        assert model_name.endswith(".gltf")
        dest=root/asset
        dest.mkdir()
        records=[save_record(dest,model_name,entry,LIMIT)]
        for name,dep in sorted(entry.get("include",{}).items()):
            records.append(save_record(dest,name,dep,LIMIT-sum(r["bytes"] for r in records)))
        model=dest/model_name
        doc=json.loads(model.read_text())
        for item in doc.get("buffers",[])+doc.get("images",[]):
            if "uri" in item:validate_uri(item["uri"],dest,model)
        manifest["assets"][asset]={"page":"https://polyhaven.com/a/"+asset,"resolution":"1k","files":records}
        manifest["tree_candidates"][asset]=str(model.relative_to(root))
        print("KINDRIA_POLYHAVEN_ASSET",asset,"files",len(records),"bytes",sum(r["bytes"] for r in records),flush=True)
    (out/"provenance.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("KINDRIA_POLYHAVEN_INTAKE_PASS",len(IDS),flush=True)
if __name__=="__main__":
    main()

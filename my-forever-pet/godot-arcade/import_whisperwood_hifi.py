"""A36 high-fidelity tree intake. Retain actual source geometry and maps.
No automatic decimation, texture resizing, or production activation.
"""
import json,pathlib,sys,urllib.parse
from import_whisperwood_polyhaven import fetch,save_record,LICENSE
from import_whisperwood_cc0 import validate_uri
IDS=("jacaranda_tree","tree_small_02")
LIMIT=768*1024*1024
root=pathlib.Path(sys.argv[1]).resolve()
root.mkdir(parents=True,exist_ok=False)
manifest={"license":"CC0-1.0","license_page":LICENSE,"author":"Poly Haven contributors","assets":{},"tree_candidates":{}}
for asset in IDS:
    meta=json.loads(fetch("https://api.polyhaven.com/files/"+asset,2*1024*1024,{"api.polyhaven.com"}))
    entry=meta["gltf"]["2k"]["gltf"]
    name=urllib.parse.unquote(urllib.parse.urlparse(entry["url"]).path.rsplit("/",1)[-1])
    assert name.endswith(".gltf")
    dest=root/"data"/asset
    dest.mkdir(parents=True)
    records=[save_record(dest,name,entry,LIMIT)]
    for rel,dep in sorted(entry.get("include",{}).items()):
        records.append(save_record(dest,rel,dep,LIMIT-sum(r["bytes"] for r in records)))
    model=dest/name
    doc=json.loads(model.read_text())
    for item in doc.get("buffers",[])+doc.get("images",[]):
        if "uri" in item:validate_uri(item["uri"],dest,model)
    manifest["assets"][asset]={"page":"https://polyhaven.com/a/"+asset,"resolution":"2k","files":records}
    manifest["tree_candidates"][asset]=str(model.relative_to(root/"data"))
    print("KINDRIA_A36_HIFI_SOURCE",asset,"bytes",sum(r["bytes"] for r in records),flush=True)
(root/"provenance.json").write_text(json.dumps(manifest,indent=2)+"\n")
print("KINDRIA_A36_HIFI_INTAKE_PASS",len(IDS),flush=True)

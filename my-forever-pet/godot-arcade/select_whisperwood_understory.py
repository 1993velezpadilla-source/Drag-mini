"""Choose actual CC0 Standard glTF plant models by source inventory, not guessed paths.
Run after verified Quaternius intake; output a separate conversion manifest.
"""
import json,pathlib,re,sys
from import_whisperwood_cc0 import normalized,validate_uri

source=pathlib.Path(sys.argv[1]).resolve()
out=pathlib.Path(sys.argv[2]).resolve()
assert not out.exists()
manifest=json.loads((source/"provenance.json").read_text())
assert manifest["license"]=="CC0-1.0"
root=source/"data"
patterns={
 "fern":r"fern",
 "flower":r"flower|daisy|rose|tulip|blossom|lavender",
 "shrub":r"bush|shrub|hedge",
 "fungus":r"mushroom|fungus|toadstool",
 "grass":r"grass|clover|plant|leaf|leaves",
}
caps={"fern":4,"flower":6,"shrub":4,"fungus":4,"grass":4}
families={k:[] for k in patterns}
inventory=[]
for p in sorted(root.rglob("*.gltf")):
 name=normalized(p.stem)
 inventory.append(str(p.relative_to(root)))
 for family,pattern in patterns.items():
  if re.search(pattern,name) and not re.search(r"tree|pine|rock|log|stump",name):
   families[family].append(p)
   break
selected={}
classification={}
for family,paths in families.items():
 for i,p in enumerate(paths[:caps[family]],1):
  key="under_"+family+str(i)
  doc=json.loads(p.read_text())
  for item in doc.get("buffers",[])+doc.get("images",[]):
   if "uri" in item:validate_uri(item["uri"],root,p)
  selected[key]=str(p.relative_to(root))
  classification[key]=family
print("KINDRIA_A35_PLANT_INVENTORY",json.dumps(inventory),flush=True)
print("KINDRIA_A35_PLANT_FAMILIES",json.dumps({k:len(v) for k,v in families.items()}),flush=True)
assert len(selected)>=6 and len(set(classification.values()))>=2,("insufficient plant candidates",classification)
out.mkdir(parents=True)
(out/"data").symlink_to(root,target_is_directory=True)
manifest["tree_candidates"]=selected
manifest["plant_families"]=classification
manifest["source_inventory"]=inventory
(out/"provenance.json").write_text(json.dumps(manifest,indent=2)+"\n")
print("KINDRIA_A35_PLANT_SELECT_PASS",len(selected),flush=True)

"""Pack certified CC0 terrain maps for the debug Godot review.
Red = roughness, green = ambient occlusion; retain source maps and provenance.
"""
import hashlib,json,pathlib,shutil,sys
from PIL import Image

def main():
    root,dest=map(pathlib.Path,sys.argv[1:])
    manifest=json.loads((root/"manifest.json").read_text())
    assert {r["id"] for r in manifest["materials"]}=={"path","moss","litter"}
    dest.mkdir(parents=True,exist_ok=False)
    output=[]
    for row in manifest["materials"]:
        assert row["license"]=="CC0-1.0"
        family=row["id"]
        maps=row["maps"]
        for role,record in maps.items():
            path=root/record["file"]
            assert hashlib.sha256(path.read_bytes()).hexdigest()==record["sha256"]
        for role in ("diff","nor_gl"):
            name=maps[role]["file"]
            shutil.copyfile(root/name,dest/name)
        with Image.open(root/maps["rough"]["file"]) as rough, Image.open(root/maps["ao"]["file"]) as ao:
            edge=int(manifest.get("source_edge",512))
            assert rough.size==ao.size==(edge,edge)
            for role in ("diff","nor_gl"):
                with Image.open(root/maps[role]["file"]) as image:
                    if "source_edge" in manifest:assert image.size==(edge,edge)
            packed=Image.merge("RGB",(rough.convert("L"),ao.convert("L"),Image.new("L",rough.size,0)))
            packed.save(dest/(family+"_surface.png"),optimize=True)
        for file in sorted(dest.glob(family+"_*")):
            output.append({"file":file.name,"bytes":file.stat().st_size,"sha256":hashlib.sha256(file.read_bytes()).hexdigest()})
    assert len(output)==9
    size=sum(r["bytes"] for r in output)
    assert size<=100*1024*1024,size
    (dest/"manifest.json").write_text(json.dumps({"source":manifest,"files":output,"candidate_only":True},indent=2)+"\n")
    print(f"KINDRIA_A35_TERRAIN_PACK_PASS maps=9 bytes={size}")

if __name__=="__main__":
    main()

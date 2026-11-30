"""A35.3: reduce embedded texture sizes without altering tree geometry or materials.
Usage: /usr/bin/python3 optimize_whisperwood_glb.py RAW_CANDIDATES MOBILE_CANDIDATES
Requires Pillow. All non-image buffer views are copied byte-for-byte.
"""
import hashlib
import io
import json
import pathlib
import struct
import sys
from PIL import Image

MAX_EDGE=512
HERO_EDGE=1024
MAX_FILE=6*1024*1024

def digest(data):
    return hashlib.sha256(data).hexdigest()

def unpack_glb(raw):
    magic,version,length=struct.unpack_from("<4sII",raw)
    assert (magic,version,length)==(b"glTF",2,len(raw))
    jlen,jtype=struct.unpack_from("<I4s",raw,12)
    assert jtype==b"JSON"
    doc=json.loads(raw[20:20+jlen])
    offset=20+jlen
    blen,btype=struct.unpack_from("<I4s",raw,offset)
    assert btype==b"BIN\0" and offset+8+blen==len(raw)
    return doc,raw[offset+8:]

def pack_glb(doc,blob):
    encoded=json.dumps(doc,separators=(",",":"),ensure_ascii=True).encode()
    encoded+=b" "*((-len(encoded))%4)
    blob+=b"\0"*((-len(blob))%4)
    length=12+8+len(encoded)+8+len(blob)
    return struct.pack("<4sII",b"glTF",2,length)+struct.pack("<I4s",len(encoded),b"JSON")+encoded+struct.pack("<I4s",len(blob),b"BIN\0")+blob

def optimize(raw,hero=False):
    doc,blob=unpack_glb(raw)
    assert len(doc["buffers"])==1 and "uri" not in doc["buffers"][0]
    views=doc.get("bufferViews",[])
    assert all(v.get("buffer",0)==0 and not v.get("extensions") for v in views)
    image_views={}
    base_images=set()
    for material in doc.get("materials",[]):
        base=material.get("pbrMetallicRoughness",{}).get("baseColorTexture")
        if base:
            texture=doc["textures"][base["index"]]
            if "source" in texture:
                base_images.add(texture["source"])
    for i,img in enumerate(doc.get("images",[])):
        assert "bufferView" in img and "uri" not in img
        assert img.get("mimeType") in ("image/png","image/jpeg")
        view=img["bufferView"]
        assert view not in image_views, "Unexpected shared image buffer view"
        image_views[view]=(i,img["mimeType"])
    for accessor in doc.get("accessors",[]):
        assert accessor.get("bufferView",-1) not in image_views
        sparse=accessor.get("sparse",{})
        for k in ("indices","values"):
            assert sparse.get(k,{}).get("bufferView",-1) not in image_views
    result=bytearray()
    images=[]
    geometry_hash=hashlib.sha256()
    for index,view in enumerate(views):
        start=view.get("byteOffset",0)
        length=view["byteLength"]
        chunk=blob[start:start+length]
        assert len(chunk)==length
        if index in image_views:
            img_id,mime=image_views[index]
            edge=HERO_EDGE if hero and img_id in base_images else MAX_EDGE
            with Image.open(io.BytesIO(chunk)) as original:
                original.load()
                size=original.size
                # Preserve opacity and original encoding; keep data maps lossless
                # when they were originally PNG. No changes to UVs or glTF roles.
                image=original.convert("RGBA" if "A" in original.getbands() or "transparency" in original.info else "RGB")
                image.thumbnail((edge,edge),Image.Resampling.LANCZOS)
                encoded=io.BytesIO()
                if mime=="image/jpeg":
                    image.convert("RGB").save(encoded,format="JPEG",quality=88,optimize=True,subsampling=0)
                else:
                    image.save(encoded,format="PNG",optimize=True)
                new=encoded.getvalue()
                # Avoid making a small original larger.
                if image.size!=size or len(new)<len(chunk):
                    chunk=new
                images.append({"image":img_id,"source_size":list(size),"size":list(image.size),"bytes":len(chunk),"cap":edge})
        else:
            geometry_hash.update(chunk)
        result.extend(b"\0"*((-len(result))%4))
        view["byteOffset"]=len(result)
        view["byteLength"]=len(chunk)
        result.extend(chunk)
    doc["buffers"][0]["byteLength"]=len(result)
    out=pack_glb(doc,bytes(result))
    check,check_blob=unpack_glb(out)
    copied=hashlib.sha256()
    for i,v in enumerate(check["bufferViews"]):
        start=v.get("byteOffset",0)
        chunk=check_blob[start:start+v["byteLength"]]
        assert len(chunk)==v["byteLength"]
        if i in image_views:
            with Image.open(io.BytesIO(chunk)) as im:
                im.load()
                assert max(im.size)<=next(row["cap"] for row in images if row["image"]==image_views[i][0])
        else:
            copied.update(chunk)
    assert copied.digest()==geometry_hash.digest()
    assert len(out)<=MAX_FILE,("mobile candidate too large",len(out))
    return out,images,geometry_hash.hexdigest()

def main():
    src,dst=map(pathlib.Path,sys.argv[1:3])
    dst.mkdir(parents=True,exist_ok=True)
    manifest=json.loads((src/"trees.json").read_text())
    original_bytes=0
    optimized_bytes=0
    for row in manifest["candidates"]:
        raw=(src/row["file"]).read_bytes()
        assert digest(raw)==row["sha256"]
        cooked,images,geometry=optimize(raw,row["id"] in ("commontree1","commontree2"))
        (dst/row["file"]).write_bytes(cooked)
        original_bytes+=len(raw)
        optimized_bytes+=len(cooked)
        row.update({"raw_bytes":len(raw),"raw_sha256":row["sha256"],"bytes":len(cooked),"sha256":digest(cooked),"geometry_sha256":geometry,"images":images})
        print("KINDRIA_A35_TEXTURE",row["id"],"raw",len(raw),"mobile",len(cooked),"images",len(images),flush=True)
    manifest["texture_optimization"]={"max_edge":MAX_EDGE,"hero_base_edge":HERO_EDGE,"original_bytes":original_bytes,"optimized_bytes":optimized_bytes,"geometry_preserved":True}
    assert optimized_bytes<original_bytes
    (dst/"trees.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("KINDRIA_A35_TEXTURE_PASS raw=",original_bytes," mobile=",optimized_bytes,flush=True)
if __name__=="__main__":
    main()

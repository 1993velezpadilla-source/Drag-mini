"""Reconstruct the exact uploaded candidate archive and validate each GLB."""
import hashlib,json,struct,sys,zipfile,io,shutil
from pathlib import Path
src,dst=map(Path,sys.argv[1:3])
pack=src/'wall-kit-source'
m=json.loads((pack/'manifest.json').read_text())
raw=b''.join((pack/p).read_bytes() for p in m['parts'])
assert len(raw)==4233418==m['bytes']
assert hashlib.sha256(raw).hexdigest()==m['sha256']=='47d1e38cf0c98cc0f1a9457f3d0884b61ee1eaf8c3e9037e96ad8af499589b62'
ev=json.loads((src/'mobile-candidate-evidence-v07.json').read_text())
expected={x['file']:x for x in ev['models']}
assert len(expected)==7
assets=dst/'assets'
assets.mkdir(parents=True,exist_ok=True)
images={'textures/basecolor.jpg','textures/orm.jpg','textures/normal.png'}
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    assert z.testzip() is None
    for name in sorted(set(expected)|images):
        p=assets/name
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(z.read('mobile-candidates/'+name))
    for n,e in expected.items():
        data=(assets/n).read_bytes()
        assert hashlib.sha256(data).hexdigest()==e['sha256'],n
        assert struct.unpack_from('<4sII',data)==(b'glTF',2,len(data)),n
        size,kind=struct.unpack_from('<II',data,12)
        assert kind==0x4e4f534a
        doc=json.loads(data[20:20+size])
        prims=[p for mesh in doc['meshes'] for p in mesh['primitives']]
        assert all({'POSITION','NORMAL','TEXCOORD_0'}<=set(p['attributes']) for p in prims)
        assert sum(doc['accessors'][p['indices']]['count']//3 for p in prims)==e['triangles']
        assert {i['uri'] for i in doc['images']}==images
        assert all('material' in p for p in prims)
        print('MODEL_VERIFIED',n,e['triangles'])
assert sum(e['triangles'] for e in expected.values())==220477
(assets/'asset-manifest.json').write_text(json.dumps(ev))
print('KINDRIA_CANDIDATE_ARCHIVE_PASS models=7 triangles=220477')

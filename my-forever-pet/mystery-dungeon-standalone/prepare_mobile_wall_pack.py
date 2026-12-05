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

# Report vertical geometry distribution before attempting destructive mesh edits.
# The source archive and all imported assets remain byte-identical.
from collections import Counter
audit={}
for name in sorted(expected):
    data=(assets/name).read_bytes()
    size=struct.unpack_from('<I',data,12)[0]
    doc=json.loads(data[20:20+size])
    binary=data[28+size:]
    def positions(index):
        a=doc['accessors'][index]
        v=doc['bufferViews'][a['bufferView']]
        assert a['componentType']==5126 and a['type']=='VEC3'
        start=v.get('byteOffset',0)+a.get('byteOffset',0)
        stride=v.get('byteStride',12)
        return [struct.unpack_from('<fff',binary,start+i*stride) for i in range(a['count'])]
    parts=[]
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            verts=positions(p['attributes']['POSITION'])
            lo=min(v[1] for v in verts)
            hi=max(v[1] for v in verts)
            span=max(hi-lo,1e-9)
            bands=Counter(min(9,int((v[1]-lo)/span*10)) for v in verts)
            parts.append({'vertices':len(verts),'local_y_min':lo,'local_y_max':hi,
                          'vertical_deciles':[bands[i] for i in range(10)],
                          'material':p['material']})
    audit[name]={'parts':parts,'nodes':doc.get('nodes',[])}
    print('WALL_GEOMETRY_AUDIT',name,json.dumps(parts,separators=(',',':')))
(dst/'wall-geometry-audit.log').write_text(json.dumps(audit,indent=2))
print('KINDRIA_WALL_GEOMETRY_AUDIT_PASS models=7')

# Evaluate candidate cuts without changing the original geometry.
# Count triangles crossing each plane: these require actual clipping,
# not deletion by centroid, to avoid introducing visible gaps.
for name in sorted(expected):
    data=(assets/name).read_bytes()
    size=struct.unpack_from('<I',data,12)[0]
    doc=json.loads(data[20:20+size])
    binary=data[28+size:]
    for mesh in doc['meshes']:
        for p in mesh['primitives']:
            verts=positions(p['attributes']['POSITION'])
            a=doc['accessors'][p['indices']]
            v=doc['bufferViews'][a['bufferView']]
            fmt={5121:'B',5123:'H',5125:'I'}[a['componentType']]
            width=struct.calcsize('<'+fmt)
            start=v.get('byteOffset',0)+a.get('byteOffset',0)
            indices=[struct.unpack_from('<'+fmt,binary,start+i*v.get('byteStride',width))[0] for i in range(a['count'])]
            lo=min(q[1] for q in verts)
            hi=max(q[1] for q in verts)
            spans=[(min(verts[k][1] for k in indices[i:i+3]),max(verts[k][1] for k in indices[i:i+3])) for i in range(0,len(indices),3)]
            cuts=[]
            for fraction in (.20,.25,.30,.65,.70,.75):
                plane=lo+(hi-lo)*fraction
                cuts.append({'fraction':fraction,'crossing':sum(a<plane<b for a,b in spans)})
            print('WALL_CUT_CANDIDATES',name,json.dumps(cuts))
print('KINDRIA_WALL_CUT_AUDIT_PASS')

"""Fail closed: only exact measured Tripo GLBs are accepted."""
import hashlib,json,struct,sys
from pathlib import Path
root=Path(sys.argv[1] if len(sys.argv)>1 else '.').resolve()
assets=root/'assets'
expected={"corner_concave.glb":"9f7f2eefaa269a5aa6f55b314e895933c88728c4040a2e5eeaeaa71da3974694","corner_convex_a.glb":"0e0d118008605e1fde5d4490dbc19342ceec3af3b1a42b0090fa2406c11a79e5","corner_convex_b.glb":"51c0236d174e6dc0cec0010f8ba56784c0e50d202b6a2128cd1682f180d28345","straight_long.glb":"d3bbb4366799bb07a74f82dc0efaa1eb981e849578d7c5da27a470016ed6ef36","straight_roots.glb":"47683af39d99f382eede79434919855fbc9d881364c8c87281203dc1b2a5eac1","straight_short.glb":"1e3cdc59d3ab3825b09bbd7e04157ac6aff63c658b36b0769dc5d15503a00b98","straight_tall.glb":"2062d41f1cebb999c5c0f3543e0fa77863a345964011c28614ff4e2f46e85250"}
r=json.loads((assets/'asset-manifest.json').read_text())
assert r['geometry_unchanged'] is True
assert {x['file'] for x in r['models']}==set(expected) and len(r['models'])==7
cal=json.loads((root/'socket-calibration-v04.json').read_text())
assert {x+'.glb' for x in cal['models']}==set(expected)
assert {x['file'] for x in r['textures']}=={'textures/basecolor.jpg','textures/orm.jpg','textures/normal.png'}
for row in r['models']+r['textures']:
    p=assets/row['file']; raw=p.read_bytes()
    assert len(raw)==row['bytes'] and hashlib.sha256(raw).hexdigest()==row['sha256'],p
    if p.suffix=='.glb':
        assert row['sha256']==expected[p.name],p
        assert struct.unpack_from('<4sII',raw)==(b'glTF',2,len(raw)),p
        n,kind=struct.unpack_from('<II',raw,12); assert kind==0x4e4f534a
        doc=json.loads(raw[20:20+n])
        tris=sum(doc['accessors'][prim['indices']]['count']//3 for m in doc['meshes'] for prim in m['primitives'])
        assert tris==row['triangles'] and tris>100000,p
        assert {i['uri'] for i in doc['images']}=={x['file'] for x in r['textures']}
        assert all((assets/i['uri']).is_file() for i in doc['images'])
assert sum(x['triangles'] for x in r['models'])==2543578
print('KINDRIA_REAL_ASSET_PREFLIGHT_PASS models=7 textures=3 triangles=2543578')

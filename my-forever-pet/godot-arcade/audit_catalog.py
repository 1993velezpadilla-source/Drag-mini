"""Independent glTF technical inventory, never equivalent to artistic approval."""
import json, hashlib, struct, math, sys, os
from pathlib import Path
root=Path(sys.argv[1]); metrics=json.loads((root/'mesh-metrics.json').read_text())
out={}
def embedded_image_size(doc,data,texture_info,bin_start):
 tex=doc['textures'][texture_info['index']]
 image=doc['images'][tex['source']]
 view=doc['bufferViews'][image['bufferView']]
 start=bin_start+view.get('byteOffset',0)
 raw=memoryview(data)[start:start+view['byteLength']]
 assert len(raw)==view['byteLength'] and len(raw)>=24
 if raw[:8].tobytes()==b'\x89PNG\r\n\x1a\n':
  assert raw[12:16].tobytes()==b'IHDR'
  return struct.unpack_from('>II',raw,16)
 if raw[:2].tobytes()==b'\xff\xd8':
  i=2
  while i+4<=len(raw):
   assert raw[i]==255
   while i<len(raw) and raw[i]==255:i+=1
   marker=raw[i];i+=1
   if marker in (0xd8,0xd9,0x01) or 0xd0<=marker<=0xd7:continue
   length=struct.unpack_from('>H',raw,i)[0]
   assert length>=2 and i+length<=len(raw)
   if marker in (0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf):
    h,w=struct.unpack_from('>HH',raw,i+3);return w,h
   i+=length
 raise AssertionError('Unsupported embedded image')
assert set(metrics)=={p.stem for p in root.glob('*.glb')}
for name,m in sorted(metrics.items()):
 p=root/(name+'.glb');data=p.read_bytes()
 assert struct.unpack('<4sII',data[:12])==(b'glTF',2,len(data)),name
 size,kind=struct.unpack_from('<I4s',data,12);assert kind==b'JSON',name
 g=json.loads(data[20:20+size])
 access=g['accessors']; mats=g.get('materials',[]);count=0;bounds=[]
 assert mats and g.get('meshes'),name
 for mesh in g['meshes']:
  for prim in mesh['primitives']:
   assert prim.get('mode',4)==4 and 0<=prim.get('material',-1)<len(mats),name
   pos=access[prim['attributes']['POSITION']]
   assert pos['type']=='VEC3' and pos['count']>0,name
   lo,hi=pos['min'],pos['max']
   assert all(math.isfinite(v) for v in lo+hi) and all(a<=b for a,b in zip(lo,hi)),name
   bounds.append((lo,hi))
   n=access[prim['indices']]['count'] if 'indices' in prim else pos['count']
   assert n%3==0 and n>0,name
   count+=n//3
 assert count==m['triangles'] and count<=m['triangle_cap'],(name,count,m)
 # Only the shared stairs asset may use the premium single-material budget
 # outside the forest namespace. It embeds the same 4K limestone as the
 # authored forest. Keep every other non-forest asset at the old ceiling.
 woods_materials={'weathered olive limestone','forest layered stone','weathered roots','deep moss'}
 premium_materials={mat.get('name') for mat in mats}&woods_materials
 if name=='dungeon_stairs':
  assert premium_materials=={'weathered olive limestone'},(name,premium_materials)
 limit=192_000_000 if name.startswith('dungeon_forest_') else 48_000_000 if name=='dungeon_stairs' else 24_000_000
 assert len(data)==m['bytes'] and len(data)<limit,(name,len(data),limit)
 # Woods PBR contract: independently check actual embedded resolution,
 # including the shared stairs, instead of reducing authored texture size.
 texture_edges=[]
 if name.startswith('dungeon_forest_') or name=='dungeon_stairs':
  expected=int(os.environ.get('KINDRIA_WOODS_TEXTURE_EDGE','4096'))
  assert expected in (1024,2048,3072,4096)
  bin_length,bin_kind=struct.unpack_from('<I4s',data,20+size)
  assert bin_kind==b'BIN\x00' and 28+size+bin_length<=len(data)
  bin_start=28+size
  for mat in mats:
   if mat.get('name') not in woods_materials:continue
   pbr=mat.get('pbrMetallicRoughness',{})
   for prop in ('baseColorTexture','metallicRoughnessTexture'):
    assert prop in pbr,(name,mat.get('name'),prop)
   assert 'normalTexture' in mat,(name,mat.get('name'),'normalTexture')
   for info in (pbr['baseColorTexture'],pbr['metallicRoughnessTexture'],mat['normalTexture']):
    dims=embedded_image_size(g,data,info,bin_start)
    assert dims==(expected,expected),(name,mat.get('name'),dims,expected)
    texture_edges.append(dims[0])
 if name=='dungeon_stairs':
  assert len(texture_edges)==3,(name,texture_edges)
 for im in g.get('images',[]):
  assert 'bufferView' in im and 0<=im['bufferView']<len(g['bufferViews']),name
 for buf in g.get('buffers',[]): assert 'uri' not in buf,name
 low=[min(b[0][i] for b in bounds) for i in range(3)]
 high=[max(b[1][i] for b in bounds) for i in range(3)]
 out[name]={'sha256':hashlib.sha256(data).hexdigest(),'triangles':count,'cap':m['triangle_cap'],'bytes':len(data),'byte_cap':limit,'materials':len(mats),'images':len(g.get('images',[])),'verified_woods_texture_edges':texture_edges,'mesh_local_bounds':[low,high],'technical_pass':True,'art_approved':False,'android_approved':False}
 print('PET_GLTF_AUDIT_PASS',name,count,len(mats))
(root/'catalog-audit.json').write_text(json.dumps({'assets':out,'count':len(out),'scope':'technical validation only; no visual or device approval'},indent=2))

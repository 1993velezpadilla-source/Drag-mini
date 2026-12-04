// Exact original source; no procedural substitutes.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { MeshoptDecoder } from 'meshoptimizer';

const root = path.dirname(new URL(import.meta.url).pathname);
const output = process.argv[2];
if (!output) throw Error('Specify output directory');
const source = Buffer.concat(['part-000.bin','part-001.bin'].map(p=>fs.readFileSync(path.join(root,p))));
const sha = crypto.createHash('sha256').update(source).digest('hex');
if (source.length !== 41643944 || sha !== '50565dabb278fe405e2be71920906bb724775d6386b046517d85d696d7bec8b4')
  throw Error('Source does not match original user GLB');
if (source.readUInt32LE(0)!==0x46546c67 || source.readUInt32LE(4)!==2 || source.readUInt32LE(8)!==source.length) throw Error('Invalid GLB');
const n=source.readUInt32LE(12);
if (source.readUInt32LE(16)!==0x4e4f534a || source.readUInt32LE(24+n)!==0x004e4942) throw Error('Missing GLB chunks');
const doc=JSON.parse(source.subarray(20,20+n).toString());
const bin=source.subarray(28+n);
if (doc.meshes.length!==1 || doc.meshes[0].primitives.length!==1 || doc.accessors[3].count!==14918466) throw Error('Unexpected source geometry');
await MeshoptDecoder.ready;
fs.mkdirSync(output,{recursive:true});
let offset=0;
const chunks=[];
for (const view of doc.bufferViews) {
  const e=view.extensions?.EXT_meshopt_compression;
  let data;
  if(e){
    if(e.buffer!==0 || e.byteOffset+e.byteLength>bin.length) throw Error('Invalid compressed range');
    data=Buffer.alloc(e.count*e.byteStride);
    MeshoptDecoder.decodeGltfBuffer(data,e.count,e.byteStride,bin.subarray(e.byteOffset,e.byteOffset+e.byteLength),e.mode,e.filter??'NONE');
    if(data.length!==view.byteLength) throw Error('Decoded length mismatch');
    delete view.extensions.EXT_meshopt_compression;
    if(!Object.keys(view.extensions).length) delete view.extensions;
  }else{
    if(view.buffer!==0) throw Error('Unexpected source buffer');
    data=bin.subarray(view.byteOffset??0,(view.byteOffset??0)+view.byteLength);
    if(data.length!==view.byteLength) throw Error('Invalid buffer view range');
  }
  const pad=(4-offset%4)%4;
  if(pad){chunks.push(Buffer.alloc(pad));offset+=pad;}
  view.buffer=0;view.byteOffset=offset;chunks.push(data);offset+=data.length;
}
doc.buffers=[{uri:'decoded.bin',byteLength:offset}];
for(const key of ['extensionsUsed','extensionsRequired']) doc[key]=doc[key].filter(x=>x!=='EXT_meshopt_compression');
fs.writeFileSync(path.join(output,'decoded.bin'),Buffer.concat(chunks));
fs.writeFileSync(path.join(output,'decoded.gltf'),JSON.stringify(doc));
console.log('TRIPO_SOURCE_SHA256_PASS',sha,'triangles',doc.accessors[3].count/3);

// Offline test fixture and Android adapter. No network dependencies.
window.labStatus="ready";
window.labCapture=null;
window.labDownload=null;
window.loadLabModel=function(){
  window.__3dhModels.length=0;
  const json=JSON.stringify({asset:{version:"2.0",generator:"HAYUYA offline fixture"},scene:0,scenes:[{nodes:[0]}],nodes:[{mesh:0}],meshes:[{primitives:[{attributes:{POSITION:0}}]}],buffers:[{byteLength:36}],bufferViews:[{buffer:0,byteLength:36,target:34962}],accessors:[{bufferView:0,componentType:5126,count:3,type:"VEC3",min:[0,0,0],max:[1,1,0]}]});
  // Valid JSON chunk padded above the original hook's 50 KiB cutoff.
  const size=53248;const total=12+8+size+8+36;
  const bytes=new Uint8Array(total);const v=new DataView(bytes.buffer);
  v.setUint32(0,0x46546c67,true);v.setUint32(4,2,true);v.setUint32(8,total,true);
  v.setUint32(12,size,true);v.setUint32(16,0x4e4f534a,true);
  bytes.fill(32,20,20+size);bytes.set(new TextEncoder().encode(json),20);
  const p=20+size;v.setUint32(p,36,true);v.setUint32(p+4,0x004e4942,true);
  [0,0,0,1,0,0,0,1,0].forEach((x,i)=>v.setFloat32(p+8+i*4,x,true));
  const u=URL.createObjectURL(new Blob([bytes],{type:"model/gltf-binary"}));
  URL.revokeObjectURL(u);
  return total;
};
window.labCaptureModel=async function(){
  window.labCapture=null;
  await scan3DHResources();
  window.labCapture=models3DH().map(m=>({size:m.size,source:m.source}));
};
window.labPrepareDownload=async function(){
  window.labDownload=null;
  const item=window.__3dhModels.at(-1);
  if(!item||item.size>4*1024*1024){window.labDownload="ERROR";return;}
  // Invoke the user's original function in the isolated lab. Android handles saving separately.
  download3DH();
  const reader=new FileReader();
  reader.onload=()=>{window.labDownload=String(reader.result).split(",")[1]||"ERROR";};
  reader.onerror=()=>{window.labDownload="ERROR";};
  reader.readAsDataURL(item.blob);
};

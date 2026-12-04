// User-provided GLB_HOOK_V2, formatting normalized.
// Loaded ONLY in the offline LabActivity; never injected into third-party pages.
(() => {
if (window.__GLB_HOOK_V2__) {
console.log("[3DH] Hook already installed.");
return;
}
window.__GLB_HOOK_V2__ = true;
window.__3dhModels = [];
const MAGIC_GLB = 0x46546c67;
function isGLBBuffer(buf) {
try {
if (!buf || buf.byteLength < 12) return false;
return new DataView(buf).getUint32(0, true) === MAGIC_GLB;
} catch { return false; }
}
function registerModel(source, blob, url = null) {
const sizeMB = (blob.size / 1024 / 1024).toFixed(2);
const item = {source, blob, url, size:blob.size,sizeMB,time:new Date().toISOString()};
window.__3dhModels.push(item);
console.log("%c[3DH] MODEL CAPTURED","color:#00ff88;font-weight:bold;font-size:14px",{source,sizeMB:sizeMB+" MB",type:blob.type,url});
return item;
}
const originalCreateObjectURL = URL.createObjectURL.bind(URL);
URL.createObjectURL = function(obj) {
const url = originalCreateObjectURL(obj);
try {
if (obj instanceof Blob && obj.size > 1024 * 50) {
obj.arrayBuffer().then(buf => {
if (isGLBBuffer(buf) || /gltf|glb|octet-stream/i.test(obj.type)) {
registerModel("URL.createObjectURL",obj,url);
}
}).catch(()=>{});
}
} catch {}
return url;
};
const originalFetch = window.fetch.bind(window);
window.fetch = async function(...args) {
const response = await originalFetch(...args);
try {
const clone = response.clone();
const contentType = clone.headers.get("content-type") || "";
const contentLength = Number(clone.headers.get("content-length") || 0);
const url = clone.url || String(args[0]);
const interesting = /\.glb(?:$|\?)/i.test(url) || /\.gltf(?:$|\?)/i.test(url) || /model|mesh|asset|download/i.test(url) || /model\/gltf-binary/i.test(contentType);
if (interesting || contentLength > 100000) {
clone.arrayBuffer().then(buf => {
if (isGLBBuffer(buf)) registerModel("fetch",new Blob([buf],{type:"model/gltf-binary"}),url);
}).catch(()=>{});
}
} catch {}
return response;
};
const xhrOpen = XMLHttpRequest.prototype.open;
const xhrSend = XMLHttpRequest.prototype.send;
XMLHttpRequest.prototype.open = function(method,url,...rest) {
this.__3dhURL=url;
return xhrOpen.call(this,method,url,...rest);
};
XMLHttpRequest.prototype.send = function(...args) {
this.addEventListener("load",async function(){
try {
let buf=null;
if(this.response instanceof ArrayBuffer) buf=this.response;
if(this.response instanceof Blob) buf=await this.response.arrayBuffer();
if(buf && isGLBBuffer(buf)) registerModel("XMLHttpRequest",new Blob([buf],{type:"model/gltf-binary"}),this.responseURL||this.__3dhURL);
} catch {}
});
return xhrSend.apply(this,args);
};
window.scan3DHResources=async function(){
const entries=performance.getEntriesByType("resource");
const candidates=entries.filter(entry=>/\.glb(?:$|\?)/i.test(entry.name)||/\.gltf(?:$|\?)/i.test(entry.name)||/model|mesh|asset|download/i.test(entry.name));
console.table(candidates.map(x=>({url:x.name,MB:(x.transferSize/1024/1024).toFixed(2),duration:x.duration.toFixed(0)})));
for(const candidate of candidates){
try{
const r=await originalFetch(candidate.name);
const buf=await r.arrayBuffer();
if(isGLBBuffer(buf)) registerModel("performance-resource",new Blob([buf],{type:"model/gltf-binary"}),candidate.name);
}catch{}
}
return window.__3dhModels;
};
window.download3DH=function(index=window.__3dhModels.length-1,filename="3dh_model.glb"){
const item=window.__3dhModels[index];
if(!item){console.error("[3DH] No GLB captured yet. Generate/open/download the model first.");return;}
const url=originalCreateObjectURL(item.blob);
const a=document.createElement("a");
a.href=url;a.download=filename;a.style.display="none";
document.body.appendChild(a);a.click();a.remove();
setTimeout(()=>URL.revokeObjectURL(url),10000);
console.log("[3DH] Download triggered: "+filename+" ("+item.sizeMB+" MB)");
};
window.models3DH=function(){
console.table(window.__3dhModels.map((m,i)=>({index:i,source:m.source,MB:m.sizeMB,url:m.url||"(blob)"})));
return window.__3dhModels;
};
console.log("%c[3DH] GLB Capture V2 READY","color:#00ff88;font-size:16px;font-weight:bold");
})();
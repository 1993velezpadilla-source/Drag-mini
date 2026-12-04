const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
const script=fs.readFileSync('app/src/main/assets/models-status.js','utf8');
function run(fn){const context={};context.window=context;if(fn)context.models3DH=fn;return JSON.parse(JSON.stringify(vm.runInNewContext(script,context)));}
assert.deepEqual(run(),{status:'not-installed',count:0});
assert.deepEqual(run(()=>[]),{status:'ok',count:0});
let calls=0;assert.deepEqual(run(()=>{calls++;return [{},{}]}),{status:'ok',count:2});assert.equal(calls,1);
assert.deepEqual(run(()=>null),{status:'unexpected-result',count:0});
assert.deepEqual(run(()=>{throw Error('failure')}),{status:'error',count:0});
console.log('Model status query: 6 assertions PASS');
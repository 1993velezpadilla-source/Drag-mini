const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const script = fs.readFileSync('app/src/main/assets/hayuya-export.js','utf8');
let clicked=0;
function button(label, disabled=false, hidden=false) {
  return {innerText:label, disabled, getAttribute:()=>null, getClientRects:()=>hidden?[]:[{}], click:()=>clicked++};
}
function helper(buttons) {
  return vm.runInNewContext(script,{document:{readyState:'complete',querySelectorAll:s=>s==='canvas'?[{}]:buttons},getComputedStyle:()=>({visibility:'visible',display:'block'})});
}
let h=helper([button('Export'),button('Recraft')]);
assert.equal(h.inspect().exportControls,1);assert.equal(h.inspect().canvas,1);assert.equal(h.openExport(),true);assert.equal(clicked,1);
h=helper([button('Export',true),button('Export',false,true)]);assert.equal(h.openExport(),false);assert.equal(h.inspect().exportControls,0);
h=helper([button('Export'),button('Export')]);assert.equal(h.openExport(),false);assert.equal(clicked,1);
console.log('8/8 JS assertions PASS');
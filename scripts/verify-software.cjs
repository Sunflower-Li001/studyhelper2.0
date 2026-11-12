const path=require('node:path');
const fs=require('node:fs');
const {spawnSync}=require('node:child_process');
const root=path.resolve(__dirname,'..');
const tests=(directory,suffix)=>fs.readdirSync(path.join(root,directory)).filter(name=>name.endsWith(suffix)).map(name=>path.join(directory,name));
const checks=[
  ['Harmony logic',process.execPath,['openharmony-app/tests/vision_rules.cjs']],
  ['Bridge and integration',process.execPath,['--test',...tests('openharmony-app/cloud-server/tests','.test.cjs')]],
  ['Web logic',process.execPath,['--test',...tests('web-vr/tests','.test.mjs')]],
  ['Model and speech services',process.env.PYTHON||(process.platform==='win32'?'python':'python3'),['-m','unittest','discover','-s','ai/tests','-v']]
];
let failed=false;const results=[];
for(const [name,command,args] of checks){
  process.stdout.write('\n'+name+'\n');const result=spawnSync(command,args,{cwd:root,stdio:'inherit'});
  const passed=result.status===0&&!result.error;results.push({name,passed});failed||=!passed;
  if(result.error)console.error(result.error.message);
}
fs.mkdirSync(path.join(root,'test-results'),{recursive:true});
fs.writeFileSync(path.join(root,'test-results/software-checks.json'),JSON.stringify({createdAt:new Date().toISOString(),scope:'Software only; SDK/network/hardware simulated where specified',checks:results},null,2)+'\n');
process.exitCode=failed?1:0;

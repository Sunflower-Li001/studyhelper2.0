const fs=require('node:fs');
const path=require('node:path');
const {execFileSync}=require('node:child_process');
const root=path.resolve(__dirname,'..');
const files=execFileSync('git',['ls-files','-z'],{cwd:root}).toString('utf8').split('\0').filter(Boolean);
const forbiddenNames=new Set(['LocalAiConfig.ets','LocalDeploymentConfig.ets','LocalBridgeConfig.ets','local_network_config.h','local.properties','.env']);
const failures=[];
for(const name of files){
  const pieces=name.split('/'),base=pieces.at(-1);
  if(forbiddenNames.has(base)||['openharmony-app/build-profile.json5','uart-demo/build-profile.json5'].includes(name)||/\.(p12|pfx|jks|keystore|cer|p7b|key|pem|hap|hsp|rknn|axf|hex|lst|crf|map)$/i.test(name)||/\/MDK-ARM\/xAPP\//.test(name)
    ||pieces.some(piece=>['node_modules','oh_modules','dist','build','test-results','private_data','artifacts'].includes(piece))){failures.push(name+': local/private/generated file');continue;}
  const file=path.join(root,name);
  if(!fs.existsSync(file)){failures.push(name+': missing file');continue;}
  if(fs.statSync(file).size>=100*1024*1024)failures.push(name+': file is too large');
  if(/\.(md|ets|ts|tsx|js|cjs|mjs|json|json5|txt|yml|yaml|py|h|c|sh|conf|example|cmd|bat|uvprojx)$/i.test(name)){
    const text=fs.readFileSync(file,'utf8');
    if(/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|\bgh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{30,}|\bsk-[A-Za-z0-9]{20,}/.test(text))failures.push(name+': possible secret token');
  }
}
if(failures.length){console.error(failures.join('\n'));process.exitCode=1;}
else console.log(`Publication check passed for ${files.length} tracked files; local credentials and build products are excluded.`);

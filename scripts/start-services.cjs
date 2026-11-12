const {spawn,spawnSync}=require('node:child_process');
const path=require('node:path');
const args=process.argv.slice(2);
if(args.some(arg=>!['--with-yolo','--check','--help'].includes(arg))){console.error('Unknown argument; use --help');process.exit(1);}
if(args.includes('--help')){console.log('node scripts/start-services.cjs [--check] [--with-yolo]\nStarts managed voice + cloud services; YOLO CPU service is optional. Ctrl+C stops all children.');process.exit(0);}
const app=path.resolve(__dirname,'../openharmony-app');
const python=process.env.PYTHON||(process.platform==='win32'?'python':'python3');
const modules=['flask','miniaudio','vosk','edge_tts',...(args.includes('--with-yolo')?['numpy','PIL','onnx','onnxruntime']:[])];
const probe=spawnSync(python,['-c',`import importlib.util,sys; missing=[n for n in ${JSON.stringify(modules)} if importlib.util.find_spec(n) is None]; print('Missing Python dependencies: '+', '.join(missing) if missing else 'Python dependencies ready'); sys.exit(bool(missing))`],{stdio:'inherit',windowsHide:true});
if(probe.status!==0){console.error('Install openharmony-app/requirements.txt with the same Python interpreter.');process.exit(1);}
try{require.resolve('mqtt',{paths:[path.join(app,'cloud-server')]});}catch{console.error('Run npm ci in openharmony-app/cloud-server first.');process.exit(1);}
if(args.includes('--check')){console.log('Startup dependency check passed. Vosk model and actual API availability are checked by /health.');process.exit(0);}
const definitions=[['voice',python,['stt_server.py'],app],
  ['cloud',process.execPath,['--env-file-if-exists=.env','server.js'],path.join(app,'cloud-server')],
  ...(args.includes('--with-yolo')?[['yolo-cpu',python,['detect_server_onnx.py'],app]]:[])];
const children=[];let stopping=false;
function stop(code=0){if(stopping)return;stopping=true;process.exitCode=code;for(const child of children)if(child.exitCode===null)child.kill('SIGTERM');}
for(const [name,command,arguments_,cwd] of definitions){
  console.log(`Starting ${name}`);
  const child=spawn(command,arguments_,{cwd,stdio:'inherit',windowsHide:true,env:{...process.env,PYTHONUNBUFFERED:'1'}});children.push(child);
  child.on('error',error=>{console.error(`${name}: ${error.message}`);stop(1);});
  child.on('exit',(code,signal)=>{if(!stopping){console.error(`${name} stopped (${signal||code})`);stop(code||1);}});
}
process.on('SIGINT',()=>stop());process.on('SIGTERM',()=>stop());

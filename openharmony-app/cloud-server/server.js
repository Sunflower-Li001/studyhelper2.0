/** Forest snapshots and study-environment bridge. Node >=22.12. */
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {createBridge}=require('./bridge');
const counts=['totalTrees','healthyTrees','witheredTrees','deadTrees','dormantTrees','totalFocusedSeconds'];
const recordCounts=['createdAt','focusedSeconds','distractedSeconds','awaySeconds','focusRate'];
const count=value=>Number.isSafeInteger(value)&&value>=0;
const object=value=>value!==null&&typeof value==='object'&&!Array.isArray(value);
const failure=(status,message)=>Object.assign(new Error(message),{status});
function snapshot(value){
  if(!object(value)||!object(value.forestState)||!Array.isArray(value.records)||value.records.length>100||!count(value.updatedAt)
    ||counts.some(key=>!count(value.forestState[key])))throw failure(400,'Invalid forest snapshot');
  const records=value.records.map(row=>{
    if(!object(row)||typeof row.taskName!=='string'||row.taskName.length>200||typeof row.rewardLevel!=='string'||row.rewardLevel.length>50
      ||recordCounts.some(key=>!count(row[key]))||row.focusRate>100||(row.unconfirmedSeconds!==undefined&&!count(row.unconfirmedSeconds)))throw failure(400,'Invalid forest record');
    return Object.fromEntries(['taskName','rewardLevel',...recordCounts,...(row.unconfirmedSeconds===undefined?[]:['unconfirmedSeconds'])].map(key=>[key,row[key]]));
  });
  return {forestState:Object.fromEntries(counts.map(key=>[key,value.forestState[key]])),records,updatedAt:value.updatedAt};
}
function json(res,status,value){
  res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','Access-Control-Allow-Origin':'*',
    'Access-Control-Allow-Methods':'GET, POST, OPTIONS','Access-Control-Allow-Headers':'Content-Type, Authorization'});
  res.end(JSON.stringify(value));
}
function body(req){
  return new Promise((resolve,reject)=>{
    const chunks=[];let bytes=0,failed=false;
    req.on('data',chunk=>{bytes+=chunk.length;if(bytes>1024*1024){if(!failed)reject(failure(413,'Snapshot body is too large'));failed=true;return;}if(!failed)chunks.push(chunk);});
    req.on('end',()=>{if(failed)return;try{resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));}catch{reject(failure(400,'Invalid JSON'));}});
    req.on('error',reject);
  });
}
function createCloudServer({dataDir=path.join(__dirname,'data'),token='',bridgeOptions={mode:'off'}}={}){
  if(token&&(token.length<16||token.startsWith('YOUR_')))throw new Error('CLOUD_TOKEN must contain at least 16 private characters');
  const bridge=createBridge(bridgeOptions);let lastId=0;
  fs.mkdirSync(dataDir,{recursive:true});
  const digest=value=>crypto.createHash('sha256').update(value).digest();
  function directory(device){
    if(!/^[a-zA-Z0-9_-]{1,64}$/.test(device))throw failure(400,'Invalid device ID');
    const dir=path.join(dataDir,device);fs.mkdirSync(dir,{recursive:true});return dir;
  }
  const files=dir=>fs.readdirSync(dir).filter(name=>/^snapshot_\d+\.json$/.test(name)).sort((a,b)=>Number(b.slice(9,-5))-Number(a.slice(9,-5)));
  const server=http.createServer(async(req,res)=>{
    try{
      if(await bridge.handle(req,res))return;
      if(req.method==='OPTIONS')return json(res,204,null);
      const pathname=new URL(req.url,'http://localhost').pathname;
      if(req.method==='GET'&&pathname==='/health')return json(res,200,{status:'ok'});
      const authorization=req.headers.authorization||'';
      if(token&&(authorization.length>512||!crypto.timingSafeEqual(digest(authorization),digest('Bearer '+token))))return json(res,401,{error:'Cloud authentication required'});
      if(req.method==='GET'&&pathname==='/api/status')return json(res,200,{status:'ok',uptime:process.uptime(),voice:'external-python-service'});
      if(req.method==='POST'&&pathname==='/api/stt')return json(res,503,{error:'Use the separate voice service /asr endpoint; no transcript was generated'});
      const match=pathname.match(/^\/api\/(save|load|list)\/([^/]+)$/);
      if(!match)return json(res,404,{error:'Not found'});
      let device;
      try{device=decodeURIComponent(match[2]);}catch{throw failure(400,'Invalid device ID encoding');}
      const dir=directory(device);
      if(req.method==='POST'&&match[1]==='save'){
        const value=snapshot(await body(req));lastId=Math.max(Date.now(),lastId+1);
        while(fs.existsSync(path.join(dir,`snapshot_${lastId}.json`)))lastId++;
        const file=path.join(dir,`snapshot_${lastId}.json`),temp=file+'.'+crypto.randomUUID()+'.tmp';
        const saved={deviceId:device,id:lastId,createdAt:new Date(lastId).toISOString(),snapshot:value,savedAt:Date.now()};
        try{fs.writeFileSync(temp,JSON.stringify(saved),{flag:'wx',mode:0o600});fs.renameSync(temp,file);}
        finally{if(fs.existsSync(temp))fs.unlinkSync(temp);}
        for(const old of files(dir).slice(50))fs.unlinkSync(path.join(dir,old));
        return json(res,200,{success:true,deviceId:device,id:lastId,savedAt:saved.savedAt});
      }
      if(req.method==='GET'&&match[1]==='load'){
        const latest=files(dir)[0];if(!latest)return json(res,404,{error:'No snapshot found',deviceId:device});
        return json(res,200,JSON.parse(fs.readFileSync(path.join(dir,latest),'utf8')));
      }
      if(req.method==='GET'&&match[1]==='list'){
        const snapshots=files(dir).map(name=>{const saved=JSON.parse(fs.readFileSync(path.join(dir,name),'utf8'));return {id:saved.id,createdAt:saved.createdAt};});
        return json(res,200,{deviceId:device,count:snapshots.length,snapshots});
      }
      return json(res,405,{error:'Method not allowed'});
    }catch(error){if(!res.writableEnded)json(res,error.status||500,{error:error.status?error.message:'Cloud request failed'});}
  });
  server.requestTimeout=15000;server.headersTimeout=10000;server.on('close',()=>bridge.close());
  return server;
}
if(require.main===module){
  const host=process.env.HOST||'127.0.0.1';
  const token=process.env.CLOUD_TOKEN||process.env.BRIDGE_TOKEN||'';
  if(!['127.0.0.1','localhost','::1'].includes(host)&&token.length<16)throw new Error('Non-loopback hosting requires CLOUD_TOKEN or BRIDGE_TOKEN');
  const server=createCloudServer({token,dataDir:process.env.DATA_DIR||path.join(__dirname,'data'),bridgeOptions:{
    mode:process.env.BRIDGE_MODE||'off',room:process.env.BRIDGE_ROOM||'studio-01',token:process.env.BRIDGE_TOKEN||'',
    lightPolicy:process.env.BRIDGE_LIGHT_POLICY==='true',mqttUrl:process.env.MQTT_URL,mqttUser:process.env.MQTT_USERNAME,mqttPassword:process.env.MQTT_PASSWORD}});
  server.listen(Number(process.env.PORT||8081),host,()=>console.log(`StudyHelper cloud: http://${host}:${server.address().port}; bridge=${process.env.BRIDGE_MODE||'off'}`));
  const stop=()=>{server.closeAllConnections();server.close(()=>process.exit(0));};
  process.on('SIGINT',stop);process.on('SIGTERM',stop);
}
module.exports={createCloudServer,snapshot};

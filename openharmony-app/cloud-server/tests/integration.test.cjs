const {test}=require('node:test');
const assert=require('node:assert/strict');
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const {stripTypeScriptTypes}=require('node:module');
const {createBridge}=require('../bridge');

function actualPageMethod(name){
  const source=fs.readFileSync(path.join(__dirname,'../../entry/src/main/ets/pages/ServerPage.ets'),'utf8').split(/\r?\n/);
  const start=source.findIndex(line=>line.startsWith('  private '+name+'('));assert(start>=0);
  let end=start+1;while(end<source.length&&!/^  (?:private |build\(|aboutTo)/.test(source[end]))end++;
  const script='class Page {\n'+source.slice(start,end).join('\n')+'\n}\nPage.prototype.'+name;
  return vm.runInNewContext(stripTypeScriptTypes(script,{mode:'transform'}),{FocusState:{FOCUSED:'focused',DISTRACTED:'distracted',AWAY:'away',IDLE:'idle'}});
}
async function system(t){
  let now=100000;
  const bridge=createBridge({mode:'demo',token:'integration-test-token-only',lightPolicy:true,now:()=>now});
  const server=http.createServer((req,res)=>{bridge.handle(req,res);});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>{bridge.close();server.closeAllConnections();return new Promise(resolve=>server.close(resolve));});
  const base=`http://127.0.0.1:${server.address().port}/api/bridge`;
  const headers={Authorization:'Bearer integration-test-token-only','Content-Type':'application/json'};
  const post=(route,value)=>fetch(base+'/'+route,{method:'POST',headers,body:JSON.stringify(value)});
  const status=async()=>{const response=await fetch(base+'/status',{headers});return response.json();};
  return {bridge,post,status,advance:ms=>{now+=ms;}};
}
test('actual B serializer -> HTTP policy -> web forest, then rest pauses the A-side command path',async t=>{
  const {decodeLearningBridge,forestMode}=await import('../../../web-vr/src/forest-state.ts');
  const systemUnderTest=await system(t);const {post,status}=systemUnderTest;
  assert.equal((await post('demo',{sensor:{temp:25,humi:50,light:500},devices:{fan:false,led:false,pump:false}})).status,200);
  const sent=[];const page={isSessionFinished:false,isRestMode:false,isSessionRunning:true,isTaskReceived:true,currentFocusState:'idle',
    planSeconds:100,remainSeconds:60,currentSessionId:'study-1',totalTrees:3,healthyTrees:2,dormantTrees:5,growthScore:60,healthScore:80,
    sendServerCommand(command){sent.push(command);if(command==='pause')this.isSessionRunning=false;},studyBridge:{refresh(){}}};
  const serialize=actualPageMethod('bridgeForestInput');
  const message=sequence=>({version:1,room:'studio-01',publisherId:'actual-b-state',sequence,...serialize.call(page)});
  assert.equal((await post('forest',message(1))).status,200);
  const view=decodeLearningBridge(await status(),'studio-01');assert(view);
  assert.equal(view.forest.growth,.5);assert.equal(view.forest.dormantEvents,5);assert.equal(view.devices.led,true);
  assert.match(forestMode(view.forest),/待确认/);
  actualPageMethod('toggleRestMode').call(page);assert.deepEqual(sent,['pause']);
  assert.equal((await post('forest',message(2))).status,200);
  assert.equal(decodeLearningBridge(await status(),'studio-01').forest.mode,'rest');
  assert.equal((await post('forest',message(1))).status,409);
});
test('end-to-end stale data keeps the forest count while preventing new policy actions',async t=>{
  const {decodeLearningBridge,forestMode,treeLayout}=await import('../../../web-vr/src/forest-state.ts');
  const {bridge,post,status,advance}=await system(t);
  const state={version:1,room:'studio-01',publisherId:'board-b',sessionId:'study-1',sequence:1,mode:'learning',focus:'unknown',totalTrees:4,healthyTrees:3,dormantEvents:2,growth:.4,health:80,progress:.5};
  assert.equal((await post('forest',state)).status,200);advance(16000);
  bridge.core.demo({sensor:{temp:25,humi:50,light:500},devices:{fan:false,led:false,pump:false}});
  const view=decodeLearningBridge(await status(),'studio-01');assert.equal(view.forest.fresh,false);
  assert.equal(view.devices.led,false);assert.equal(treeLayout(view.forest).length,4);assert.match(forestMode(view.forest),/过期/);
});

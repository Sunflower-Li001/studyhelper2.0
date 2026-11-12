const {test} = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const {EventEmitter} = require('node:events');
const {StudyBridge, createBridge} = require('../bridge');

const forest = changes => ({version:1, room:'studio-01', publisherId:'board-b', sessionId:'study-1', sequence:1,
  mode:'learning', focus:'unknown', totalTrees:3, healthyTrees:2, dormantEvents:1, growth:.4, health:80, progress:.3, ...changes});
function fixture(options = {}) {
  let now=100000; const sent=[];
  const core=new StudyBridge({mode:'live', lightPolicy:true, now:()=>now, publish:(...message)=>sent.push(message), ...options});
  core.setConnected(true);
  const report=changes=>core.ingest('gateway/state',{fan:false,led:false,pump:false,online:true,manual:0,pumpLockout:false,...changes});
  const sensor=changes=>core.ingest('gateway/sensor',{temp:25,humi:50,light:500,...changes});
  return {core,sent,report,sensor,advance:ms=>{now+=ms;}};
}
test('invalid and retained telemetry cannot create fresh device states',()=>{
  const f=fixture(); assert.equal(f.core.ingest('gateway/sensor',{temp:25,humi:101,light:100}),false);
  assert.equal(f.core.ingest('gateway/state',{led:true,online:true},{retain:true}),false);
  assert.equal(f.core.status().devices.led,null);f.report();f.sensor();
  assert.equal(f.core.status().sensorFresh,true);f.advance(15001);assert.equal(f.core.status().sensorFresh,false);
});
test('device freshness is independent and disconnect immediately removes old evidence',()=>{
  const f=fixture();f.report();f.advance(15000);f.core.ingest('gateway/state',{pump:false,online:true});f.advance(5001);
  assert.equal(f.core.status().devices.led,null);assert.equal(f.core.status().devices.pump,false);
  f.core.setConnected(false);assert.equal(f.core.status().online,false);assert.equal(f.core.status().devices.pump,null);
});
test('commands wait for GPIO reports; duplicates never resend or extend a pump run',()=>{
  const f=fixture();f.report();const value={requestId:'manual-led-001',device:'led',action:true};
  assert.equal(f.core.command(value).status,'awaiting_report');assert.equal(f.sent.length,1);
  f.advance(100);f.core.command(value);assert.equal(f.sent.length,1);
  assert.throws(()=>f.core.command({...value,action:false}),{status:409});
  f.core.ingest('gateway/state',{pump:true,online:true});assert.equal(f.core.status().commands[0].status,'awaiting_report');
  f.core.ingest('gateway/state',{led:true,online:true});assert.equal(f.core.status().commands[0].status,'observed');
});
test('late reports cannot turn a timed out command into a successful acknowledgement',()=>{
  const f=fixture();f.report();f.core.command({requestId:'manual-led-002',device:'led',action:true});
  f.advance(10001);f.core.tick();f.core.ingest('gateway/state',{led:true,online:true});
  assert.equal(f.core.status().commands[0].status,'timed_out');
});
test('pump requires explicit confirmation, is bounded, and remembers an overdue stop across disconnect',()=>{
  const f=fixture();f.report();
  assert.throws(()=>f.core.command({requestId:'pump-start-001',device:'pump',action:true,durationMs:2000}),{status:400});
  const start={requestId:'pump-start-001',device:'pump',action:true,confirmed:true,durationMs:2000};
  f.core.command(start);f.advance(1500);f.core.command(start);assert.equal(f.sent.length,1);
  f.core.setConnected(false);f.advance(1000);f.core.tick();assert.equal(f.sent.length,1);
  f.core.setConnected(true);f.core.tick();assert.equal(f.sent.length,2);
  assert.deepEqual(JSON.parse(f.sent[1][1]),{device:'pump',action:0});
});
test('starts need fresh state and respect pump lockout',()=>{
  const f=fixture();assert.throws(()=>f.core.command({requestId:'start-led-001',device:'led',action:true}),{status:409});
  f.report({pumpLockout:true});assert.throws(()=>f.core.command({requestId:'pump-start-001',device:'pump',action:true,confirmed:true,durationMs:2000}),{status:409});
});
test('learning with low light requests illumination even when visual evidence is unknown',()=>{
  const f=fixture();f.report();f.sensor();f.core.updateForest(forest());
  assert.deepEqual(JSON.parse(f.sent[0][1]),{device:'led',action:1});
  assert.equal(f.core.status().forest.focus,'unknown');assert.equal(f.core.status().commands[0].status,'awaiting_report');
});
test('paused, rest and stale sessions never trigger policy commands',()=>{
  for(const mode of ['idle','paused','rest','finished']){
    const f=fixture();f.report();f.sensor();f.core.updateForest(forest({mode}));assert.equal(f.sent.length,0);
  }
  const f=fixture();f.core.updateForest(forest());f.advance(10001);f.report();f.sensor();f.core.tick();assert.equal(f.sent.length,0);
});
test('manual lighting has priority; hysteresis avoids toggling around a boundary',()=>{
  const f=fixture();f.report();f.sensor({light:1200});f.core.updateForest(forest());assert.equal(f.sent.length,0);
  f.report({manual:2});f.sensor({light:500});f.core.tick();assert.equal(f.sent.length,0);
  f.report({manual:0});f.core.command({requestId:'manual-led-off',device:'led',action:false});
  f.report();f.core.tick();assert.equal(f.sent.length,1);
});
test('forest rejects out-of-order/invalid states and strips images and task names',()=>{
  const f=fixture({lightPolicy:false});f.core.updateForest(forest({image:'private',taskName:'private'}));
  assert.equal('image' in f.core.status().forest,false);assert.equal('taskName' in f.core.status().forest,false);
  assert.throws(()=>f.core.updateForest(forest()),{status:409});
  assert.throws(()=>f.core.updateForest(forest({sequence:2,healthyTrees:4})),{status:400});
  assert.throws(()=>f.core.updateForest(forest({sequence:2,room:'wrong-room'})),{status:400});
});
test('demo can close the software loop without publishing to a real broker',()=>{
  let connects=0;
  const bridge=createBridge({mode:'demo',token:'software-only-demo-token',lightPolicy:true},{connect(){connects++;}});
  try{
    bridge.core.demo({sensor:{temp:25,humi:50,light:500},devices:{fan:false,led:false,pump:false}});
    bridge.core.updateForest(forest());assert.equal(bridge.core.status().devices.led,true);
    assert.equal(bridge.core.status().source,'demo');assert.equal(connects,0);
  }finally{bridge.close();}
  assert.throws(()=>fixture().core.demo({}),{status:403});
});
test('live MQTT adapter disables offline command queues and validates incoming packets',()=>{
  const client=new EventEmitter();client.connected=true;client.subscribe=(topics,options,done)=>done();client.end=()=>{};client.publish=()=>{};
  let options;
  const bridge=createBridge({mode:'live',token:'software-only-test-token',mqttUrl:'mqtt://127.0.0.1:1883'},
    {connect:(url,value)=>{options=value;return client;}});
  try{
    assert.equal(options.queueQoSZero,false);client.emit('connect');assert.equal(bridge.core.connected,true);
    client.emit('message','gateway/state',Buffer.from('{"led":true,"online":true}'),{retain:true});
    assert.equal(bridge.core.status().devices.led,null);client.emit('offline');assert.equal(bridge.core.connected,false);
  }finally{bridge.close();}
});
test('HTTP routes require a token, bound request size, and expose only the configured room',async t=>{
  const bridge=createBridge({mode:'demo',token:'software-only-test-token'});
  const server=http.createServer((req,res)=>{bridge.handle(req,res).then(handled=>{if(!handled)res.writeHead(404).end();});});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>{bridge.close();server.closeAllConnections();return new Promise(resolve=>server.close(resolve));});
  const base=`http://127.0.0.1:${server.address().port}/api/bridge`;
  assert.equal((await fetch(base+'/status')).status,401);
  const headers={Authorization:'Bearer software-only-test-token','Content-Type':'application/json'};
  assert.equal((await fetch(base+'/forest',{method:'POST',headers,body:JSON.stringify(forest())})).status,200);
  const response=await fetch(base+'/status',{headers});assert.equal(response.headers.get('cache-control'),'no-store');
  assert.equal((await response.json()).forest.mode,'learning');
  assert.equal((await fetch(base+'/forest',{method:'POST',headers,body:'x'.repeat(17000)})).status,413);
  const invalidStatus=await new Promise((resolve,reject)=>{
    const request=http.request({hostname:'127.0.0.1',port:server.address().port,path:'http://[invalid',method:'GET'},response=>{response.resume();resolve(response.statusCode);});
    request.on('error',reject);request.end();
  });
  assert.equal(invalidStatus,400);
});

const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {createCloudServer}=require('../server');
const token='snapshot-test-token-only';
const valid=()=>({forestState:{totalTrees:2,healthyTrees:1,witheredTrees:0,deadTrees:0,dormantTrees:3,totalFocusedSeconds:120},
  records:[{taskName:'reading',rewardLevel:'healthy',createdAt:1,focusedSeconds:120,distractedSeconds:10,awaySeconds:0,unconfirmedSeconds:5,focusRate:89}],updatedAt:1000});
async function system(t){
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'study-cloud-'));
  const server=createCloudServer({dataDir:dir,token});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(async()=>{server.closeAllConnections();await new Promise(resolve=>server.close(resolve));fs.rmSync(dir,{recursive:true,force:true});});
  const request=(route,body,authorized=true)=>fetch(`http://127.0.0.1:${server.address().port}${route}`,{
    method:body===undefined?'GET':'POST',headers:{'Content-Type':'application/json',...(authorized?{Authorization:'Bearer '+token}:{})},
    ...(body===undefined?{}:{body:typeof body==='string'?body:JSON.stringify(body)})});
  return {request,dir};
}
test('snapshots require auth, round-trip real schema and whitelist extra data',async t=>{
  const {request}=await system(t);
  assert.equal((await request('/health',undefined,false)).status,200);
  assert.equal((await request('/api/load/board-b',undefined,false)).status,401);
  assert.equal((await request('/api/load/board-b')).status,404);
  const data={...valid(),camera:'excluded',forestState:{...valid().forestState,private:'excluded'}};
  assert.equal((await request('/api/save/board-b',data)).status,200);
  const loaded=await (await request('/api/load/board-b')).json();assert.deepEqual(loaded.snapshot,valid());
  assert.equal((await request('/api/load/board-b')).headers.get('cache-control'),'no-store');
});
test('malformed snapshots, excessive payloads and path aliases are rejected',async t=>{
  const {request}=await system(t);
  for(const body of ['{',null,{...valid(),records:Array(101).fill(valid().records[0])},{...valid(),updatedAt:-1},
    {...valid(),records:[{...valid().records[0],focusRate:101}]}])assert.equal((await request('/api/save/board-b',body)).status,400);
  assert.equal((await request('/api/save/board-b',' '.repeat(1024*1024+1))).status,413);
  for(const id of ['%2e%2e%2foutside','bad.id','a'.repeat(65),'%ZZ'])assert.equal((await request('/api/save/'+id,valid())).status,400);
});
test('rapid snapshots have unique IDs, atomic files and a 50-file retention bound',async t=>{
  const {request,dir}=await system(t);const ids=[];
  for(let i=0;i<53;i++){const response=await request('/api/save/board-b',valid());assert.equal(response.status,200);ids.push((await response.json()).id);}
  assert.equal(new Set(ids).size,53);const listing=await (await request('/api/list/board-b')).json();
  assert.equal(listing.count,50);assert.equal(listing.snapshots[0].id,ids.at(-1));
  assert.equal(fs.readdirSync(path.join(dir,'board-b')).length,50);
});
test('voice endpoint never fabricates a transcript without a speech engine',async t=>{
  const {request}=await system(t);const response=await request('/api/stt',{audio:'not-speech'});
  assert.equal(response.status,503);assert.equal((await response.json()).text,undefined);
});

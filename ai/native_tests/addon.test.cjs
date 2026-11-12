const {test}=require('node:test');
const assert=require('node:assert/strict');
const path=require('node:path');
const native=require(path.resolve(process.env.STUDY_NATIVE_TEST_ADDON));
const image=new Uint8Array([255,0,0,255,255,0,0,255]).buffer;
test('real Node-API boundary rejects invalid buffers, numbers and geometry',()=>{
  assert.throws(()=>native.initialize('not-a-buffer',7),/ArrayBuffer/);
  assert.throws(()=>native.initialize(new ArrayBuffer(1),NaN),/range/);
  assert.throws(()=>native.infer(image,2,1,1,0),/geometry/);
  assert.throws(()=>native.infer(image,2,1,8,45),/geometry/);
});
test('uninitialized inference rejects rather than returning a successful state',async()=>{
  await assert.rejects(native.infer(image,2,1,8,0),/not initialized/);
  assert.equal(JSON.parse(native.status()).initialized,false);
});
test('real async bridge loads a test runtime, returns detections and releases resources',async()=>{
  const result=JSON.parse(await native.initialize(new Uint8Array([1]).buffer,7));assert.match(result.apiVersion,/NOT-NPU/);
  const frame=JSON.parse(await native.infer(image,2,1,8,0));assert.equal(frame.detections[0].classId,2);
  await native.release();assert.equal(JSON.parse(native.status()).initialized,false);
  await native.release();assert.equal(JSON.parse(native.status()).initialized,false);
});
test('release invalidates a queued frame even if native work completes later',async()=>{
  await native.initialize(new Uint8Array([1]).buffer,7);
  const frame=native.infer(image,2,1,8,0).then(()=>({ok:true}),error=>({error}));
  await native.release();const result=await frame;assert(result.error);assert.equal(JSON.parse(native.status()).initialized,false);
});
test('initialization cancelled by release cannot resurrect the old model',async()=>{
  const initialize=native.initialize(new Uint8Array([9]).buffer,7).then(()=>({ok:true}),error=>({error}));
  await native.release();assert((await initialize).error);assert.equal(JSON.parse(native.status()).initialized,false);
});

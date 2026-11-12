import {test} from 'node:test';
import assert from 'node:assert/strict';
import {decodeLearningBridge,forestMode,treeLayout} from '../src/forest-state.ts';
const forest={version:1,room:'studio-01',publisherId:'board-b',sessionId:'session-1',sequence:1,mode:'learning',focus:'unknown',
  totalTrees:3,healthyTrees:2,dormantEvents:5,growth:.5,health:80,progress:.3,revision:1,fresh:true};
const bridge={version:1,room:'studio-01',source:'demo',connected:true,online:true,sensorFresh:true,sensor:{temp:25,humi:50,light:500},devices:{fan:false,led:true,pump:false},forest};
test('forest messages distinguish cumulative dormancy from unique trees',()=>{
  assert.equal(decodeLearningBridge(bridge,'studio-01').forest.dormantEvents,5);
  assert.equal(treeLayout(forest).length,3);assert.equal(treeLayout(forest).filter(t=>t.healthy).length,2);
});
test('invalid numbers, missing device states and wrong rooms do not enter the scene',()=>{
  assert.equal(decodeLearningBridge({...bridge,devices:{led:true}},'studio-01'),null);
  assert.equal(decodeLearningBridge({...bridge,forest:{...forest,growth:Infinity}},'studio-01'),null);
  assert.equal(decodeLearningBridge(bridge,'different-room'),null);
  assert.equal(decodeLearningBridge({...bridge,forest:{...forest,healthyTrees:4}},'studio-01'),null);
});
test('unknown evidence and stale sessions have distinct labels without claiming focus',()=>{
  assert.match(forestMode(forest),/待确认/);assert.match(forestMode({...forest,fresh:false}),/过期/);
  assert.match(forestMode({...forest,mode:'rest'}),/休息/);assert.match(forestMode(null),/等待/);
});
test('scene resource use is bounded while the actual forest count remains intact',()=>{
  const large={...forest,totalTrees:100000,healthyTrees:50000};assert.equal(treeLayout(large).length,36);assert.equal(large.totalTrees,100000);
  assert.equal(treeLayout(null).length,0);assert.deepEqual(treeLayout(forest),treeLayout(forest));
});

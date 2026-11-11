import {test} from 'node:test';
import assert from 'node:assert/strict';
import {telemetry, pose, actuators, deviceReport, expireDevices, wireCommand, automaticLight, roomName} from '../src/state.js';
test('accept hardware telemetry, reject heartbeat and invalid values', () => {
  assert.deepEqual(telemetry({temp:25.3,humi:60,light:1500}),{temp:25.3,humi:60,light:1500});
  for (const value of [{status:'online'},{temp:'25',humi:60,light:10},{temp:25,humi:101,light:10},{temp:NaN,humi:60,light:10}]) assert.equal(telemetry(value),null);
});
test('validate network poses before applying them to the camera', () => {
  assert.deepEqual(pose({p:[1,2,3],q:[0,0,0,1]}),{p:[1,2,3],q:[0,0,0,1]});
  for (const value of [{p:[1,2],q:[0,0,0,1]},{p:[100,0,0],q:[0,0,0,1]},{p:[0,0,0],q:[0,0,0,0]}]) assert.equal(pose(value),null);
});
test('control payload matches existing firmware parser', () => {
  assert.equal(wireCommand('fan',true),'{"device":"fan","action":1}');
  assert.equal(wireCommand('led',false),'{"device":"led","action":0}');
  assert.equal(wireCommand('pump',true),'{"device":"pump","action":1}');
  assert.equal(wireCommand('pump',false),'{"device":"pump","action":0}');
  assert.deepEqual(actuators({pump:true}),{pump:true});
  assert.deepEqual(actuators({fan:false,led:true,pump:false}),{fan:false,led:true,pump:false});
  assert.equal(actuators({pump:1}),null);
  assert.throws(() => wireCommand('heater',true));
  assert.deepEqual(actuators({fan:true,led:'on'}),{fan:true});
  assert.equal(actuators({status:'ok'}),null);
});
test('hysteresis and topic room validation', () => {
  assert.equal(automaticLight(900,false),true);
  assert.equal(automaticLight(1200,true),true);
  assert.equal(automaticLight(1200,false),false);
  assert.equal(automaticLight(1500,true),false);
  assert.equal(roomName('../#'),'studio-01');
});
test('hardware reports include offline, control mode and local pump timeout without inventing states',()=>{
  const r=deviceReport({fan:true,led:false,pump:false,online:true,manual:1,pumpLockout:true,policy:1});
  assert.deepEqual(r,{devices:{fan:true,led:false,pump:false},meta:{online:true,manual:1,pumpLockout:true,policy:1}});
  assert.deepEqual(deviceReport({online:false,fan:true}).devices,{fan:null,led:null,pump:null});
  assert.deepEqual(deviceReport({pump:null}).devices,{pump:null});
  for(const value of [{online:'false',pump:true},{pump:true,manual:8},{pump:true,pumpLockout:'yes'},{status:'online'}])assert.equal(deviceReport(value),null);
});
test('partial device messages never keep another device fresh',()=>{
  const v={fan:true,led:false,pump:true};
  assert.deepEqual(expireDevices(v,{fan:1000,led:25000,pump:25000},26000),{fan:null,led:false,pump:true});
  assert.equal(expireDevices(v,{fan:25000,led:25000,pump:25000},26000),v);
});


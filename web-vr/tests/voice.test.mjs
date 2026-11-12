import test from 'node:test';
import assert from 'node:assert/strict';
import {parseVoiceCommand as parse} from '../src/voice-commands.js';
test('complete voice commands use explicit actions, including Chinese ASR spacing',()=>{
  assert.deepEqual(parse('打 开 风 扇。'),{kind:'device',device:'fan',action:true});
  assert.deepEqual(parse('小云，请关闭水泵。'),{kind:'device',device:'pump',action:false});
  assert.deepEqual(parse('云连，开启补光灯'),{kind:'device',device:'led',action:true});
  assert.deepEqual(parse('关闭风扇'),{kind:'device',device:'fan',action:false});
  assert.deepEqual(parse('打开灌溉水泵'),{kind:'device',device:'pump',action:true});
  assert.deepEqual(parse('小智，开启学习补光'),{kind:'device',device:'led',action:true});
  assert.deepEqual(parse('打开桌面通风'),{kind:'device',device:'fan',action:true});
  assert.deepEqual(parse('关闭盆栽养护水泵'),{kind:'device',device:'pump',action:false});
});
test('queries, automatic mode and hands-free exit',()=>{
  for(const [text,kind] of [['播报环境','environment'],['设备状态','status'],['恢复自动控制','auto'],['停止语音','stop'],['退出虚拟现实','exit']])assert.deepEqual(parse(text),{kind});
});
test('negation, compound commands and ambiguous conversation never actuate',()=>{
  for(const text of ['不要打开水泵','小智不要开启学习补光','别打开桌面通风','别开启风扇','打开风扇还是关闭风扇','打开风扇关闭水泵','如果太热就打开风扇','水泵','风扇开了吗','我说打开风扇了吗','打开所有设备','开启',''.padEnd(81,'风'),null,{}])assert.equal(parse(text),null,text);
});

const {test}=require('node:test');
const assert=require('node:assert/strict');
const net=require('node:net');
const http=require('node:http');
const mqtt=require('mqtt');
const {createBridge}=require('../bridge');
const until=async predicate=>{const deadline=Date.now()+5000;while(!predicate()){if(Date.now()>deadline)throw new Error('MQTT test timed out');await new Promise(resolve=>setTimeout(resolve,10));}};

test('real localhost MQTT ignores retained history and round-trips HTTP control with later GPIO feedback',async t=>{
  const {Aedes}=await import('aedes');const broker=await Aedes.createBroker();
  const tcp=net.createServer(broker.handle);await new Promise(resolve=>tcp.listen(0,'127.0.0.1',resolve));
  const url=`mqtt://127.0.0.1:${tcp.address().port}`;
  const gateway=await mqtt.connectAsync(url,{clientId:'test-gateway',reconnectPeriod:0});
  let bridge,server;
  t.after(async()=>{bridge?.close();if(server){server.closeAllConnections();await new Promise(resolve=>server.close(resolve));}
    await gateway.endAsync(true);await new Promise(resolve=>broker.close(resolve));await new Promise(resolve=>tcp.close(resolve));});
  await gateway.publishAsync('gateway/sensor',JSON.stringify({temp:99,humi:50,light:1}),{qos:1,retain:true});
  await gateway.publishAsync('gateway/state',JSON.stringify({online:true,fan:false,led:false,pump:false}),{qos:1,retain:true});
  let subscribed=false,bridgeClient;
  broker.on('subscribe',(topics,client)=>{if(topics.some(topic=>topic.topic==='gateway/state')){subscribed=true;bridgeClient=client;}});
  bridge=createBridge({mode:'live',token:'mqtt-test-private-token',mqttUrl:url});
  server=http.createServer((req,res)=>bridge.handle(req,res));await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  await until(()=>subscribed&&bridge.core.connected);await new Promise(resolve=>setTimeout(resolve,60));
  assert.equal(bridge.core.status().sensorFresh,false);assert.equal(bridge.core.status().devices.led,null);
  await gateway.subscribeAsync('gateway/control');
  await gateway.publishAsync('gateway/sensor',JSON.stringify({temp:25,humi:50,light:800}),{qos:1});
  await gateway.publishAsync('gateway/state',JSON.stringify({online:true,fan:false,led:false,pump:false}),{qos:1});
  await until(()=>bridge.core.status().sensorFresh&&bridge.core.status().devices.led===false);
  const messages=[];gateway.on('message',(topic,payload)=>{if(topic==='gateway/control')messages.push(JSON.parse(payload));});
  const send=body=>fetch(`http://127.0.0.1:${server.address().port}/api/bridge/control`,{method:'POST',
    headers:{Authorization:'Bearer mqtt-test-private-token','Content-Type':'application/json'},body:JSON.stringify(body)});
  const response=await send({requestId:'wire-led-on',device:'led',action:true});assert.equal(response.status,202);
  await until(()=>messages.length===1);assert.deepEqual(messages[0],{device:'led',action:1});
  assert.equal(bridge.core.status().devices.led,false);assert.equal((await response.json()).status,'awaiting_report');
  await gateway.publishAsync('gateway/state',JSON.stringify({online:true,led:true}),{qos:1});
  await until(()=>bridge.core.status().devices.led===true);
  assert.equal((await (await send({requestId:'wire-led-on',device:'led',action:true})).json()).status,'observed');
  assert.equal(messages.length,1);
  await new Promise(resolve=>bridgeClient.close(resolve));await until(()=>!bridge.core.connected);
  assert.equal(bridge.core.status().sensorFresh,false);assert.equal(bridge.core.status().devices.led,null);
  assert.equal((await send({requestId:'offline-fan',device:'fan',action:true})).status,503);
});

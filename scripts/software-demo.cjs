// A local software demonstration only: no MQTT connection or real hardware commands.
const http=require('node:http');
const {createBridge}=require('../openharmony-app/cloud-server/bridge');
const token=process.env.DEMO_TOKEN||'local-software-demo-token';
const bridge=createBridge({mode:'demo',token,room:'studio-01',lightPolicy:true});
let sequence=0;
function refresh(){
  const devices=bridge.core.devices;
  bridge.core.demo({sensor:{temp:25.4,humi:52,light:620},devices:{fan:devices.fan??false,led:devices.led??false,pump:devices.pump??false}});
  bridge.core.updateForest({version:1,room:'studio-01',publisherId:'software-demo',sessionId:'demo-rest',sequence:++sequence,
    mode:'rest',focus:'unknown',totalTrees:7,healthyTrees:6,dormantEvents:2,growth:.65,health:90,progress:.72});
}
refresh();const heartbeat=setInterval(refresh,5000);
const server=http.createServer(async(req,res)=>{if(!await bridge.handle(req,res))res.writeHead(404).end();});
server.listen(Number(process.env.DEMO_PORT||18081),'127.0.0.1',()=>{
  console.log('Local SOFTWARE DEMO: http://127.0.0.1:'+server.address().port);
  console.log('Use the DEMO_TOKEN environment value, or the documented local demo token. No real devices are connected.');
});
function close(){clearInterval(heartbeat);bridge.close();server.closeAllConnections();server.close(()=>process.exit(0));}
process.on('SIGINT',close);process.on('SIGTERM',close);

import React,{useEffect,useRef,useState} from 'react';
import {createRoot} from 'react-dom/client';
import mqtt,{type MqttClient} from 'mqtt';
import {createScene,deviceNames,type Device,type Mode,type Devices,type Pose} from './scene';
import {telemetry,pose,actuators,deviceReport,expireDevices,wireCommand,automaticLight,roomName} from './state.js';
import './base.css';
import {VoiceControls,type VoiceResult} from './VoiceControls';
import {LearningForestPanel} from './LearningForestPanel';
import {forestMode,type LearningBridge} from './forest-state';
type Data={temp:number;humi:number;light:number};
type ReportMeta={online:boolean|null;manual:number;pumpLockout:boolean;policy:number};
type Envelope={kind:'pose'|'demo';sender:string;room:string;data:unknown};
type Config={url:string;user:string;password:string;room:string;source:'demo'|'live';sensor:string;control:string;state:string};
const initial:Config={url:location.protocol==='https:'?'wss://'+location.host+'/mqtt':'',user:'',password:'',room:roomName(new URLSearchParams(location.search).get('room')),source:'demo',sensor:'gateway/sensor',control:'gateway/control',state:'gateway/state'};
const startsFollowing=new URLSearchParams(location.search).get('view')==='follow';
function App(){
  const [forestView,setForestView]=useState(new URLSearchParams(location.search).get('world')!=='room'),[learningBridge,setLearningBridge]=useState<LearningBridge|null>(null);
  useEffect(()=>{api.current?.setWorld(forestView?'forest':'room');},[forestView]);
  useEffect(()=>{api.current?.setForest(learningBridge?.forest??null);},[learningBridge]);
  const [mode,setMode]=useState<Mode>(new URLSearchParams(location.search).get('view')==='follow'?'follow':'overview');
  const [source,setSource]=useState<'demo'|'live'>('demo'),[data,setData]=useState<Data|null>(startsFollowing?null:{temp:25.3,humi:60,light:1500}),[devices,setDevices]=useState<Devices>({fan:startsFollowing?null:false,led:startsFollowing?null:false,pump:startsFollowing?null:false});
  const [config,setConfig]=useState(initial),[draft,setDraft]=useState(initial),[dialog,setDialog]=useState(false),[connected,setConnected]=useState(false),[connectionMessage,setConnectionMessage]=useState(''),[notice,setNotice]=useState('演示模式下，操作仅改变虚拟设备。');
  const [auto,setAuto]=useState(true),[shaded,setShaded]=useState(false),[vr,setVr]=useState(false),[gaze,setGaze]=useState(0),[clock,setClock]=useState(Date.now()),[lastData,setLastData]=useState(0),[lastPose,setLastPose]=useState(0),[toast,setToast]=useState('');
  const [samples,setSamples]=useState<number[]>([]);
  const [sceneReady,setSceneReady]=useState(false);
  const [reportMeta,setReportMeta]=useState<ReportMeta|null>(null);
  // 局域网 HTTP 没有 randomUUID，使用同样可用的随机字节生成会话标识。
  const host=useRef<HTMLDivElement>(null),api=useRef<ReturnType<typeof createScene>|null>(null),client=useRef<MqttClient|null>(null),channel=useRef<BroadcastChannel|null>(null),session=useRef(crypto.randomUUID?.()??Array.from(crypto.getRandomValues(new Uint8Array(16)),n=>n.toString(16).padStart(2,'0')).join('')),configRef=useRef(config);
  const runtime=useRef({mode,source,data,devices,auto,shaded}),lastDevice=useRef({fan:0,led:0,pump:0}),desired=useRef<Partial<Devices>>({}),toastTimer=useRef<ReturnType<typeof setTimeout>|undefined>(undefined);
  runtime.current={mode,source,data,devices,auto,shaded};configRef.current=config;
  const showToast=(s:string)=>{setToast(s);clearTimeout(toastTimer.current);toastTimer.current=setTimeout(()=>setToast(''),3500);};
  function send(kind:'pose'|'demo',payload:unknown){const cfg=configRef.current;const m:Envelope={kind,sender:session.current,room:cfg.room,data:payload};channel.current?.postMessage(m);if(client.current?.connected)client.current.publish(`yunlian/vr/${cfg.room}/${kind}`,JSON.stringify(m),{qos:0,retain:false});}
  function receive(m:Envelope){if(!m||m.sender===session.current||m.room!==configRef.current.room||runtime.current.mode!=='follow')return;
    if(m.kind==='pose'){const p=pose(m.data);if(p){api.current?.setPose(p);setLastPose(Date.now());}}
    if(m.kind==='demo'&&runtime.current.source==='demo'){
      const v=m.data as {sensors?:unknown;devices?:unknown};const d=telemetry(v?.sensors),a=actuators(v?.devices);if(d&&a){setData(d);setDevices({fan:a.fan??null,led:a.led??null,pump:a.pump??null});setLastData(Date.now());}
    }
  }
  function command(device:Device,action?:boolean):VoiceResult{
    const reject=(message:string)=>{showToast(message);return {accepted:false,message};};
    const r=runtime.current;if(r.mode==='follow')return reject('旁观模式只能查看，请在操作端控制。');
    const next=action??!(desired.current[device]??r.devices[device]??false);
    if(r.source==='demo'){desired.current={};setDevices(d=>({...d,[device]:next}));const message=`演示：${deviceNames[device]}已${next?'开启':'关闭'}。`;setNotice(message+'未向实物发送指令。');return {accepted:true,message};}
    if(!client.current?.connected)return reject('请先连接学习环境的消息服务');
    if(reportMeta?.online===false)return reject('执行节点离线，等待重新连接');
    if(next&&(r.devices[device]===null||!lastDevice.current[device]||Date.now()-lastDevice.current[device]>20000))return reject('设备状态未知，请等待执行节点回传后再开启。');
    desired.current[device]=next;
    client.current.publish(configRef.current.control,wireCommand(device,next),{qos:0,retain:false},error=>{setNotice(error?'发送失败，请检查云端连接。':`${deviceNames[device]}${next?'开启':'关闭'}指令已交给 MQTT，等待设备状态上报。`);});
    return {accepted:true,message:`${deviceNames[device]}${next?'开启':'关闭'}指令已发送，等待设备反馈。`};
  }
  const commandRef=useRef(command);commandRef.current=command;
  useEffect(()=>{
    if(!host.current)return;
    try {api.current=createScene(host.current,p=>send('pose',p),d=>commandRef.current(d),v=>setGaze(v));api.current.setMode(runtime.current.mode);setSceneReady(true);}catch(e){setNotice('三维渲染启动失败，请使用支持 WebGL 的浏览器。');showToast(String(e));}
    if('BroadcastChannel' in window){channel.current=new BroadcastChannel('yunlian-spatial-studio');channel.current.onmessage=e=>receive(e.data);}
    const tick=setInterval(()=>setClock(Date.now()),1000);
    return ()=>{api.current?.dispose();channel.current?.close();client.current?.end();clearInterval(tick);clearTimeout(toastTimer.current);};
  },[]);
  useEffect(()=>{api.current?.setDevices(devices);},[devices]);
  useEffect(()=>{api.current?.setFlowActive(source==='demo'||(connected&&lastData>0&&clock-lastData<15000));},[source,connected,lastData,clock]);
  useEffect(()=>{api.current?.setTelemetry(data,source==='demo'?'演示数据':'实物传感数据');},[data,source]);
  useEffect(()=>{setSamples([]);},[source]);
  useEffect(()=>{if(data&&(mode!=='follow'||lastData))setSamples(v=>[...v.slice(-23),data.temp]);},[data]);
  useEffect(()=>{
    if(source!=='demo'||mode==='follow')return;
    const tick=()=>{const t=Date.now()/1000;const d={temp:Math.round((25.3+Math.sin(t/13)*.3)*10)/10,humi:Math.round((60+Math.sin(t/17)*.8)*10)/10,light:shaded?380:1500};setData(d);if(auto)setDevices(v=>({...v,led:automaticLight(d.light,v.led??false)}));};
    tick();const id=setInterval(tick,2000);return ()=>clearInterval(id);
  },[source,mode,auto,shaded]);
  useEffect(()=>{if(source==='demo'&&mode!=='follow'&&data)send('demo',{sensors:data,devices});},[data,devices,source,mode,connected]);
  useEffect(()=>{if(source==='live'){setDevices(v=>expireDevices(v,lastDevice.current,clock));const latest=Math.max(...Object.values(lastDevice.current));if(latest&&clock-latest>20000){setReportMeta(null);desired.current={};}}},[clock,source]);
  useEffect(()=>{document.body.classList.toggle('vr-active',vr);document.body.classList.toggle('following',mode==='follow');return ()=>{document.body.classList.remove('vr-active','following');};},[vr,mode]);
  useEffect(()=>{if(vr&&learningBridge?.forest?.fresh&&learningBridge.forest.mode==='learning'){exitVr();showToast('学习任务已继续，已退出 VR 休息视图');}},[learningBridge,forestView,vr]);
  function switchMode(next:Mode){setVr(false);setMode(next);setLastPose(0);api.current?.setMode(next);}
  async function enterVr(){if(mode==='follow')return;if((forestView&&!learningBridge?.forest?.fresh)||(learningBridge?.forest?.fresh&&learningBridge.forest.mode==='learning')){showToast('请连接森林终端，并先在终端暂停学习或开启休息模式');return;}try{if(!api.current)return;await api.current.enterVR();setMode('immersive');setVr(true);showToast('手机横放，允许转头感应后装入 VR BOX');}catch(e){showToast(e instanceof Error?e.message:'无法启用转头感应');}}
  function exitVr(){api.current?.exitVR();setVr(false);setGaze(0);setMode('immersive');}
  useEffect(()=>{const fn=(e:KeyboardEvent)=>{if(e.key==='Escape'&&vr)exitVr();};document.addEventListener('keydown',fn);return ()=>document.removeEventListener('keydown',fn);},[vr]);
  function disconnect(){client.current?.end(true);client.current=null;setConnected(false);setConnectionMessage('已断开云端。');if(source==='live'){setReportMeta(null);desired.current={};setData(null);setDevices({fan:null,led:null,pump:null});setLastData(0);setNotice('云端已断开，未接收实物数据。');}}
  function applyConnection(e:React.FormEvent<HTMLFormElement>){
    e.preventDefault();const cfg={...draft,room:roomName(draft.room)};
    if(cfg.url){try{const u=new URL(cfg.url);if(u.protocol!=='wss:'&&!(u.protocol==='ws:'&&['localhost','127.0.0.1'].includes(u.hostname)&&location.protocol==='http:'))throw new Error();}catch{setConnectionMessage('请填写 wss:// 地址；本机 HTTP 调试可使用 ws://localhost。');return;}}
    if(cfg.source==='live'&&!cfg.url){setConnectionMessage('实物模式需要 MQTT WebSocket 地址。');return;}
    if([cfg.sensor,cfg.control,cfg.state].some(x=>!x.trim()||/[+#\u0000]/.test(x))||new Set([cfg.sensor,cfg.control,cfg.state]).size!==3){setConnectionMessage('请使用三个不同、不含通配符的完整主题。');return;}
    client.current?.end(true);client.current=null;setConnected(false);setSource(cfg.source);setConfig(cfg);configRef.current=cfg;desired.current={};lastDevice.current={fan:0,led:0,pump:0};setReportMeta(null);setLastPose(0);setLastData(0);
    if(cfg.source==='live'){setData(null);setDevices({fan:null,led:null,pump:null});setNotice('等待真实数据。设备回传前保持状态未知。');}else{setData({temp:25.3,humi:60,light:1500});setDevices({fan:false,led:false,pump:false});setNotice('演示模式下，操作仅改变虚拟设备。');}
    const url=new URL(location.href);url.searchParams.set('room',cfg.room);history.replaceState(null,'',url);
    if(!cfg.url){setDialog(false);setConnectionMessage('');return;}
    setConnectionMessage('正在连接…');
    const c=mqtt.connect(cfg.url,{username:cfg.user||undefined,password:cfg.password||undefined,clientId:'yunlian-'+session.current,connectTimeout:10000,reconnectPeriod:3000,clean:true,protocolVersion:4});client.current=c;
    c.on('connect',()=>{if(client.current!==c)return;setConnected(true);setConnectionMessage('已连接');c.subscribe([`yunlian/vr/${cfg.room}/pose`,`yunlian/vr/${cfg.room}/demo`,...(cfg.source==='live'?[cfg.sensor,cfg.state]:[])],err=>{if(err){setConnectionMessage('主题订阅失败，请核对账号权限。');showToast('云端已连接，但主题订阅失败');}else{setDialog(false);showToast('云端已连接，同房间可同步场景');}});});
    c.on('message',(topic,buffer,packet)=>{if(client.current!==c||buffer.length>16384)return;let value:unknown;try{value=JSON.parse(buffer.toString());}catch{return;}
      if(topic===`yunlian/vr/${cfg.room}/pose`||topic===`yunlian/vr/${cfg.room}/demo`){receive(value as Envelope);return;}
      if(cfg.source==='live'&&topic===cfg.sensor){const d=telemetry(value);if(d){setData(d);setLastData(Date.now());}}
      if(cfg.source==='live'&&topic===cfg.state&&!packet.retain){const report=deviceReport(value);if(report){const now=Date.now();for(const key of Object.keys(report.devices) as Device[]){lastDevice.current[key]=now;if(report.devices[key]===desired.current[key])delete desired.current[key];}setDevices(v=>({...v,...report.devices}));if(report.meta.policy||report.meta.online!==null)setReportMeta(report.meta);if(report.meta.online===false){desired.current={};setNotice('执行节点离线，等待新的继电器反馈。');}else setNotice(report.meta.pumpLockout?'水泵已限时停机；原有湿度演示策略等待恢复，手动操作请先确认盆栽需要。':Object.keys(desired.current).length?'控制指令已发送，等待执行节点反馈。':'已收到执行节点的继电器控制电平反馈。');}}
    });
    c.on('error',()=>{if(client.current!==c)return;setConnectionMessage('连接失败，请检查地址、证书、账号和主题权限。');});
    c.on('close',()=>{if(client.current!==c)return;setConnected(false);setConnectionMessage('连接已断开，正在重连…');if(runtime.current.source==='live'){setDevices({fan:null,led:null,pump:null});lastDevice.current={fan:0,led:0,pump:0};setReportMeta(null);}});
  }
  async function copyLink(){const u=new URL(location.href);u.searchParams.set('view','follow');u.searchParams.set('room',config.room);u.searchParams.set('world',forestView?'forest':'room');try{await navigator.clipboard.writeText(u.href);showToast('旁观链接已复制；跨设备需连接同一云端和房间');}catch{showToast('当前浏览器无法复制，旁观地址：'+u.href);}}
  const waiting=mode==='follow'&&(!lastPose||clock-lastPose>4000),stale=source==='live'&&lastData>0&&clock-lastData>15000;
  const status=mode==='follow'?(waiting?'等待主页面共享视角':'正在跟随主页面'):connected?'云端已连接 · 主页面':'本机演示';
  const update=(key:keyof Config,value:string)=>setDraft(c=>({...c,[key]:value}));
  const deviceLabel=(key:Device)=>source==='live'&&reportMeta?.online===false?'执行节点离线':devices[key]===null?'状态未知':`${source==='demo'?'演示':'继电器反馈'} · ${devices[key]?'已开启':'已关闭'}${source==='live'&&reportMeta?.policy===1?' · '+((reportMeta.manual & (1<<(['fan','led','pump'] as Device[]).indexOf(key)))?'手动优先':'自动'):''}`;
  function resumeAuto():VoiceResult{
    if(mode==='follow')return {accepted:false,message:'旁观模式只能查看。'};
    if(source==='demo'){setAuto(true);return {accepted:true,message:'已恢复演示光照自动控制。'};}
    if(!client.current?.connected||reportMeta?.online!==true||reportMeta?.policy!==1||devices.fan===null||Date.now()-lastDevice.current.fan>20000)return {accepted:false,message:'请连接云端，并等待新版执行节点的新鲜反馈。'};
    client.current.publish(configRef.current.control,JSON.stringify({device:'all',mode:'auto'}),{qos:0,retain:false},error=>setNotice(error?'恢复自动控制指令发送失败。':'已请求恢复自动控制，等待网关状态上报。'));
    return {accepted:true,message:'已请求恢复自动控制，等待网关反馈。'};
  }
  return <div className="app antialiased">
    <aside className="rail"><a className="brand-icon" href="./" aria-label="鸿芯智学首页"><Glyph kind="cube"/></a><nav aria-label="场景快捷入口">{(['overview','immersive','follow'] as const).map((m,i)=><button key={m} className={mode===m?'active':''} onClick={()=>switchMode(m)} aria-label={['打开空间总览','打开沉浸视角','打开跟随演示'][i]} aria-pressed={mode===m}><Glyph kind={(['cube','vr','link'] as const)[i]}/><span>{['总览','沉浸','旁观'][i]}</span></button>)}</nav><span className="rail-label">STUDY SPACE</span><span className="rail-bottom">SH / 01</span></aside>
    <div className="workspace"><header><div className="brand"><strong>鸿芯智学</strong><span>学习森林与环境协同</span></div><div className="header-right"><time>{new Date(clock).toLocaleTimeString('zh-CN',{hour12:false,timeZone:'Asia/Shanghai'})}<small> CST</small></time><span id="sourceBadge" className={'badge '+(forestView?(learningBridge?.source==='live'?'live':'demo'):(source==='demo'?'demo':'live'))}>● {forestView?(learningBridge?.source==='demo'?'演示联动':learningBridge?'实物链路':'森林未连接'):(source==='demo'?'演示数据':stale?'数据已过期':lastData?'实物数据':'等待实物数据')}</span><button className="quiet connect-button" onClick={()=>{setDraft({...config});setDialog(true);}}><Glyph kind="cloud"/>云端连接 <span>↗</span></button></div></header>
    <main><div className="page-title"><div><div className="eyebrow"><span/> STUDY COMPANION / 学习陪伴空间</div><h1>{forestView?'学习森林':'学习环境舱'}<em>{forestView?'让学习成果生长':'让学习环境更舒适'}</em></h1><p>{forestView?'同步学习成果与桌面环境，在休息时走进自己的森林。':'查看学习桌、双板终端与环境节点，调节补光、通风和桌边养护设备。'}</p><div className="world-switch" aria-label="场景选择"><button className={forestView?'selected':''} aria-pressed={forestView} onClick={()=>setForestView(true)}>学习森林</button><button className={!forestView?'selected':''} aria-pressed={!forestView} onClick={()=>setForestView(false)}>学习环境舱</button></div></div><div className="room-label"><span>SESSION / 共享房间</span><strong>{config.room}</strong><button onClick={copyLink}>复制旁观链接 ↗</button></div></div>
    <div className="system-strip"><span><i className={'signal-dot '+(source==='live'&&!connected?'inactive':'')}/> {forestView?(learningBridge?(learningBridge.source==='demo'?'软件演示联动':'实物链路已接入'):'等待森林终端'):(source==='demo'?'模拟系统运行中':connected?'云端已连接':'等待云端连接')}</span><span><Glyph kind="cube"/> {sceneReady?'三维场景已载入':'三维场景载入中'}</span><span><Glyph kind="vr"/> {vr?'双眼 VR 模式':'支持手机 VR BOX'}</span><span className="strip-end">{mode==='follow'?'SPECTATOR / 旁观端':'CONTROLLER / 操作端'}</span></div>
    <div className="content-grid"><section className="scene-panel" aria-label="三维交互场景"><div className="scene-toolbar"><div className="segmented" aria-label="观看方式">{([['overview','空间总览'],['immersive','沉浸视角'],['follow','跟随演示']] as [Mode,string][]).map(([m,text],i)=><button key={m} data-mode={m} className={mode===m?'selected':''} aria-pressed={mode===m} onClick={()=>switchMode(m)}><Glyph kind={(['cube','vr','link'] as const)[i]}/>{text}</button>)}</div><span className="small-status"><i/>{status}</span></div>
      <div id="viewport" ref={host}><div className="scene-caption"><span className="scene-number">01</span><div><span className="scene-kicker">{forestView?'LEARNING FOREST / GROWTH':'STUDY ROOM / ENVIRONMENT'}</span><strong>{forestView?'每一次学习，都留下生长痕迹':'一张学习桌，连接观察与陪伴'}</strong><span>{forestView?forestMode(learningBridge?.forest??null):'双板终端 / 环境感知 / 桌面设备'}</span></div></div><div className="scene-corner" aria-hidden="true">3D SCENE<br/><b>X / Y / Z</b></div><div className="scene-hint">{mode==='overview'?'拖动旋转 · 滚轮缩放':mode==='follow'?(waiting?'等待主页面 · 跨设备请连接同一云端':'同视角旁观 · 当前为只读模式'):'拖动转头 · 使用右侧按钮操作设备'}</div><div className="scene-legend"><span/><span/>{forestView?'学习成果 · 状态同步':'自然光照 · 设备映射'}</div><div id="reticle" hidden={!vr}><i/></div><div id="vrHud" hidden={!vr}>{gaze<0?'未检测到转头数据，请检查手机权限或浏览器':forestView?'沉浸休息 · 自然转头观察森林':gaze>0?`保持注视 · ${Math.round(gaze*100)}%${gaze===1?' · 已触发，请移开视线':''}`:'注视设备按钮 3 秒完成操作'}</div></div>
      <div className="scene-footer"><div><span className="dot"/><span>{forestView?forestMode(learningBridge?.forest??null):(source==='demo'?'演示场景 · 尚未连接实物':stale?'实物数据过期 · 请检查设备链路':'云端实物模式 · 以最近接收数据为准')}</span></div><button className="primary" hidden={vr} disabled={mode==='follow'} onClick={enterVr}>◉ 进入手机 VR</button><button id="exitVr" hidden={!vr} onClick={exitVr}>退出 VR</button></div></section>
      {forestView?<LearningForestPanel room={config.room} readOnly={mode==='follow'} onState={setLearningBridge}/>:<aside className="control-panel"><div className="panel-heading"><h2><span className="heading-mark"/>环境感知<small>TELEMETRY</small></h2><span>{source==='demo'?(mode==='follow'&&waiting?'等待演示':'模拟采样'):lastData?`${Math.floor((clock-lastData)/1000)} 秒前`:'等待采集'}</span></div>
      <div className="metric"><span><i className="metric-icon">℃</i>空气温度<small>AHT30</small></span><div><strong id="temp">{data?.temp.toFixed(1)??'—'}</strong><small>℃</small></div><div className="sample-chart" title="本次会话最近24次温度采样"><svg viewBox="0 0 240 28" preserveAspectRatio="none" aria-label="本次会话温度采样曲线"><path d="M0 25 H240" stroke="#16394d" fill="none"/>{samples.length>1&&<polyline points={samples.map((v,i)=>`${i/(samples.length-1)*240},${23-(v-Math.min(...samples))/(Math.max(...samples)-Math.min(...samples)||1)*17}`).join(' ')} fill="none" stroke="#5bd5ff" strokeWidth="1.6"/>}</svg><span>{samples.length} 次采样 · {source==='demo'?'演示数据':'本次会话'}</span></div></div>
      <div className="metric"><span><i className="metric-icon">%</i>相对湿度</span><div><strong id="humi">{data?.humi.toFixed(1)??'—'}</strong><small>% RH</small></div><div className="metric-track"><i style={{width:(data?.humi??0)+'%'}}/></div></div>
      <div className="metric"><span><i className="metric-icon">☼</i>桌面光照</span><div><strong id="light">{data?Math.round(data.light).toLocaleString():'—'}</strong><small>Lux</small></div><div className="metric-track"><i style={{width:Math.min((data?.light??0)/2500*100,100)+'%'}}/></div></div>
      <div className="panel-heading device-heading"><h2><span className="heading-mark violet"/>桌面设备<small>CONTROL</small></h2><span>{source==='demo'?'模拟设备':'状态上报'}</span></div>
      {(['fan','led','pump'] as const).map(key=><div className="device-row" key={key}><div><strong>{deviceNames[key]}</strong><span id={key+'State'}>{deviceLabel(key)}</span></div><button id={key+'Btn'} className={'switch '+(devices[key]===null?'unknown':'')} role="switch" aria-checked={devices[key]===true} aria-label={'切换'+(deviceNames[key])} disabled={mode==='follow'||(source==='live'&&(!connected||reportMeta?.online===false))} onClick={()=>command(key)}><i/></button></div>)}
      {source==='live'&&<div className="automation-tools" aria-label="网关自动控制策略"><strong>{reportMeta?.policy===1?'学习环境自动调节':'等待新版固件状态'}</strong><p>环境调节策略 · 手动操作优先60秒</p><dl><dt>通风</dt><dd>≥30℃ 或 ≥80%RH 开启<br/>≤28℃ 且 ≤75%RH 关闭</dd><dt>补光</dt><dd>＜1000 Lux 开启<br/>＞1400 Lux 关闭</dd><dt>水泵</dt><dd>空气湿度＜40% 开启，＞55% 停止<br/>单次最多30秒 · 原有湿度演示策略</dd></dl>{reportMeta?.pumpLockout&&<p className="pump-lockout">水泵限时停机，养护前请人工确认</p>}<button className="quiet" id="resumeAutoBtn" disabled={mode==='follow'||!connected||reportMeta?.policy!==1||devices.fan===null||reportMeta?.online!==true} onClick={resumeAuto}>恢复自动控制</button><small>养护需人工判断；空气湿度不代表盆土缺水。反馈为继电器控制电平。</small></div>}
      {source==='demo'&&<div className="demo-tools"><span>试试环境联动</span><button disabled={mode==='follow'} onClick={()=>setShaded(!shaded)}>{shaded?'恢复传感器光照':'遮挡光照传感器'}</button><label><input type="checkbox" checked={auto} disabled={mode==='follow'} onChange={e=>setAuto(e.target.checked)}/>演示光照自动补光</label></div>}
      <VoiceControls following={mode==='follow'} context={config} source={source} connected={connected} data={data} fresh={lastData>0&&!stale} devices={devices} seen={lastDevice.current} meta={reportMeta} clock={clock} vr={vr} command={command} resume={resumeAuto} enter={enterVr} exit={exitVr}/>
      <p className="status-note" aria-live="polite">{mode==='follow'?'旁观模式只读。手机与电脑需连接相同云端、相同房间。':notice}</p></aside>}</div>
      <section className="bottom-strip" aria-label="学习陪伴链路示意"><div><span className="step">01</span><strong>看见学习</strong><p>A 端观察 · 桌面环境采集</p></div><span className="flow-arrow">··· 协同 →</span><div><span className="step">02</span><strong>陪伴成长</strong><p>B 端森林 · 补光与通风</p></div><span className="flow-arrow">··· 反馈 →</span><div><span className="step">03</span><strong>沉浸休息</strong><p>成果森林 · 手机 VR · 旁观</p></div><div className="prototype-note"><span className="signal-dot"/> 学习 · 环境 · 休息<br/>场景示意 / 实物效果待验收</div></section>
    </main><footer>鸿芯智学 / 学习与环境协同 <span>感知行为 · 留下成果 · 沉浸休息</span></footer></div>
    {dialog&&<ConnectionDialog config={draft} update={update} close={()=>setDialog(false)} submit={applyConnection} disconnect={disconnect} message={connectionMessage}/>}
    {toast&&<div id="toast" role="status" style={{display:'block'}}>{toast}</div>}
  </div>;
}
function ConnectionDialog({config:c,update,close,submit,disconnect,message}:{config:Config;update:(key:keyof Config,value:string)=>void;close:()=>void;submit:(e:React.FormEvent<HTMLFormElement>)=>void;disconnect:()=>void;message:string}){
  const ref=useRef<HTMLDialogElement>(null);useEffect(()=>{ref.current?.showModal();},[]);
  return <dialog ref={ref} onCancel={close}><form onSubmit={submit}><div className="dialog-title"><div><span className="eyebrow">CLOUD CONNECTION</span><h2>连接学习环境服务</h2></div><button type="button" className="close" onClick={close} aria-label="关闭">×</button></div><p>填写服务器已启用的 MQTT WebSocket 地址。手机与电脑使用同一房间，即可跨设备同步视角。</p>
    <label>数据来源<select value={c.source} onChange={e=>update('source',e.target.value)}><option value="demo">演示数据（可跨设备同步演示）</option><option value="live">实物数据（连接现有 MQTT）</option></select></label>
    <label>MQTT 安全 WebSocket 地址<input type="url" placeholder="wss://你的域名/mqtt" value={c.url} onChange={e=>update('url',e.target.value)} autoComplete="off"/></label>
    <div className="form-columns"><label>MQTT 用户名<input value={c.user} onChange={e=>update('user',e.target.value)} autoComplete="off"/></label><label>MQTT 密码<input type="password" value={c.password} onChange={e=>update('password',e.target.value)} autoComplete="off"/></label></div>
    <label>共享房间编号<input pattern="[A-Za-z0-9-]{3,32}" value={c.room} onChange={e=>update('room',e.target.value)} required maxLength={32}/></label>
    <details><summary>实物主题配置</summary>{([['sensor','传感数据主题'],['control','下行控制主题'],['state','设备状态主题']] as [keyof Config,string][]).map(([k,t])=><label key={k}>{t}<input value={c[k]} onChange={e=>update(k,e.target.value)} required/></label>)}</details>
    <p className="form-note">账号仅保留在当前页面内存。实物模式不会生成模拟读数；未收到新鲜设备反馈时显示“状态未知”。</p><div id="connectionError" role="alert">{message}</div><div className="dialog-actions"><button type="button" className="quiet" onClick={disconnect}>断开云端</button><button type="submit" className="primary">应用连接</button></div>
  </form></dialog>;
}
const reactRoot=createRoot(document.getElementById('root')!);
reactRoot.render(<App/>);
if(import.meta.hot)import.meta.hot.dispose(()=>reactRoot.unmount());

function Glyph({kind}:{kind:'cube'|'vr'|'link'|'cloud'}){return <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{kind==='cube'?<><path d="m12 3 9 5v9l-9 5-9-5V8zM3 8l9 5 9-5M12 13v9"/><path d="m7 5 9 5"/></>:kind==='vr'?<><path d="M4 7h16l2 11h-6l-4-4-4 4H2z"/><circle cx="7" cy="11" r="1"/><circle cx="17" cy="11" r="1"/></>:kind==='link'?<><path d="m9 15 6-6m-5-3 2-2a5 5 0 0 1 7 7l-2 2m-3 5-2 2a5 5 0 0 1-7-7l2-2"/></>:<><path d="M7 18h11a4 4 0 0 0 0-8h-1a6 6 0 0 0-11-2 5 5 0 0 0 1 10Z"/><path d="m9 13 3-3 3 3m-3-3v8"/></>}</svg>}


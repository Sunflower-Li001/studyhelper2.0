import React,{useEffect,useRef,useState} from 'react';
import {VoiceEngine} from './voice-engine';
import {parseVoiceCommand} from './voice-commands.js';
import {deviceNames,type Device,type Devices} from './scene';

export type VoiceResult={accepted:boolean;message:string};
type Props={following:boolean;context:object;source:'demo'|'live';connected:boolean;data:{temp:number;humi:number;light:number}|null;fresh:boolean;devices:Devices;seen:Record<Device,number>;meta:{online:boolean|null;manual:number;policy:number}|null;clock:number;vr:boolean;command:(device:Device,action:boolean)=>VoiceResult;resume:()=>VoiceResult;enter:()=>void;exit:()=>void};
export function VoiceControls(props:Props){
  const [enabled,setEnabled]=useState(false),[loading,setLoading]=useState(false),[status,setStatus]=useState('装入 VR 前开启麦克风'),[heard,setHeard]=useState(''),[reply,setReply]=useState('');
  const engine=useRef<VoiceEngine|null>(null),current=useRef(props),active=useRef(false),speaking=useRef(false),speechTimer=useRef<ReturnType<typeof setTimeout>|undefined>(undefined),speechId=useRef(0),pending=useRef(new Map<Device,{action:boolean;sent:number;expires:number}>()),autoPending=useRef(0);
  current.current=props;
  function stop(){active.current=false;engine.current?.stop();engine.current=null;setEnabled(false);setLoading(false);pending.current.clear();autoPending.current=0;clearTimeout(speechTimer.current);speechId.current++;speaking.current=false;window.speechSynthesis?.cancel();}
  function say(text:string){
    setReply(text);if(!active.current)return;
    if(!window.speechSynthesis){setStatus('浏览器没有语音播报，请查看文字反馈');return;}
    const id=++speechId.current;clearTimeout(speechTimer.current);speaking.current=true;engine.current?.pause(true);window.speechSynthesis.cancel();
    const speech=new SpeechSynthesisUtterance(text);speech.lang='zh-CN';speech.rate=1.05;
    const voices=window.speechSynthesis.getVoices();speech.voice=voices.find(v=>/^zh[-_]CN/i.test(v.lang))??voices.find(v=>/^zh/i.test(v.lang))??null;
    const end=()=>{if(id!==speechId.current)return;clearTimeout(speechTimer.current);speechTimer.current=setTimeout(()=>{if(id!==speechId.current)return;speaking.current=false;engine.current?.pause(false);},450);};
    speech.onend=end;speech.onerror=()=>{setStatus('语音播报不可用，文字反馈仍可查看');end();};
    speechTimer.current=setTimeout(()=>{window.speechSynthesis.cancel();end();},20000);
    window.speechSynthesis.speak(speech);
  }
  function recognize(text:string,final:boolean){
    if(!active.current||speaking.current)return;
    setHeard(text.replace(/\s/g,''));if(!final)return;
    const intent=parseVoiceCommand(text);if(!intent){say('未识别为完整指令，请一次说一条，例如打开风扇。');return;}
    const p=current.current;
    if(intent.kind==='stop'){stop();setStatus('语音已关闭');setReply('语音已关闭，重新使用需点击开启。');if(window.speechSynthesis){const end=new SpeechSynthesisUtterance('语音已关闭。');end.lang='zh-CN';window.speechSynthesis.speak(end);}return;}
    if(intent.kind==='exit'){p.exit();say('已退出双眼模式。');return;}
    if(intent.kind==='environment'){
      if(!p.data||(p.source==='live'&&(!p.connected||!p.fresh))){say('暂时没有新鲜的环境数据，请检查云端连接。');return;}
      say(`${p.source==='demo'?'演示数据。':''}空气温度${p.data.temp.toFixed(1)}摄氏度，相对湿度百分之${p.data.humi.toFixed(1)}，光照${Math.round(p.data.light)}勒克斯。`);return;
    }
    if(intent.kind==='status'){
      say((p.source==='demo'?'演示状态。':'设备回传。')+(['fan','led','pump'] as Device[]).map(d=>`${deviceNames[d]}${p.devices[d]===null?'状态未知':p.devices[d]?'已开启':'已关闭'}`).join('，')+'。');return;
    }
    if(p.following){say('旁观模式只能查看，请在操作端控制设备。');return;}
    if(intent.kind==='auto'){
      const result=p.resume();if(result.accepted&&p.source==='live')autoPending.current=Date.now();say(result.message);return;
    }
    if(intent.kind==='device'){
      const device=intent.device as Device;
      const result=p.command(device,intent.action!);
      if(result.accepted&&p.source==='live')pending.current.set(device,{action:intent.action!,sent:Date.now(),expires:Date.now()+10000});
      say(result.message);
    }
  }
  async function start(){
    if(loading||enabled)return;
    active.current=true;setLoading(true);setReply('');setHeard('');
    // Prime the phone's speech output during the same user gesture as microphone permission.
    if(window.speechSynthesis){window.speechSynthesis.getVoices();const prime=new SpeechSynthesisUtterance('');prime.lang='zh-CN';window.speechSynthesis.speak(prime);}
    const instance=new VoiceEngine(recognize,setStatus,message=>{stop();setStatus(message);setReply(message);});engine.current=instance;
    await instance.start();if(engine.current===instance&&active.current){setLoading(false);setEnabled(true);say('语音已开启。可以说打开风扇，或播报环境。');}
  }
  useEffect(()=>{if(props.following&&(enabled||loading)){stop();setStatus('旁观模式请在操作端开启语音');}},[props.following]);
  useEffect(()=>{if(enabled||loading){stop();setStatus('连接配置已更改，请重新开启语音');}},[props.context]);
  useEffect(()=>{
    if(!active.current)return;
    const messages:string[]=[];
    for(const [device,request] of pending.current){
      if(props.source!=='live'||!props.connected||props.meta?.online===false){pending.current.delete(device);messages.push(`${deviceNames[device]}未确认执行，设备连接已断开。`);}
      else if(props.seen[device]>=request.sent&&props.devices[device]===request.action){pending.current.delete(device);messages.push(`收到设备反馈，${deviceNames[device]}已${request.action?'开启':'关闭'}。`);}
      else if(props.clock>request.expires){pending.current.delete(device);messages.push(`${deviceNames[device]}未在十秒内确认，请检查执行节点。`);}
    }
    if(autoPending.current){
      if(props.source!=='live'||!props.connected){autoPending.current=0;messages.push('连接已断开，未确认自动控制。');}
      else if(props.meta?.policy===1&&props.meta.online===true&&props.meta.manual===0&&Object.values(props.seen).some(t=>t>=autoPending.current)){autoPending.current=0;messages.push('网关反馈，已恢复自动控制。');}
      else if(props.clock>autoPending.current+10000){autoPending.current=0;messages.push('未收到恢复自动控制的确认。');}
    }
    if(messages.length)say(messages.join(''));
  },[props.clock,props.devices,props.meta,props.connected,props.source]);
  useEffect(()=>()=>{active.current=false;engine.current?.stop();clearTimeout(speechTimer.current);window.speechSynthesis?.cancel();},[]);
  useEffect(()=>{const visibility=()=>{if(document.hidden&&active.current){stop();setStatus('页面进入后台，语音已关闭，请返回后重新开启');}};document.addEventListener('visibilitychange',visibility);return()=>document.removeEventListener('visibilitychange',visibility);},[]);
  return <section className={'voice-tools '+(enabled?'listening':'')} aria-label="语音控制">
    <div className="voice-heading"><strong>语音控制</strong><button id="voiceBtn" className="quiet" aria-pressed={enabled} disabled={props.following} onClick={()=>{if(enabled||loading){stop();setStatus('语音已关闭');}else void start();}}>{loading?'取消加载':enabled?'关闭语音':'开启语音'}</button></div>
    <p id="voiceStatus" role="status">{status}</p>
    <p className="voice-examples">“打开桌面风扇” · “开启学习补光” · “关闭水泵”<br/>“播报环境” · “播报状态” · “恢复自动控制”<br/>“退出虚拟现实” · “停止语音”</p>
    <p className="voice-privacy">中文在本机识别，不上传麦克风音频。首次加载约42MB；请保持页面在前台。</p>
    {heard&&<p id="voiceHeard">听到：{heard}</p>}{reply&&<p id="voiceReply" aria-live="polite">{reply}</p>}
    {enabled&&!props.vr&&<button className="primary" onClick={props.enter}>语音已就绪，进入 VR</button>}
    {props.vr&&<div className="voice-vr-status" aria-hidden="true">{[0,1].map(i=><div key={i}><b>{enabled?'● 语音已开启':loading?'语音加载中':'语音未开启'}</b><span>{heard?'听到：'+heard:status}</span><span>{reply}</span></div>)}</div>}
  </section>;
}

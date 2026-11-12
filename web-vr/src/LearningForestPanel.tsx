import React,{useEffect,useRef,useState} from 'react';
import {decodeLearningBridge,forestMode,type LearningBridge} from './forest-state';
import './learning-forest.css';

type Props={room:string;readOnly:boolean;onState:(state:LearningBridge|null)=>void};
export function LearningForestPanel({room,readOnly,onState}:Props){
  const [url,setUrl]=useState(location.protocol==='https:'?location.origin:'http://127.0.0.1:8081');
  const [token,setToken]=useState(''),[connection,setConnection]=useState<{url:string;token:string}|null>(null);
  const [state,setState]=useState<LearningBridge|null>(null),[message,setMessage]=useState('连接森林终端，查看学习成果与桌面环境。');
  const [busy,setBusy]=useState(false);const callback=useRef(onState);callback.current=onState;
  const commandSequence=useRef(0),commands=useRef(new Set<AbortController>());
  const generation=useRef(0);
  useEffect(()=>{
    generation.current++;
    if(!connection){setState(null);callback.current(null);return;}
    let active=true;let timer:ReturnType<typeof setTimeout>;let request:AbortController|null=null;
    async function poll(){
      request=new AbortController();const timeout=setTimeout(()=>request?.abort(),5000);
      try{
        const response=await fetch(connection!.url+'/api/bridge/status',{headers:{Authorization:'Bearer '+connection!.token},cache:'no-store',signal:request.signal});
        if(!response.ok)throw new Error(response.status===401?'连接令牌不正确':'森林服务暂不可用');
        const next=decodeLearningBridge(await response.json(),room);if(!next)throw new Error('森林数据与当前房间不匹配');
        if(active){setState(next);callback.current(next);setMessage(next.source==='demo'?'演示联动：设备状态为软件模拟。':'已连接实物链路，设备动作以状态回报为准。');}
      }catch(error){if(active){setState(null);callback.current(null);setMessage(error instanceof Error?error.message:'森林连接中断');}}
      finally{clearTimeout(timeout);if(active)timer=setTimeout(poll,2000);}
    }
    poll();return()=>{generation.current++;active=false;clearTimeout(timer);request?.abort();commands.current.forEach(value=>value.abort());commands.current.clear();setBusy(false);};
  },[connection,room]);
  function connect(event:React.FormEvent){
    event.preventDefault();try{
      const target=new URL(url);if(!['http:','https:'].includes(target.protocol)||target.username||target.password||target.search||target.hash)throw new Error('请填写不含账号和查询参数的 HTTP(S) 服务地址');
      if(location.protocol==='https:'&&target.protocol!=='https:')throw new Error('HTTPS 页面需要 HTTPS 森林服务');
      if(token.length<16)throw new Error('请输入完整的森林连接令牌');
      setConnection({url:target.href.replace(/\/$/,''),token});setMessage('正在连接森林终端…');
    }catch(error){setMessage(error instanceof Error?error.message:'连接配置不正确');}
  }
  async function control(device:'led'|'fan'|'pump',action:boolean){
    if(!connection||busy||!state?.connected||readOnly)return;
    if(device==='pump'&&action&&!window.confirm('启动实物水泵 2 秒？请确认接线、水源和盆栽位置。'))return;
    const controller=new AbortController();commands.current.add(controller);setBusy(true);const started=generation.current;
    const timeout=setTimeout(()=>controller.abort(),5000);
    const requestId='vr-'+crypto.getRandomValues(new Uint32Array(2)).join('-')+'-'+(++commandSequence.current);
    try{
      const response=await fetch(connection.url+'/api/bridge/control',{method:'POST',headers:{Authorization:'Bearer '+connection.token,'Content-Type':'application/json'},
        body:JSON.stringify({requestId,device,action,...(device==='pump'&&action?{confirmed:true,durationMs:2000}:{})}),signal:controller.signal});
      if(!response.ok)throw new Error('控制未被接受，请等待有效设备状态或检查水泵锁定');
      const reply=await response.json();if(reply.requestId!==requestId||!['awaiting_report','observed'].includes(reply.status))throw new Error('设备未确认控制请求');
      if(!controller.signal.aborted)setMessage('指令已受理，等待设备状态回报。');
    }catch(error){if(generation.current===started)setMessage(controller.signal.aborted?'控制请求超时，请以设备状态回报为准':error instanceof Error?error.message:'控制请求失败');}
    finally{clearTimeout(timeout);commands.current.delete(controller);if(generation.current===started)setBusy(false);}
  }
  const f=state?.forest??null;
  return <aside className="control-panel learning-panel" aria-label="学习森林数据">
    <div className="panel-heading"><h2><span className="heading-mark"/>学习森林<small>STUDY FOREST</small></h2><span>{state?.source==='demo'?'演示联动':state?'实物链路':'未连接'}</span></div>
    <div className="forest-summary"><span className="forest-overline">每一次学习，都留下生长痕迹</span><strong>{f?.totalTrees??'—'}<small> 棵成果树</small></strong><p aria-live="polite">{forestMode(f)}</p>
      <div className="forest-progress"><i style={{width:(f?.progress??0)*100+'%'}}/></div>
      <div className="forest-facts"><span>健康成果 <b>{f?.healthyTrees??'—'}</b></span><span>累计休眠 <b>{f?.dormantEvents??'—'}</b></span><span>本轮成长 <b>{f?Math.round(f.growth*100)+'%':'—'}</b></span></div>
      {f&&f.totalTrees>36&&<small>场景展示前 36 棵，统计保留全部成果。</small>}
    </div>
    <div className="forest-environment"><span>桌面环境</span><strong>{state?.sensorFresh&&state.sensor?`${state.sensor.temp.toFixed(1)} ℃ / ${state.sensor.humi.toFixed(0)} %RH / ${Math.round(state.sensor.light)} Lux`:'等待有效采集数据'}</strong></div>
    {(['led','fan','pump'] as const).map(device=><div className="device-row" key={device}><div><strong>{device==='led'?'学习补光':device==='fan'?'桌面通风':'盆栽养护水泵'}</strong><span>{state?.devices[device]===null||!state?'状态未知':`${state.source==='demo'?'模拟反馈':'继电器反馈'} · ${state.devices[device]?'已开启':'已关闭'}`}</span></div>
      <button className={'switch '+(!state||state.devices[device]===null?'unknown':'')} role="switch" aria-label={'切换'+device} aria-checked={state?.devices[device]===true}
        disabled={readOnly||!state?.connected||!state.online||state.devices[device]===null||busy} onClick={()=>control(device,!state?.devices[device])}><i/></button></div>)}
    <p className="forest-rest-hint">进入 VR 前，请在森林终端开启“休息 / VR 模式”，暂停学习观察。返回学习后手动继续任务。</p>
    <details className="forest-connect" open={!connection}><summary>连接森林终端</summary><form onSubmit={connect}>
      <label>森林服务地址<input type="url" value={url} onChange={e=>setUrl(e.target.value)} required autoComplete="off"/></label>
      <label>连接令牌<input type="password" value={token} onChange={e=>setToken(e.target.value)} required minLength={16} autoComplete="off"/></label>
      <div className="forest-connect-actions"><button type="submit" className="primary">连接森林</button><button type="button" className="quiet" onClick={()=>setConnection(null)}>断开</button></div>
      <small>房间：{room}。令牌仅保留在当前页面内存。</small>
    </form></details><p className="status-note" role="status">{message}</p>
  </aside>;
}

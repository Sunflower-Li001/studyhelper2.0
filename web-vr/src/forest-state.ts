export type ForestState = {
  version:number; room:string; publisherId:string; sessionId:string; sequence:number;
  mode:'idle'|'learning'|'paused'|'rest'|'finished'; focus:'learning'|'distracted'|'away'|'unknown';
  totalTrees:number; healthyTrees:number; dormantEvents:number; growth:number; health:number; progress:number;
  revision:number; fresh:boolean;
};
export type LearningBridge = {
  version:number; room:string; source:'demo'|'live'; connected:boolean; online:boolean; sensorFresh:boolean;
  sensor:{temp:number;humi:number;light:number}|null;
  devices:{fan:boolean|null;led:boolean|null;pump:boolean|null}; forest:ForestState|null;
};
const record=(value:unknown):value is Record<string,unknown>=>!!value&&typeof value==='object'&&!Array.isArray(value);
const bounded=(value:unknown,min:number,max:number):value is number=>typeof value==='number'&&Number.isFinite(value)&&value>=min&&value<=max;
const count=(value:unknown,max:number)=>bounded(value,0,max)&&Number.isSafeInteger(value);
export function decodeLearningBridge(value:unknown,room:string):LearningBridge|null {
  if(!record(value)||value.version!==1||value.room!==room||!['demo','live'].includes(String(value.source))
    ||typeof value.connected!=='boolean'||typeof value.online!=='boolean'||typeof value.sensorFresh!=='boolean'||!record(value.devices))return null;
  if(!['fan','led','pump'].every(key=>value.devices!==null&&record(value.devices)&&(typeof value.devices[key]==='boolean'||value.devices[key]===null)))return null;
  if(value.sensor!==null&&(!record(value.sensor)||!bounded(value.sensor.temp,-50,100)||!bounded(value.sensor.humi,0,100)||!bounded(value.sensor.light,0,200000)))return null;
  if(value.sensorFresh&&value.sensor===null)return null;
  if(value.forest!==null){
    const f=value.forest;
    if(!record(f)||f.version!==1||f.room!==room||typeof f.fresh!=='boolean'||!count(f.revision,Number.MAX_SAFE_INTEGER)
      ||!count(f.sequence,Number.MAX_SAFE_INTEGER)||f.sequence===0||!['idle','learning','paused','rest','finished'].includes(String(f.mode))
      ||!['learning','distracted','away','unknown'].includes(String(f.focus))||!count(f.totalTrees,100000)
      ||!count(f.healthyTrees,f.totalTrees as number)||!count(f.dormantEvents,100000)
      ||!bounded(f.growth,0,1)||!bounded(f.health,0,100)||!bounded(f.progress,0,1))return null;
    for(const key of ['publisherId','sessionId'])if(typeof f[key]!=='string'||!/^[a-zA-Z0-9_-]{1,64}$/.test(f[key] as string))return null;
  }
  return value as unknown as LearningBridge;
}
export function forestMode(forest:ForestState|null):string {
  if(!forest)return '等待森林终端';
  if(!forest.fresh)return '连接已过期 · 成果保持';
  return {idle:'等待学习任务',learning:forest.focus==='unknown'?'学习中 · 证据待确认':'学习任务进行中',paused:'任务已暂停',rest:'沉浸休息中',finished:'本轮学习已完成'}[forest.mode];
}
export function treeLayout(forest:ForestState|null) {
  const count=Math.min(forest?.totalTrees??0,36);
  return Array.from({length:count},(_,i)=>{
    const angle=i*2.399963229728653,radius=2.8+Math.sqrt(i)*.86;
    return {x:Math.cos(angle)*radius,z:Math.sin(angle)*radius,healthy:i<(forest?.healthyTrees??0),scale:.75+(i%4)*.12};
  });
}

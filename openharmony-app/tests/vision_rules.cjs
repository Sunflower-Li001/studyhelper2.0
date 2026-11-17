// Run with Node >=24. SDK/network calls are mocked; no key is read and no request is sent.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const { stripTypeScriptTypes } = require('node:module');
const root = path.resolve(__dirname, '..');
const base = path.join(root, 'entry/src/main/ets');
let clock = 100000;
let requests = [];
let destroyed = 0;
let reply = async () => ({responseCode: 200, result: JSON.stringify({choices: [{message: {content: '{}'}}]})});
const sdk = {systemDateTime: {getTime: () => clock}};
const http = {RequestMethod: {POST: 'POST', GET: 'GET'}, HttpDataType:{STRING:0,OBJECT:1}, createHttp: () => ({
  request: async (url, options) => { requests.push({url, options}); return reply(); },
  destroy: () => { destroyed++; }
})};
const localNative = {initialize:async()=>'{"initialized":true}',infer:async()=>'{"backend":"rknn","elapsedMs":1,"detections":[]}',release:async()=>'{"released":true}',status:()=>'{"initialized":false}'};
const uartMock = {opened:false, received:[], written:[], limit:4096,
  openUart(){this.opened=true;return true;},closeUart(){this.opened=false;},
  readData(){if(!this.opened)throw Error('UART closed');return this.received.shift()??new Uint8Array();},
  writeData(bytes){if(!this.opened)throw Error('UART closed');const n=Math.min(bytes.length,this.limit);this.written.push(...bytes.slice(0,n));return n;}};
const imageKit = {image: {ComponentType: {JPEG: 1}, PixelMapFormat:{RGBA_8888:3}, createImageSource: () => ({
  createPixelMap: async () => ({getImageInfo:async()=>({size:{width:1,height:1}}),getBytesNumberPerRow:()=>4,getPixelBytesNumber: () => 4, readPixelsToBuffer: async () => {}, release: async () => {}}),
  release: async () => {}
}),createImagePacker:()=>({packing:async()=>new ArrayBuffer(2),release:async()=>{}})}};
const preferenceValues = new Map();
let preferenceFlushes = 0;
const preferenceSdk = {preferences:{getPreferencesSync:()=>({
  getSync:(key,fallback)=>preferenceValues.get(key)??fallback,
  putSync:(key,value)=>preferenceValues.set(key,value),
  flush:async()=>{preferenceFlushes++;}
})}};
const audioEvents=[];
const audioSdk={audio:{AudioSamplingRate:{SAMPLE_RATE_24000:24000,SAMPLE_RATE_44100:44100},AudioChannel:{CHANNEL_1:1},
  AudioSampleFormat:{SAMPLE_FORMAT_S16LE:1},AudioEncodingType:{ENCODING_TYPE_RAW:0},StreamUsage:{STREAM_USAGE_NOTIFICATION:1},
  createAudioRenderer:async options=>{
    audioEvents.push({event:'create',options});
    return {getBufferSize:async()=>4,start:async()=>audioEvents.push({event:'start'}),
      write:async buffer=>{const length=Math.min(2,buffer.byteLength);audioEvents.push({event:'write',bytes:[...new Uint8Array(buffer).slice(0,length)]});return length;},
      drain:async()=>audioEvents.push({event:'drain'}),stop:async()=>audioEvents.push({event:'stop'}),release:async()=>audioEvents.push({event:'release'})};
  }
}};
require.extensions['.ets'] = (module, filename) => {
  let source = fs.readFileSync(filename, 'utf8');
  const names = [...source.matchAll(/export\s+(?:class|enum|const)\s+(\w+)/g)].map(m => m[1]);
  source = source.replace(/import\s+\{([^}]+)\}\s+from\s+['"]([^'"]+)['"];?/g,
    (_, names, target) => `const {${names.replace(/\bas\s+/g, ': ')}}=require('${target}');`);
  source = source.replace(/import\s+(\w+)\s+from\s+['"]([^'"]+)['"];?/g,
    (_, name, target) => `const ${name}=require('${target}');`);
  source = source.replace(/export\s+(class|enum|const)\s/g, '$1 ');
  const originalRequire = module.require.bind(module);
  module.require = target => {
    if (target === '@kit.BasicServicesKit') return sdk;
    if (target === '@ohos.net.http') return http;
    if (target === 'libstudy_yolo.so') return localNative;
    if (target === 'libstudy_uart.so') return uartMock;
    if (target === './LocalAiConfig') return {DEEPSEEK_API_KEY: 'test-key-not-a-real-secret'};
    if (target === './LocalBridgeConfig') return {BRIDGE_ENABLED:true,BRIDGE_URL:'http://bridge-test.invalid',BRIDGE_ROOM:'studio-01',BRIDGE_TOKEN:'mock-bridge-token-for-tests',CLOUD_API_TOKEN:''};
    if (target === '@kit.ImageKit') return imageKit;
    if (target === '@kit.CameraKit') return {camera:{CameraFormat:{CAMERA_FORMAT_JPEG:2000,CAMERA_FORMAT_YUV_420_SP:1003}}};
    if (target === '@kit.AbilityKit' || target === '@ohos.net.socket') return {};
    if (target === '@ohos.base') return {};
    if (target === '@kit.ArkData') return preferenceSdk;
    if (target === '@kit.AudioKit') return audioSdk;
    if (target === '@kit.PerformanceAnalysisKit') return {hilog:{warn(){},info(){},error(){}}};
    if (target === '@ohos.buffer') return Buffer;
    if (target === './LocalDeploymentConfig') return {CLOUD_HOST:'http://local-test.invalid'};
    if (target === '@ohos.util') return {TextEncoder:class {encodeInto(s){return new TextEncoder().encode(s);}},Base64Helper: class {
      encodeToStringSync(a) {return Buffer.from(a).toString('base64');}
      decodeSync(a) {return new Uint8Array(Buffer.from(a,'base64'));}
    }};
    return originalRequire(target);
  };
  module._compile(stripTypeScriptTypes(source, {mode: 'transform'}) + '\nmodule.exports={' + names.join(',') + '};', filename);
};
const load = (name, folder = 'service') => require(path.join(base, folder, name + '.ets'));
const {DetectionSignal: D} = load('DetectionSignal', 'model');
const {FocusState: F} = load('FocusState', 'model');
const {RewardLevel: L} = load('RewardLevel', 'model');
const {VisionVerdictParser: P} = load('VisionVerdictParser');
const {FocusDetectService: S} = load('FocusDetectService');
const {AttentionReminderService: Reminders} = load('AttentionReminderService');
const {TreeGrowthService: T} = load('TreeGrowthService');
const {RewardService: R} = load('RewardService');
const {SessionHistoryService: H} = load('SessionHistoryService');
const {MessageCodec: M} = load('MessageCodec', 'sync');
const {ServerAiService: API} = load('ServerAiService');
const {AiFocusAnalyzer: AI} = load('AiFocusAnalyzer');
const {CameraPreviewService: Camera} = load('CameraPreviewService');
const results = [];
const observation = changes => JSON.stringify({signal: 'learning', person_count: 1, evidence: 'writing', confidence: 0.83, reasoning: 'Visible pen on paper', ...changes});
const flush = () => new Promise(resolve => setImmediate(resolve));
async function test(name, fn) {
  try { await fn(); results.push({name, passed: true}); }
  catch (error) { results.push({name, passed: false, error: error.message}); }
}
function pageMethod(file, name, globals = {}) {
  const lines = fs.readFileSync(path.join(base, 'pages', file + '.ets'), 'utf8').split(/\r?\n/);
  const start = lines.findIndex(line => line.startsWith('  private ' + name + '(') || line.startsWith('  private async ' + name + '('));
  assert(start >= 0);
  let end = start + 1;
  while (end < lines.length && !/^  (?:private |build\(|aboutTo)/.test(lines[end])) end++;
  const text = 'class Extracted {\n' + lines.slice(start, end).join('\n') + '\n}\nExtracted.prototype.' + name;
  return vm.runInNewContext(stripTypeScriptTypes(text, {mode: 'transform'}), {...globals});
}
(async () => {
  await test('Only explicit reading/writing evidence permits learning; score is preserved', () => {
    for (const evidence of ['reading', 'writing']) {
      const verdict = P.parse(observation({evidence}), 123);
      assert.equal(verdict.signal, D.NORMAL); assert.equal(verdict.confidence, 0.83); assert.equal(verdict.ts, 123);
    }
  });
  await test('Ambiguous, low-score, multi-person and mismatched evidence stay unknown', () => {
    for (const changes of [{confidence: 0.69}, {person_count: 2}, {person_count: 0}, {evidence: 'unclear'},
      {signal: 'normal'}, {evidence: 'phone_use'}, {confidence: 1.5}, {confidence: '0.9'}, {person_count: -1}]) {
      assert.equal(P.parse(observation(changes), 123).signal, D.UNKNOWN);
    }
    for (const value of ['', '[]', 'null', 'bad json', '{}', 'err_missing_ai_api_key']) assert.equal(P.parse(value, 123).signal, D.UNKNOWN);
  });
  await test('Vision transport failures stay unknown and expose an actionable cause', () => {
    for (const [response, expected] of [['http_401','API Key'],['http_402','余额'],['http_429','受限'],['http_503','暂不可用'],['http_200','缺少识别内容'],['err_request_2300028','超时']]) {
      const verdict=P.parse(response,123);
      assert.equal(verdict.signal,D.UNKNOWN);assert.equal(verdict.confidence,0);assert.equal(verdict.ts,123);
      assert(verdict.reasoning.includes(expected),response);
    }
  });
  await test('Away requires empty-seat evidence; phone behavior maps to suspected deviation', () => {
    assert.equal(P.parse(observation({signal:'away', person_count:0, evidence:'empty_seat'}), 123).signal, D.NO_FACE);
    assert.equal(P.parse(observation({signal:'away', person_count:0, evidence:'unclear'}), 123).signal, D.UNKNOWN);
    assert.equal(P.parse(observation({signal:'distracted', evidence:'phone_use'}), 123).signal, D.DISTRACTED);
  });
  await test('Missing evidence or unsupported signals immediately clear a confirmed state', () => {
    const s = new S(); assert.equal(s.nextState(D.NORMAL), F.FOCUSED);
    assert.equal(s.nextState(D.UNKNOWN), F.IDLE); assert.equal(s.nextState('unexpected'), F.IDLE);
  });
  await test('Brief ambiguous frames keep the learning display for at most ten seconds', () => {
    const saved=clock;const s=new S();
    try{
      s.nextState(D.NORMAL,1);assert.equal(s.isObserving(),false);
      assert.equal(s.nextState(D.UNKNOWN,2),F.FOCUSED);assert.equal(s.isObserving(),true);
      clock+=6000;assert.equal(s.nextState(D.UNKNOWN,3),F.FOCUSED);
      clock+=3999;assert.equal(s.nextState(D.UNKNOWN,3),F.FOCUSED);
      clock+=1;assert.equal(s.nextState(D.UNKNOWN,3),F.IDLE);assert.equal(s.isObserving(),false);
      clock+=1;assert.equal(s.nextState(D.UNKNOWN,4),F.IDLE);
    }finally{clock=saved;}
  });
  await test('Reading recovery and clear absence end the observation buffer', () => {
    const s=new S();s.nextState(D.NORMAL,1);s.nextState(D.UNKNOWN,2);
    assert.equal(s.nextState(D.NORMAL,3),F.FOCUSED);assert.equal(s.isObserving(),false);
    s.nextState(D.UNKNOWN,4);s.nextState(D.NO_FACE,5);assert.equal(s.isObserving(),false);
    assert.equal(s.nextState(D.NO_FACE,6),F.AWAY);
    s.reset();assert.equal(s.isObserving(),false);assert.equal(s.nextState(D.UNKNOWN,7),F.IDLE);
  });
  await test('Observation flags preserve old messages and reject ambiguous payload types', () => {
    const text=M.encodeStudyState('client','session',1,F.FOCUSED,60,false,true);
    assert.equal(M.decodeStudyState(text).payload.observing,true);
    const legacy=JSON.parse(text);delete legacy.payload.observing;assert(M.decodeStudyState(JSON.stringify(legacy)));
    for(const bad of ['true',1,null]){legacy.payload.observing=bad;assert.equal(M.decodeStudyState(JSON.stringify(legacy)),null);}
    legacy.payload.observing=true;legacy.payload.focusState=F.AWAY;assert.equal(M.decodeStudyState(JSON.stringify(legacy)),null);
  });
  await test('Observation display neither awards growth nor deducts health, and timeout restores unknown accounting', () => {
    let tick;const start=pageMethod('ServerPage','startSessionTimer',{FocusState:F,systemDateTime:sdk.systemDateTime,setInterval:fn=>{tick=fn;return 1;},clearInterval(){}});
    const state={sessionTimerId:-1,lastStudyStateTime:clock,currentFocusState:F.FOCUSED,observationBuffer:true,remainSeconds:10,
      applied:[],applyState(value){this.applied.push(value);},finishSession(){}};
    start.call(state);tick();assert.deepEqual(state.applied,[]);assert.equal(state.remainSeconds,9);
    state.observationBuffer=false;tick();assert.deepEqual(state.applied,[F.FOCUSED]);
    state.observationBuffer=true;state.lastStudyStateTime=clock-5001;tick();
    assert.equal(state.observationBuffer,false);assert.equal(state.applied.at(-1),F.IDLE);
  });
  await test('Cached verdict is not counted as independent observations', () => {
    const s = new S(); s.nextState(D.NORMAL, 1);
    for (let i = 0; i < 8; i++) assert.equal(s.nextState(D.DISTRACTED, 2), F.FOCUSED);
    assert.equal(s.nextState(D.DISTRACTED, 3), F.FOCUSED);
    assert.equal(s.nextState(D.DISTRACTED, 4), F.DISTRACTED);
  });
  await test('Unknown causes neither nagging nor tree growth/health change', () => {
    const reminders = new Reminders();
    for (let i=0;i<40;i++) assert.equal(reminders.nextReminder(F.IDLE), '');
    assert.equal(T.nextGrowthScore(50, F.IDLE, 30), 50);
    assert.equal(T.nextHealthScore(60, F.IDLE, 30), 60);
  });
  await test('No evidence or partially unconfirmed sessions receive no rating', () => {
    assert.equal(R.getSessionRewardLevel(0,0,0,0), L.PENDING);
    assert.equal(R.getSessionRewardLevel(300,0,0,1), L.PENDING);
    assert.equal(R.getSessionRewardLevel(90,10,0,0), L.GOLD);
    assert.equal(R.getFocusRate(80,10,10), 80);
  });
  await test('Pending history and protocol retain unconfirmed time', () => {
    const record = H.createRecord('task',10,0,0,100,L.PENDING,20);
    assert.equal(record.unconfirmedSeconds, 20); assert(H.getRecordText(record).includes('20s'));
    const message = JSON.parse(M.encodeSessionFinish('device','session','task',10,0,0,100,L.PENDING,20));
    assert.equal(message.payload.unconfirmedSeconds,20); assert.equal(message.payload.rewardLevel,L.PENDING);
  });
  await test('Vision request contains a real image block and valid JSON-output settings', async () => {
    const text = await API.callVisionDirect('Return json: "quoted"\ntext', 'AA=='); assert.equal(text,'{}');
    const body = JSON.parse(requests.at(-1).options.extraData);
    assert.equal(body.model,'deepseek-flash'); assert.equal(body.messages[0].content[1].image_url.url,'data:image/jpeg;base64,AA==');
    assert.equal(body.response_format.type,'json_object'); assert.equal(body.thinking.type,'disabled');
  });
  await test('HTTP request resources are released on network failure', async () => {
    const before=destroyed; reply=async()=>{throw new Error('mock network error');};
    assert((await API.callVisionDirect('json','AA==')).startsWith('err_')); assert.equal(destroyed,before+1);
  });
  await test('Vision preserves network error codes without exposing request or error text', async () => {
    const before=destroyed;
    reply=async()=>{throw {code:2300028,message:'private-error-text'};};
    assert.equal(await API.callVisionDirect('json','AA=='),'err_request_2300028');
    reply=async()=>{throw undefined;};
    assert.equal(await API.callVisionDirect('json','AA=='),'err_request_unknown');
    assert.equal(destroyed,before+2);
  });
  await test('Camera cannot turn a normal frame-difference result into learning', async () => {
    const camera = new Camera(); let result;
    camera.aiAnalyzer={setLastJpegBase64(){},tryTriggerAi(){},getLastVerdict(){return null;}};
    camera.frameAnalyzer={analyzeLuma(){return {signal:D.NORMAL,message:'test',faceVisible:true};}};
    camera.detectionCallback=value=>{result=value;};
    assert.equal(await camera.doAnalyzeH({size:{width:1,height:1},getComponent:async()=>({byteBuffer:new ArrayBuffer(4)})}),true);
    assert.equal(result.signal,D.UNKNOWN); assert.equal(result.faceInfo.visible,false);
  });
  await test('Camera uploads bounded JPEGs, uses actual decoded geometry and survives a missing encoder', async () => {
    const originalSource=imageKit.image.createImageSource,originalPacker=imageKit.image.createImagePacker;
    try {
      for(const encoderFails of [false,true]){
        let decoding,packing,frame;const encoded=[];let released=0,triggered=0;
        imageKit.image.createImageSource=()=>({createPixelMap:async options=>{decoding=options;return {
          getImageInfo:async()=>({size:{width:640,height:480}}),getBytesNumberPerRow:()=>2576,
          getPixelBytesNumber:()=>2576*480,readPixelsToBuffer:async()=>{},release:async()=>{released++;}
        };},release:async()=>{released++;}});
        imageKit.image.createImagePacker=()=>({packing:async(_pixels,options)=>{packing=options;if(encoderFails)throw Error('encoder unavailable');return new ArrayBuffer(32);},release:async()=>{released++;}});
        const camera=new Camera();camera.aiAnalyzer={setLastJpegBase64(v){encoded.push(v);},tryTriggerAi(){triggered++;},getLastVerdict(){return null;}};
        camera.frameAnalyzer={analyzeLuma(_buffer,stride,width,height){frame={stride,width,height};return {message:'test'};}};
        assert.equal(await camera.doAnalyzeH({size:{width:1280,height:960},getComponent:async()=>({byteBuffer:new ArrayBuffer(512)})}),true);
        assert.deepEqual(decoding.desiredSize,{width:640,height:480});assert.equal(packing.format,'image/jpeg');
        assert.deepEqual(frame,{stride:2576,width:640,height:480});assert.equal(released,3);assert.equal(triggered,1);
        assert.equal(encoded.length,encoderFails?1:2);if(!encoderFails)assert(encoded[1].length<encoded[0].length);
      }
    }finally{imageKit.image.createImageSource=originalSource;imageKit.image.createImagePacker=originalPacker;}
  });
  await test('A slow network failure remains visible without refreshing any learning evidence', async () => {
    const original=API.callVisionDirect;let finish;
    try {
      API.callVisionDirect=()=>new Promise(resolve=>{finish=resolve;});
      const ai=new AI();ai.setLastJpegBase64('AA==');ai.tryTriggerAi();clock+=30100;
      finish('err_request_2300028');await flush();const verdict=ai.getLastVerdict();
      assert(verdict);assert.equal(verdict.signal,D.UNKNOWN);assert.equal(verdict.confidence,0);
      assert(verdict.reasoning.includes('超时'));assert.equal(verdict.ts,clock);
    }finally{API.callVisionDirect=original;}
  });
  await test('Captured evidence expires and old-session requests cannot overwrite new sessions', async () => {
    let resolveOld,resolveNew; let calls=0;
    API.callVisionDirect=()=>new Promise(resolve=>{calls++; if(calls===1)resolveOld=resolve;else resolveNew=resolve;});
    const ai=new AI(); ai.setLastJpegBase64('AA=='); ai.tryTriggerAi(); ai.reset(); clock+=6000;
    ai.setLastJpegBase64('BB=='); ai.tryTriggerAi(); resolveOld(observation({})); await flush();
    assert.equal(ai.getLastVerdict(),null); ai.tryTriggerAi(); assert.equal(calls,2);
    resolveNew(observation({})); await flush(); assert.equal(ai.getLastVerdict().signal,D.NORMAL);
    clock+=10001; assert.equal(ai.getLastVerdict(),null);
  });
  await test('Actual server applyState freezes all growth and health effects while pending', () => {
    const apply=pageMethod('ServerPage','applyState',{FocusState:F});
    const state={unconfirmedSeconds:0,growthScore:60,healthScore:50,focusedSeconds:0,dormantTrees:1,isDormant:true};
    apply.call(state,F.IDLE,15); assert.equal(state.unconfirmedSeconds,15);
    assert.equal(state.growthScore,60); assert.equal(state.healthScore,50); assert.equal(state.dormantTrees,1); assert.equal(state.focusedSeconds,0);
  });
  await test('Actual client start does not assume learning before a camera result', () => {
    const start=pageMethod('ClientPage','startTimer',{FocusState:F,DetectionSignal:D,setInterval:()=>1});
    const state={isRunning:false,demoMode:false,startCameraPreview(){},focusDetector:new S(),reminderService:new Reminders(),updateSeasonImage(){},updateStudyStateMessage(){}};
    start.call(state); assert.equal(state.focusState,F.IDLE); assert.equal(state.detectionSignal,D.UNKNOWN);
  });
  await test('Actual client ring measures elapsed task time without inventing a focus percentage', () => {
    const progress=pageMethod('ClientPage','getTaskProgress');
    assert.equal(progress.call({isTaskPublished:false,totalSeconds:1500,remainSeconds:1500}),0);
    assert.equal(progress.call({isTaskPublished:true,totalSeconds:1500,remainSeconds:1500}),0);
    assert.equal(progress.call({isTaskPublished:true,totalSeconds:1500,remainSeconds:750,focusState:F.IDLE}),50);
    assert.equal(progress.call({isTaskPublished:true,totalSeconds:1500,remainSeconds:-1}),100);
    assert.equal(progress.call({isTaskPublished:true,totalSeconds:0,remainSeconds:0}),0);
  });
  await test('Actual camera label distinguishes missing permission and failed startup from starting', () => {
    const label=pageMethod('ClientPage','getCameraText');
    assert.equal(label.call({isCameraActive:true,cameraPermissionReady:false}),'需要相机权限');
    assert.equal(label.call({isCameraActive:true,cameraPermissionReady:true,cameraPreviewStarting:true}),'相机启动中');
    assert.equal(label.call({isCameraActive:true,cameraPermissionReady:true,cameraPreviewStarting:false,cameraPreviewReady:false}),'相机暂不可用');
    assert.equal(label.call({isCameraActive:true,cameraPermissionReady:true,cameraPreviewStarting:false,cameraPreviewReady:true}),'');
  });
  await test('Actual client rejects stale camera evidence and clears the old AI label', () => {
    const update=pageMethod('ClientPage','updateFocusFromDetection',{FocusState:F,DetectionSignal:D,systemDateTime:sdk.systemDateTime});
    const state={demoMode:false,isCameraActive:true,cameraPreviewReady:true,lastDetectionTime:clock-5001,lastEvidenceId:1,
      detectionSignal:D.NORMAL,focusDetector:new S(),reminderService:new Reminders()};
    state.focusDetector.nextState(D.NORMAL,1); update.call(state);
    assert.equal(state.focusState,F.IDLE); assert.equal(state.lastAiSignal,D.UNKNOWN);
  });
  await test('Actual server stops rewarding a disconnected sender after evidence expires', () => {
    let tick;
    const start=pageMethod('ServerPage','startSessionTimer',{FocusState:F,systemDateTime:sdk.systemDateTime,setInterval:fn=>{tick=fn;return 1;},clearInterval(){}});
    const state={sessionTimerId:-1,lastStudyStateTime:clock-5001,currentFocusState:F.FOCUSED,remainSeconds:10,
      applyState(value){this.applied=value;},finishSession(){}};
    start.call(state); tick(); assert.equal(state.currentFocusState,F.IDLE); assert.equal(state.applied,F.IDLE);
  });
  await test('Actual session settlement keeps a pending record without awarding or killing a tree', () => {
    const {ReportService}=load('ReportService'); const {ForestService}=load('ForestService');
    const finish=pageMethod('ServerPage','finishSession',{RewardService:R,RewardLevel:L,MessageCodec:M,ReportService,ForestService,SessionHistoryService:H});
    const state={isTaskReceived:true,isSessionFinished:false,focusedSeconds:10,distractedSeconds:0,awaySeconds:0,
      unconfirmedSeconds:20,totalTrees:2,healthyTrees:1,witheredTrees:0,deadTrees:1,taskName:'task',currentSessionId:'session',treeRecords:[],
      pauseSession(){},sendSocketPacket(value){this.sent=JSON.parse(value);},generateAiReport(){throw Error('Should not fabricate a rated report');},
      updateForestSnapshot(){},tryCloudSave(){}};
    finish.call(state); assert.equal(state.totalTrees,2); assert.equal(state.deadTrees,1);
    assert.equal(state.sent.payload.rewardLevel,L.PENDING); assert.equal(state.treeRecords[0].unconfirmedSeconds,20);
  });
  await test('Pausing during preparation cancels its countdown instead of starting later', () => {
    let nextId=1;const timers=new Map();
    const globals={FocusState:F,DetectionSignal:D,MessageCodec:M,
      setInterval:fn=>{const id=nextId++;timers.set(id,fn);return id;},clearInterval:id=>timers.delete(id)};
    const publish=pageMethod('ClientPage','publishTask',globals);
    const pause=pageMethod('ClientPage','pauseTimer',globals);
    const clear=pageMethod('ClientPage','clearPrepareTimer',globals);
    const state={planMinutesText:'25',taskName:'task',isRunning:false,focusState:F.IDLE,timerId:-1,prepareTimerId:-1,currentSessionId:'',
      prepareCameraForSession(){},stopCameraPreview(){},ttsService:{release(){}},dismissHealthWarning(){},enqueueSyncMessage(){},focusDetector:new S(),reminderService:new Reminders(),
      startTimer(){throw Error('Cancelled preparation must not run');}};
    state.clearPrepareTimer=()=>clear.call(state);state.pauseTimer=()=>pause.call(state);
    publish.call(state);assert.equal(timers.size,1);pause.call(state);
    assert.equal(timers.size,0);assert.equal(state.focusState,F.PAUSED);assert.equal(state.prepareSeconds,0);
  });
  await test('Finishing a client task stops camera sampling and the warning sound', () => {
    const finish=pageMethod('ClientPage','finishTimer',{FocusState:F,clearInterval(){}});
    let cameraStops=0,warningStops=0;
    const state={isRunning:true,isCameraActive:true,timerId:1,clearPrepareTimer(){},
      stopCameraPreview(){cameraStops++;},ttsService:{release(){}},dismissHealthWarning(){warningStops++;},updateStudyStateMessage(){}};
    finish.call(state);assert.equal(state.isRunning,false);assert.equal(state.isCameraActive,false);
    assert.equal(state.focusState,F.FINISHED);assert.equal(cameraStops,1);assert.equal(warningStops,1);
  });
  await test('Finished and paused server sessions cannot be restarted by arriving study-state packets', () => {
    const receive=pageMethod('ServerPage','receiveStudyStateMessage',{MessageCodec:M,FocusState:F,systemDateTime:sdk.systemDateTime});
    const state={isTaskReceived:true,currentSessionId:'session',lastSequence:0,isSessionRunning:false,
      isSessionFinished:true,sessionPaused:true,remainSeconds:0,startSessionTimer(){throw Error('Must not restart');}};
    receive.call(state,M.encodeStudyState('client','session',1,F.FOCUSED,60,false));assert.equal(state.remainSeconds,0);
    state.isSessionFinished=false;state.remainSeconds=60;
    receive.call(state,M.encodeStudyState('client','session',2,F.FOCUSED,55,false));assert.equal(state.isSessionRunning,false);
  });
  await test('Study-state rejects older sequence numbers and malformed messages', () => {
    const receive=pageMethod('ServerPage','receiveStudyStateMessage',{MessageCodec:M,FocusState:F,systemDateTime:sdk.systemDateTime});
    const state={isTaskReceived:true,isSessionFinished:false,currentSessionId:'session',lastSequence:10,remainSeconds:30,isSessionRunning:true};
    receive.call(state,M.encodeStudyState('client','session',1,F.FOCUSED,600,false));
    for(const text of ['{}','null','[]','{"type":"study_state"}'])receive.call(state,text);
    assert.equal(state.remainSeconds,30);assert.equal(state.lastSequence,10);
  });
  await test('Duplicate session-start during reconnect preserves previous totals', () => {
    const receive=pageMethod('ServerPage','receiveSessionStartMessage',{MessageCodec:M});
    const state={isTaskReceived:true,currentSessionId:'session',isSessionFinished:false,focusedSeconds:120,totalTrees:2,
      pauseSession(){throw Error('Duplicate start must not reset');}};
    receive.call(state,M.encodeSessionStartWithId('client','session','task',1500,0));
    assert.equal(state.focusedSeconds,120);assert.equal(state.totalTrees,2);
  });
  await test('Server reset sends a matching command before the old session ID is discarded', () => {
    const command=pageMethod('ServerPage','sendServerCommand',{MessageCodec:M});
    const state={isTaskReceived:true,isSessionFinished:false,currentSessionId:'session',
      resetSession(){this.currentSessionId='';},sendSocketPacket(text){this.sent=JSON.parse(text);}};
    command.call(state,'reset');assert.equal(state.currentSessionId,'');assert.equal(state.sent.payload.sessionId,'session');
    assert.equal(state.sent.payload.command,'reset');
  });
  await test('Health warnings read their payload and ignore other sessions', () => {
    const warning=pageMethod('ClientPage','handleHealthWarning',{MessageCodec:M});
    const state={currentSessionId:'session',isRunning:true,playWarningSound(){this.sounded=true;}};
    warning.call(state,M.encodeHealthWarning('server','old',50,10,'seed','dry','old warning'));assert.equal(state.sounded,undefined);
    warning.call(state,M.encodeHealthWarning('server','session',50,10,'seed','dry','health at 50'));
    assert.equal(state.healthWarningScore,50);assert.equal(state.healthWarningMessage,'health at 50');assert.equal(state.sounded,true);
    const dismiss=pageMethod('ClientPage','dismissHealthWarning');state.warningSoundGeneration=0;
    state.stopWarningSound=()=>{state.sounded=false;};dismiss.call(state);
    assert.equal(state.sounded,false);assert.equal(state.showHealthWarning,false);assert.equal(state.warningSoundGeneration,1);
  });
  await test('A dormant tree is counted once, and displayed forest health never exceeds 100%', () => {
    const {TreeMood}=load('TreeMood','model'),{TreeStage}=load('TreeStage','model');
    const apply=pageMethod('ServerPage','applyState',{FocusState:F,TreeGrowthService:T,TreeMood,TreeStage,ServerPage:{MAX_GROWTH:300}});
    const state={isDormant:true,growthScore:0,healthScore:0,dormantTrees:1,awaySeconds:0,abnormalCount:0,animFrame:0,bigTreeRecoveryFrame:-1};
    for(let i=0;i<30;i++)apply.call(state,F.AWAY,1);assert.equal(state.dormantTrees,1);
    const {ForestVisualService}=load('ForestVisualService');
    assert(ForestVisualService.getForestVisualText(1,1,0,0,4).includes('100%'));
    assert(!ForestVisualService.getForestVisualText(1,1,0,0,4).includes('500%'));
  });
  await test('Incomplete, invalid and unbounded wire payloads are rejected before page code', () => {
    for(const decode of [M.decodeSessionStart,M.decodeStudyState,M.decodeSessionFinish,M.decodeRegister,
      M.decodeRegisterAck,M.decodeSessionControl,M.decodeServerCommand,M.decodeHealthWarning]) {
      for(const text of ['{}','null','[]','bad json',JSON.stringify({type:'study_state',payload:{}})])assert.equal(decode(text),null);
    }
    const valid=JSON.parse(M.encodeStudyState('client','session',1,F.FOCUSED,60,false));
    valid.payload.remainSeconds=-1;assert.equal(M.decodeStudyState(JSON.stringify(valid)),null);
    valid.payload.remainSeconds=60;valid.payload.sequence=1.2;assert.equal(M.decodeStudyState(JSON.stringify(valid)),null);
  });
  await test('Unpaired senders cannot start sessions, even with a syntactically valid packet', () => {
    const {MessageType}=load('MessageType','model');
    const receive=pageMethod('ServerPage','receiveSocketPacket',{MessageType,MessageCodec:M});
    const state={pairedDeviceId:'',getPacketType:text=>JSON.parse(text).type,getControlAction:()=>'',
      receiveSessionStartMessage(){this.started=true;}};
    const message=M.encodeSessionStartWithId('client','session','task',60,0);
    receive.call(state,message);assert.equal(state.started,undefined);
    state.pairedDeviceId='another-client';receive.call(state,message);assert.equal(state.started,undefined);
    state.pairedDeviceId='client';receive.call(state,message);assert.equal(state.started,true);
  });
  await test('Offline study-state messages coalesce and the queue stays bounded', () => {
    const {MessageType}=load('MessageType','model');
    const enqueue=pageMethod('ClientPage','enqueueSyncMessage',{MessageType});
    const state={outboundQueue:[],getPacketType:text=>JSON.parse(text).type,flushOutboundQueue(){}};
    enqueue.call(state,M.encodeSessionStartWithId('client','session','task',1500,0));
    for(let i=1;i<=1000;i++)enqueue.call(state,M.encodeStudyState('client','session',i,F.IDLE,100,false));
    assert.equal(state.outboundQueue.length,2);assert.equal(JSON.parse(state.outboundQueue[1]).payload.sequence,1000);
    for(let i=0;i<200;i++)enqueue.call(state,M.encodeSessionControl('client','session','pause',100));
    assert(state.outboundQueue.length<=128);
  });
  await test('Queued sends remain ordered and a failed send remains queued for retry', async () => {
    const {ConnectionState:C}=load('ConnectionState','model');
    const flushQueue=pageMethod('ClientPage','flushOutboundQueue',{ConnectionState:C});
    const state={syncSending:false,pageActive:true,connectionState:C.CONNECTED,outboundQueue:['a','b'],syncSentCount:0,
      scheduleReconnect(){this.retry=true;},tcpTransport:{sendFromClient:async text=>{state.sent.push(text);return text!=='b';}},sent:[]};
    await flushQueue.call(state);assert.deepEqual(state.sent,['a','b']);assert.deepEqual(state.outboundQueue,['b']);
    assert.equal(state.connectionState,C.DISCONNECTED);assert.equal(state.retry,true);assert.equal(state.syncSending,false);
  });
  await test('TCP frames preserve Chinese text when a UTF-8 character is split across packets', () => {
    const {TcpLanTransport}=load('TcpLanTransport','sync');const tcp=new TcpLanTransport();
    const bytes=Buffer.from('{"task":"数学"}\n','utf8');const split=bytes.indexOf(0xe6)+1;const received=[];
    const first=tcp.consumeFrames(new Uint8Array(0),Uint8Array.from(bytes.subarray(0,split)).buffer,text=>received.push(text));
    assert.equal(received.length,0);
    const remaining=tcp.consumeFrames(first,Uint8Array.from(bytes.subarray(split)).buffer,text=>received.push(text));
    assert.equal(JSON.parse(received[0]).task,'数学');assert.equal(remaining.length,0);
    assert.equal(tcp.consumeFrames(new Uint8Array(0),new ArrayBuffer(65537),()=>{}).length,0);
  });
  await test('Forest snapshots persist locally and malformed snapshots cannot replace records', async () => {
    const {ForestLocalStore}=load('ForestLocalStore','storage'),{ForestStoreCodec}=load('ForestStoreCodec','storage');
    const forest={totalTrees:1,healthyTrees:1,witheredTrees:0,deadTrees:0,dormantTrees:0,totalFocusedSeconds:300};
    const text=ForestStoreCodec.encode(forest,[]);assert.equal(await ForestLocalStore.save({},text),true);
    assert.equal(ForestLocalStore.load({}).forestState.totalTrees,1);assert(preferenceFlushes>0);
    for(const bad of ['{}','null','[]',JSON.stringify({forestState:forest,records:[null],updatedAt:1})]) {
      assert.equal(ForestStoreCodec.decode(bad),null);assert.equal(await ForestLocalStore.save({},bad),false);
    }
    assert.equal(ForestLocalStore.load({}).forestState.totalTrees,1);
  });
  await test('Cloud failures release HTTP resources without changing local history', async () => {
    const {CloudSyncService}=load('CloudSyncService');reply=async()=>{throw Error('offline');};const before=destroyed;
    assert.equal(await CloudSyncService.checkConnection(),false);assert.equal(await CloudSyncService.loadFromCloud('test'),null);
    assert.equal(destroyed,before+2);assert.equal(preferenceValues.has('snapshot'),true);
  });
  await test('One chat input appears once in the request history', async () => {
    reply=async()=>({responseCode:200,result:JSON.stringify({choices:[{message:{content:'answer'}}]})});
    const {ClientAiService}=load('ClientAiService');
    assert.equal(await ClientAiService.chat('hello',[{role:'user',content:'hello'}]),'answer');
    const body=JSON.parse(requests.at(-1).options.extraData);
    assert.equal(body.messages.filter(row=>row.role==='user'&&row.content==='hello').length,1);
  });
  await test('Photo profiles match the JPEG pipeline and the first preview profile is evaluated', () => {
    const camera=new Camera();
    const jpeg={format:2000,size:{width:640,height:480}},yuv={format:1003,size:{width:640,height:480}};
    assert.equal(camera.pickPhotoProfile([yuv,jpeg]),jpeg);assert.throws(()=>camera.pickPhotoProfile([yuv]));
    assert.equal(camera.pickProfile([jpeg,{format:2000,size:{width:1920,height:1080}}]),jpeg);
  });
  await test('TTS plays returned PCM on the device and handles partial audio writes', async () => {
    const {TtsHttpService}=load('TtsHttpService');const tts=new TtsHttpService();tts.setServerUrl('http://local-test.invalid');
    audioEvents.length=0;const pcm=Buffer.from([0,1,2,3,4,5,6,7]);
    reply=async()=>({responseCode:200,result:JSON.stringify({code:0,pcm:pcm.toString('base64')})});
    assert.equal(await tts.speak('test'),true);
    assert.equal(requests.at(-1).options.header.Authorization,'Bearer mock-bridge-token-for-tests');
    assert.equal(audioEvents[0].options.streamInfo.samplingRate,24000);
    assert.deepEqual(audioEvents.filter(row=>row.event==='write').flatMap(row=>row.bytes),[...pcm]);
    assert(audioEvents.some(row=>row.event==='drain'));assert.equal(audioEvents.at(-1).event,'release');
  });
  await test('Cloud voice accepts HTTPS prefixes and preserves LAN address compatibility', () => {
    const url=pageMethod('ClientPage','voiceServerUrl',{DEFAULT_STT_PORT:'8080'});
    assert.equal(url.call({sttAddress:'192.168.1.4'}),'http://192.168.1.4:8080');
    assert.equal(url.call({sttAddress:' https://voice.example/studyhelper-voice/ '}),'https://voice.example/studyhelper-voice');
    assert.equal(url.call({sttAddress:'http://voice.example:18080/'}),'http://voice.example:18080');
  });
  await test('Voice readiness requires a loaded recognizer and authenticates the health request', async () => {
    const {VoiceInputService}=load('VoiceInputService');const voice=new VoiceInputService();
    for(const ready of [false,true]){
      reply=async()=>({responseCode:200,result:JSON.stringify({status:'ok',asr:ready})});
      assert.equal(await voice.testConnection('https://voice.example/studyhelper-voice/asr'),ready);
      assert.equal(requests.at(-1).url,'https://voice.example/studyhelper-voice/health');
      assert.equal(requests.at(-1).options.header.Authorization,'Bearer mock-bridge-token-for-tests');
    }
    const before=destroyed;reply=async()=>{throw Error('network failure');};
    assert.equal(await voice.testConnection('https://voice.example/asr'),false);assert.equal(destroyed,before+1);
    const create=http.createHttp;
    try{http.createHttp=()=>{throw Error('HTTP unavailable');};assert.equal(await voice.testConnection('https://voice.example/asr'),false);}
    finally{http.createHttp=create;}
  });
  await test('TTS rejects service errors instead of reporting a silent success', async () => {
    const {TtsHttpService}=load('TtsHttpService');const tts=new TtsHttpService();tts.setServerUrl('http://local-test.invalid');
    audioEvents.length=0;reply=async()=>({responseCode:200,result:JSON.stringify({code:-1,message:'unavailable'})});
    assert.equal(await tts.speak('test'),false);assert.equal(audioEvents.length,0);
  });
  await test('Cloud voice status updates without pairing and never probes an unconfigured address', async () => {
    const refresh=pageMethod('ClientPage','refreshVoiceAvailability');let calls=0,ready=true;
    const state={pageActive:true,voiceHealthTimerId:1,voiceHealthGeneration:0,sttAddress:'https://voice.example',
      voiceServerUrl(){return this.sttAddress;},voiceService:{testConnection:async()=>{calls++;return ready;}},
      connectionState:'disconnected',voiceAvailability:'checking'};
    await refresh.call(state);assert.equal(state.voiceAvailability,'ready');assert.equal(state.connectionState,'disconnected');
    ready=false;await refresh.call(state);assert.equal(state.voiceAvailability,'unavailable');assert.equal(calls,2);
    state.sttAddress='YOUR_STT_HOST';await refresh.call(state);assert.equal(state.voiceAvailability,'unconfigured');assert.equal(calls,2);
    state.sttAddress='https://voice.example';state.voiceService.testConnection=async()=>{throw Error('offline');};
    await refresh.call(state);assert.equal(state.voiceAvailability,'unavailable');
  });
  await test('Late voice probes cannot overwrite newer results, changed addresses or a hidden page', async () => {
    const refresh=pageMethod('ClientPage','refreshVoiceAvailability');const pending=[];
    const state={pageActive:true,voiceHealthTimerId:1,voiceHealthGeneration:0,sttAddress:'https://voice.example',
      voiceServerUrl(){return this.sttAddress;},voiceService:{testConnection:()=>new Promise(resolve=>pending.push(resolve))},voiceAvailability:'checking'};
    const older=refresh.call(state),newer=refresh.call(state);pending[1](false);await newer;pending[0](true);await older;
    assert.equal(state.voiceAvailability,'unavailable');
    const changed=refresh.call(state);state.sttAddress='https://new.example';pending[2](true);await changed;
    assert.equal(state.voiceAvailability,'checking');
    const hidden=refresh.call(state);state.voiceHealthTimerId=-1;state.voiceHealthGeneration++;pending[3](true);await hidden;
    assert.equal(state.voiceAvailability,'checking');
  });
  await test('Voice monitoring starts immediately and leaves only one polling timer, then stops on exit', () => {
    const timers=new Map();let nextId=1,checks=0;
    const stop=pageMethod('ClientPage','stopVoiceHealthChecks',{clearInterval:id=>timers.delete(id)});
    const start=pageMethod('ClientPage','startVoiceHealthChecks',{setInterval:(fn,ms)=>{assert.equal(ms,30000);const id=nextId++;timers.set(id,fn);return id;}});
    const state={pageActive:true,voiceHealthTimerId:-1,voiceHealthGeneration:0,
      stopVoiceHealthChecks(){stop.call(this);},refreshVoiceAvailability(){checks++;}};
    start.call(state);assert.equal(checks,1);assert.equal(timers.size,1);
    start.call(state);assert.equal(checks,2);assert.equal(timers.size,1);
    [...timers.values()][0]();assert.equal(checks,3);const generation=state.voiceHealthGeneration;
    stop.call(state);assert.equal(timers.size,0);assert.equal(state.voiceHealthTimerId,-1);assert(state.voiceHealthGeneration>generation);
    state.pageActive=false;start.call(state);assert.equal(checks,3);assert.equal(timers.size,0);
  });
  await test('An old photo completing after camera shutdown cannot trigger another vision request', async () => {
    const camera=new Camera();let resolvePhoto,calls=0;
    camera.aiAnalyzer={reset(){},setLastJpegBase64(){calls++;},tryTriggerAi(){calls++;},getLastVerdict(){return null;}};
    camera.frameAnalyzer={reset(){}};
    const work=camera.doAnalyzeH({size:{width:1,height:1},getComponent:()=>new Promise(resolve=>{resolvePhoto=resolve;})});
    const stopped=camera.stopPreview();resolvePhoto({byteBuffer:new ArrayBuffer(4)});
    assert.equal(await work,false);await stopped;assert.equal(calls,0);
  });
  await test('A queued camera startup is cancelled when the task stops before hardware initialization', async () => {
    const camera=new Camera();const starting=camera.startPreview({},'surface');const stopping=camera.stopPreview();
    assert.equal(await starting,'cancelled');await stopping;assert.equal(camera.photoTimerId,-1);
  });
  await test('Dismissing a warning during renderer creation cannot start a late alarm', async () => {
    const previous=audioSdk.audio.createAudioRenderer;let resolveRenderer,releases=0;
    audioSdk.audio.createAudioRenderer=()=>new Promise(resolve=>{resolveRenderer=resolve;});
    const play=pageMethod('ClientPage','playWarningSound',{audio:audioSdk.audio});
    const dismiss=pageMethod('ClientPage','dismissHealthWarning');
    const state={warningSoundGeneration:0,showHealthWarning:true,warningAudioRenderer:null,stopWarningSound:async()=>{}};
    const work=play.call(state);await flush();dismiss.call(state);
    resolveRenderer({release:async()=>{releases++;},start:async()=>{throw Error('Late alarm must not start');}});
    await work;audioSdk.audio.createAudioRenderer=previous;
    assert.equal(releases,1);assert.equal(state.warningAudioRenderer,null);
  });
  await test('Releasing TTS during a pending HTTP response prevents late playback', async () => {
    const {TtsHttpService}=load('TtsHttpService');const tts=new TtsHttpService();tts.setServerUrl('http://local-test.invalid');
    let resolveReply;audioEvents.length=0;reply=()=>new Promise(resolve=>{resolveReply=resolve;});
    const work=tts.speak('test');await tts.release();
    resolveReply({responseCode:200,result:JSON.stringify({code:0,pcm:Buffer.from([0,1]).toString('base64')})});
    assert.equal(await work,false);assert.equal(audioEvents.length,0);
  });
  await test('A delayed cloud load cannot overwrite a task that started while the request was pending', async () => {
    const {ForestLocalStore}=load('ForestLocalStore','storage');let resolveConnection,cloudLoads=0;
    const loadCloud=pageMethod('ServerPage','tryCloudLoad',{ForestLocalStore,
      CloudSyncService:{checkConnection:()=>new Promise(resolve=>{resolveConnection=resolve;}),loadFromCloud:async()=>{cloudLoads++;return null;}}});
    const state={abilityContext:{},forestRevision:0,isTaskReceived:false,
      applyForestSnapshot(snapshot){this.totalTrees=snapshot.forestState.totalTrees;this.forestRevision++;}};
    const work=loadCloud.call(state);state.isTaskReceived=true;state.totalTrees=3;resolveConnection(true);await work;
    assert.equal(state.totalTrees,3);assert.equal(cloudLoads,0);
  });
  await test('An old AI reminder is discarded when the task changes or its state recovers', async () => {
    let resolveReminder;
    const remind=pageMethod('ClientPage','generateAiReminder',{ClientAiService:{generateReminder:()=>new Promise(resolve=>{resolveReminder=resolve;})}});
    const state={currentSessionId:'session',focusState:F.DISTRACTED,reminderGeneration:0,pageActive:true,isRunning:true,totalSeconds:1500,remainSeconds:1400,
      reminderText:'',playAiReminder(){throw Error('Recovered state must not play an old reminder');}};
    const work=remind.call(state);state.focusState=F.FOCUSED;resolveReminder('Please focus');await work;assert.equal(state.reminderText,'');
  });
  await test('Bridge rejects invalid device and sensor data without promoting it to valid feedback', () => {
    const {StudyBridgeService:B}=load('StudyBridgeService');
    const state={version:1,room:'studio-01',source:'demo',connected:true,online:true,sensorFresh:false,sensor:null,devices:{fan:false,led:false,pump:false}};
    assert.equal(B.decode(JSON.stringify(state)).source,'demo');
    for(const changes of [{devices:{led:true}},{sensorFresh:true},{room:'another-room'},{sensor:{temp:25,humi:101,light:1}}])assert.equal(B.decode(JSON.stringify({...state,...changes})),null);
  });
  await test('Bridge publisher serializes fresh forest state and keeps private task names out of messages', async () => {
    const {StudyBridgeService:B}=load('StudyBridgeService');const service=new B();requests=[];const seen=[];
    const state={version:1,room:'studio-01',source:'demo',connected:true,online:true,sensorFresh:false,sensor:null,devices:{fan:false,led:true,pump:false}};
    reply=async()=>({responseCode:200,result:JSON.stringify(requests.at(-1).url.endsWith('/status')?state:{accepted:true})});
    try{
      service.start(()=>({sessionId:'study-1',mode:'rest',focus:'unknown',totalTrees:0,healthyTrees:0,dormantEvents:2,growth:.2,health:80,progress:.3,taskName:'private'}),(value)=>seen.push(value));
      await flush();await flush();assert.equal(seen.length,1);assert.equal(seen[0].devices.led,true);
      const payload=JSON.parse(requests[0].options.extraData);assert.equal(payload.mode,'rest');assert.equal(payload.dormantEvents,2);assert.equal('taskName' in payload,false);
      assert.match(requests[0].options.header.Authorization,/^Bearer /);assert.equal(payload.sequence,1);
    }finally{service.stop();}
  });
  await test('Stopping the bridge discards pending replies and prevents a late status request', async () => {
    const {StudyBridgeService:B}=load('StudyBridgeService');const service=new B();requests=[];let resolveReply,updates=0;
    reply=()=>new Promise(resolve=>{resolveReply=resolve;});
    service.start(()=>({sessionId:'study-1',mode:'learning',focus:'unknown',totalTrees:0,healthyTrees:0,dormantEvents:0,growth:0,health:100,progress:0}),()=>updates++);
    service.stop();resolveReply({responseCode:200,result:'{}'});await flush();assert.equal(requests.length,1);assert.equal(updates,0);
  });
  await test('Rest pauses the learning terminal and returning from rest never auto-resumes observation', () => {
    const toggle=pageMethod('ServerPage','toggleRestMode');const sent=[];let refreshes=0;
    const state={isTaskReceived:true,isSessionFinished:false,isRestMode:false,sendServerCommand:command=>sent.push(command),studyBridge:{refresh:()=>refreshes++}};
    toggle.call(state);assert.equal(state.isRestMode,true);assert.deepEqual(sent,['pause']);toggle.call(state);
    assert.equal(state.isRestMode,false);assert.deepEqual(sent,['pause']);assert.equal(refreshes,2);
  });
  await test('Forest export freezes unknown evidence labels and treats dormancy as an event counter', () => {
    const build=pageMethod('ServerPage','bridgeForestInput',{FocusState:F});
    const state={isSessionFinished:false,isRestMode:false,isSessionRunning:true,isTaskReceived:true,currentFocusState:F.IDLE,
      planSeconds:100,remainSeconds:75,currentSessionId:'study-1',totalTrees:1,healthyTrees:1,dormantTrees:3,growthScore:60,healthScore:90};
    const payload=build.call(state);assert.equal(payload.focus,'unknown');assert.equal(payload.dormantEvents,3);assert.equal(payload.growth,.5);assert.equal(payload.progress,.25);
    state.isRestMode=true;state.isSessionRunning=false;assert.equal(build.call(state).mode,'rest');
  });
  await test('An old environment command cannot overwrite a re-entered forest page', async () => {
    const control=pageMethod('ServerPage','controlEnvironment');let reject;
    const state={bridgeReady:true,bridgeControlBusy:false,bridgeUiGeneration:1,bridgePageActive:true,bridgeText:'current',studyBridge:{control:()=>new Promise((_,bad)=>{reject=bad;})}};
    const work=control.call(state,'led',false);state.bridgeUiGeneration=3;state.bridgeControlBusy=false;reject(new Error('old request'));await work;
    assert.equal(state.bridgeText,'current');assert.equal(state.bridgeControlBusy,false);
  });
  await test('Local seven-class detections never grant learning for an empty, ambiguous or teacher frame', () => {
    const {LocalYoloAnalyzer:Y}=load('LocalYoloAnalyzer');
    const result=(detections,changes={})=>JSON.stringify({backend:'rknn',elapsedMs:1,detections,...changes});
    const phone={classId:2,score:.9,box:[10,10,20,20]};
    assert.equal(Y.verdict(result([phone]),1).signal,D.DISTRACTED);
    for(const detections of [[],[phone,phone],[{...phone,classId:0}],[{...phone,score:.4}],[{...phone,classId:99}],[{...phone,box:[20,10,10,20]}]]){
      assert.equal(Y.verdict(result(detections),2).signal,D.UNKNOWN);
    }
    assert.equal(Y.verdict(result([phone],{backend:'cpu'}),2).signal,D.UNKNOWN);
  });
  await test('A missing local runtime/model produces unknown evidence without calling cloud AI', async () => {
    const {LocalYoloAnalyzer:Y}=load('LocalYoloAnalyzer');const local=new Y();requests=[];
    const verdict=await local.analyze('not-used',123);assert.equal(verdict.signal,D.UNKNOWN);assert.equal(requests.length,0);
  });
  await test('Cancelling while model bytes are loading prevents late native initialization', async () => {
    const {LocalYoloAnalyzer:Y}=load('LocalYoloAnalyzer');const local=new Y();let resolveModel,initializations=0;
    const original=localNative.initialize;localNative.initialize=async()=>{initializations++;return '{}';};
    try{
      local.configure({resourceManager:{getRawFileContent:()=>new Promise(resolve=>{resolveModel=resolve;})}});
      const work=local.analyze('not-used',123);local.reset();resolveModel(new Uint8Array([1]));
      assert.equal((await work).signal,D.UNKNOWN);assert.equal(initializations,0);
    }finally{localNative.initialize=original;}
  });
  await test('Local JPEG facade forwards owned RGBA/stride, releases image resources and rejects a late frame', async () => {
    const {LocalYoloAnalyzer:Y}=load('LocalYoloAnalyzer');const local=new Y();let releases=0,finish;
    const originalSource=imageKit.image.createImageSource,originalInit=localNative.initialize,originalInfer=localNative.infer;
    const result=JSON.stringify({backend:'rknn',elapsedMs:1,detections:[{classId:2,score:.9,box:[0,0,2,1]}]});
    try{
      local.configure({resourceManager:{getRawFileContent:async()=>new Uint8Array([99,1,2,99]).subarray(1,3)}});
      localNative.initialize=async(model,classes)=>{assert.deepEqual([...new Uint8Array(model)],[1,2]);assert.equal(classes,7);return '{}';};
      imageKit.image.createImageSource=buffer=>{
        assert.deepEqual([...new Uint8Array(buffer)],[1,2,3]);
        return {createPixelMap:async options=>{assert.equal(options.desiredPixelFormat,3);return {
          getImageInfo:async()=>({size:{width:2,height:1}}),getBytesNumberPerRow:()=>12,getPixelBytesNumber:()=>12,
          readPixelsToBuffer:async pixels=>new Uint8Array(pixels).set([255,0,0,255,0,255,0,255,99,99,99,99]),release:async()=>{releases++;}
        };},release:async()=>{releases++;}};
      };
      localNative.infer=async(pixels,...geometry)=>{assert.deepEqual(geometry,[2,1,12,0]);assert.equal(pixels.byteLength,12);return result;};
      assert.equal((await local.analyze('AQID',321)).signal,D.DISTRACTED);assert.equal(releases,2);
      localNative.infer=()=>new Promise(resolve=>{finish=resolve;});
      const work=local.analyze('AQID',322);while(!finish)await new Promise(resolve=>setImmediate(resolve));
      local.reset();finish(result);assert.equal((await work).signal,D.UNKNOWN);assert.equal(releases,4);
    }finally{imageKit.image.createImageSource=originalSource;localNative.initialize=originalInit;localNative.infer=originalInfer;local.reset();}
  });
  await test('The task preview follows edited minutes and never displays NaN or a fixed default', () => {
    const planned=pageMethod('ClientPage','plannedTimeText');const format=pageMethod('ClientPage','formatTime');
    const state={planMinutesText:'25',formatTime:seconds=>format.call({},seconds)};
    assert.equal(planned.call(state),'25:00');state.planMinutesText='.5';assert.equal(planned.call(state),'00:30');
    for(const value of ['','bad','Infinity','-1','1441']){state.planMinutesText=value;assert.equal(planned.call(state),'—');}
  });
  await test('Observation copy prioritizes pause and unknown evidence over a stale positive analysis', () => {
    const summary=pageMethod('ClientPage','observationSummary',{FocusState:F});
    const state={isTaskPublished:true,prepareSeconds:0,focusState:F.PAUSED,demoMode:false,cameraPreviewReady:true,
      lastAiReasoning:'old-positive-evidence',getCameraText:()=>'',getAiSignalText:()=>''};
    assert(!summary.call(state).includes('old-positive-evidence'));state.focusState=F.IDLE;
    assert(!summary.call(state).includes('old-positive-evidence'));state.focusState=F.FOCUSED;
    assert.equal(summary.call(state),'old-positive-evidence');state.demoMode=true;
    assert(!summary.call(state).includes('old-positive-evidence'));
  });
  await test('Companion rest, finished and waiting modes cannot show a stale learning label', () => {
    const summary=pageMethod('ServerPage','companionModeText');
    const state={isRestMode:true,isSessionFinished:false,isTaskReceived:true,getCurrentStateText:()=>'stale-learning-label'};
    assert(!summary.call(state).includes('stale-learning-label'));state.isRestMode=false;state.isSessionFinished=true;
    assert(!summary.call(state).includes('stale-learning-label'));state.isSessionFinished=false;state.isTaskReceived=false;
    assert(!summary.call(state).includes('stale-learning-label'));
  });
  await test('Serial connection settings validate ports and keep A/B role configurations independent', () => {
    const {BoardLinkSettings:B}=load('BoardLinkSettings','sync');
    B.save('client','uart','/dev/ttyS3',115200,'1234',true);
    assert.equal(B.get('server').mode,'tcp');assert.equal(B.get('client').pairCode,'1234');
    const copy=B.get('client');copy.device='changed';assert.equal(B.get('client').device,'/dev/ttyS3');
    for(const [device,baud,pin] of [['/etc/passwd',115200,'1234'],['/dev/ttyS3',12345,'1234'],['/dev/ttyS3',115200,'123']]){
      assert.throws(()=>B.save('client','uart',device,baud,pin,true));
    }
    B.save('client','tcp','',115200,'4286',false);
  });
  await test('Serial bytes reach the existing pairing decoder only after a complete JSON object', async () => {
    const {SerialMessageTransport:Serial}=load('SerialMessageTransport','sync');
    const {BoardLinkSettings:B}=load('BoardLinkSettings','sync');
    const {ConnectionState:C}=load('ConnectionState','model'),{MessageType:MT}=load('MessageType','model');
    const receive=pageMethod('ClientPage','receiveSocketPacket',{MessageCodec:M,MessageType:MT,ConnectionState:C,FocusState:F,BoardLinkSettings:B});
    const state={pageActive:true,pairCode:'4286',currentSessionId:'',connectionState:C.CONNECTING,
      clearConnectionTimers(){},getPacketType(text){return JSON.parse(text).type;},flushOutboundQueue(){this.flushed=true;}};
    const originalInterval=global.setInterval,originalClear=global.clearInterval;let poll;
    global.setInterval=fn=>{poll=fn;return 1;};global.clearInterval=()=>{};
    const serial=new Serial();uartMock.received=[];uartMock.written=[];uartMock.limit=7;
    try {
      serial.open({device:'/dev/ttyS3',baud:115200},text=>receive.call(state,text),()=>{});
      assert.equal(state.connectionState,C.CONNECTING);
      const message=M.encodeRegister('client-demo','uart','4286');assert(await serial.send(message));
      assert.equal(Buffer.from(uartMock.written).toString('utf8'),message+'\n');assert(M.decodeRegister(message));
      const ack=Buffer.from(M.encodeRegisterAck('server-demo',true,'4286','串口配对成功')+'\n');
      for(let i=0;i<ack.length-2;i++){uartMock.received.push(ack.subarray(i,i+1));poll();}
      assert.equal(state.connectionState,C.CONNECTING);
      uartMock.received.push(ack.subarray(ack.length-2));poll();
      assert.equal(state.connectionState,C.CONNECTED);assert(state.flushed);
      assert.equal(B.status('client'),'✅ 连接成功');
    }finally{serial.close();uartMock.limit=4096;global.setInterval=originalInterval;global.clearInterval=originalClear;}
  });
  await test('Physical SLE capture decodes Unicode and pairing despite a replaced line terminator', () => {
    const {SerialMessageTransport:Serial}=load('SerialMessageTransport','sync');
    const fixture=JSON.parse(fs.readFileSync(path.join(root,'tests/fixtures/sle_uart_wire.json'),'utf8'));
    const wire=Buffer.concat([Buffer.from('ack from sle server'.repeat(7)),Buffer.from(fixture.receivedHex,'hex')]);
    for(const size of [1,7,16,29,wire.length]){
      let pending=new Uint8Array();const messages=[];
      for(let i=0;i<wire.length;i+=size){pending=Serial.consumeFrames(pending,Uint8Array.from(wire.subarray(i,i+size)).buffer,text=>messages.push(JSON.parse(text)));}
      assert.deepEqual(messages,[fixture.expectedMessage]);assert.equal(pending.length,0);
      assert.equal(M.decodeRegisterAck(JSON.stringify(messages[0])).payload.accepted,true);
    }
  });
  await test('Fixed SLE acknowledgements alone never confirm application pairing', () => {
    const {SerialMessageTransport:Serial}=load('SerialMessageTransport','sync');let count=0;
    const pending=Serial.consumeFrames(new Uint8Array(),Uint8Array.from(Buffer.from('ack from sle server'.repeat(50))).buffer,()=>count++);
    assert.equal(count,0);assert.equal(pending.length,0);
  });
  await test('Serial framing handles adjacent objects and escaped quotes and recovers after invalid JSON', () => {
    const {SerialMessageTransport:Serial}=load('SerialMessageTransport','sync');
    const first={type:'a',payload:{text:'引号"\\{}🌱',values:[{n:1}]}},second={type:'b',payload:{n:2}};
    const wire=Buffer.from('noise{invalid}'+JSON.stringify(first)+'..'+JSON.stringify(second)+'{"unfinished":');
    const received=[];const pending=Serial.consumeFrames(new Uint8Array(),Uint8Array.from(wire).buffer,text=>received.push(JSON.parse(text)));
    assert.deepEqual(received,[first,second]);assert.equal(Buffer.from(pending).toString(),'{"unfinished":');
    assert.equal(Serial.consumeFrames(new Uint8Array(65536),new ArrayBuffer(131072),()=>{}).length,0);
  });
  await test('Serial sending preserves Unicode through the SLE printable-byte filter and paces small chunks', async () => {
    const {SerialMessageTransport:Serial}=load('SerialMessageTransport','sync');
    const originalWrite=uartMock.writeData,originalTimeout=global.setTimeout,originalInterval=global.setInterval,originalClear=global.clearInterval;
    const chunks=[],delays=[];global.setInterval=()=>1;global.clearInterval=()=>{};
    global.setTimeout=(callback,ms)=>{delays.push(ms);return originalTimeout(callback,0);};
    uartMock.writeData=bytes=>{chunks.push([...bytes]);return bytes.length;};const serial=new Serial();
    try{
      serial.open({device:'/dev/ttyS3',baud:115200},()=>{},()=>{});
      const message=M.encodeSessionStartWithId('client-demo','serial-test','学习书本🌱 "{}"',60,0);
      assert.equal(await serial.send(message),true);assert(chunks.length>1);assert(chunks.every(chunk=>chunk.length<=16));
      assert.equal(delays.length,chunks.length-1);assert(delays.every(ms=>ms>=40));
      const filtered=Uint8Array.from(chunks.flat().map(byte=>byte>=32&&byte<=126?byte:46));const decoded=[];
      Serial.consumeFrames(new Uint8Array(),filtered.buffer,text=>decoded.push(JSON.parse(text)));
      assert.deepEqual(decoded,[JSON.parse(message)]);
    }finally{serial.close();uartMock.writeData=originalWrite;global.setTimeout=originalTimeout;global.setInterval=originalInterval;global.clearInterval=originalClear;}
  });
  await test('Closing or replacing a serial connection cancels pending writes from the previous session', async () => {
    const {SerialMessageTransport:Serial}=load('SerialMessageTransport','sync');
    const originalInterval=global.setInterval,originalClear=global.clearInterval;
    global.setInterval=()=>1;global.clearInterval=()=>{};
    const serial=new Serial();uartMock.limit=1;uartMock.written=[];
    try{
      serial.open({device:'/dev/ttyS3',baud:115200},()=>{},()=>{});
      const old=serial.send('old message');await flush();serial.close();
      serial.open({device:'/dev/ttyS4',baud:115200},()=>{},()=>{});uartMock.written=[];
      assert.equal(await old,false);assert.deepEqual(uartMock.written,[]);
      uartMock.limit=4096;assert(await serial.send('new'));assert.equal(Buffer.from(uartMock.written).toString(),'new\n');
      assert.equal(await serial.send('bad\nframe'),false);
    }finally{serial.close();uartMock.limit=4096;global.setInterval=originalInterval;global.clearInterval=originalClear;}
  });
  await test('Board adapter selects UART and preserves an actionable open failure without claiming a peer connection', async () => {
    const {BoardTransport:Board}=load('BoardTransport','sync'),{BoardLinkSettings:B}=load('BoardLinkSettings','sync');
    const original=uartMock.openUart;
    B.save('server','uart','/dev/ttyS4',115200,'4286',true);const board=new Board();const statuses=[];
    try{
      await board.listenServer(9090,()=>{},(text,connected)=>statuses.push({text,connected}));
      assert.equal(statuses[0].connected,undefined);assert(statuses[0].text.includes('等待对端'));
      await board.stopServer();uartMock.openUart=()=>{throw Error('Permission denied');};
      await assert.rejects(board.listenServer(9090,()=>{},()=>{}));assert(B.status('server').includes('Permission denied'));
    }finally{await board.stopServer();uartMock.openUart=original;B.save('server','tcp','',115200,'4286',false);}
  });
  await test('UART connection does not depend on Wi-Fi IP or TCP port validation on either page', async () => {
    const {LanProbeService:LP}=load('LanProbeService'),{PairingService:PS}=load('PairingService');
    const {ConnectionState:C}=load('ConnectionState','model');
    const start=pageMethod('ServerPage','startLanProbe',{LanProbeService:LP,ConnectionState:C});let listens=0;
    const server={uartLinkMode:true,listenPortText:'bad-port',pairCode:'4286',refreshServerIpAddress(){},
      tcpTransport:{listenServer:async()=>{listens++;}},receiveSocketPacket(){}};
    await start.call(server);assert.equal(listens,1);server.uartLinkMode=false;await start.call(server);assert.equal(listens,1);
    const connect=pageMethod('ClientPage','connectServer',{LanProbeService:LP,PairingService:PS,ConnectionState:C,MessageCodec:M});let connections=0;
    const client={uartLinkMode:true,connectionBusy:false,pageActive:true,serverAddress:'YOUR_LAN_SERVER_IP',serverPortText:'bad-port',
      pairCode:'4286',reconnectAttempts:0,syncSentCount:0,clearConnectionTimers(){},scheduleReconnect(){throw Error('Unexpected retry');},
      tcpTransport:{connectClient:async()=>{connections++;},sendFromClient:async message=>{assert.equal(M.decodeRegister(message).payload.clientAddress,'uart');client.connectionState=C.CONNECTED;return true;}}};
    await connect.call(client);assert.equal(connections,1);client.uartLinkMode=false;await connect.call(client);assert.equal(connections,1);
  });
  const liveFixturePath=path.join(root,'tests/fixtures/deepseek_responses.json');
  if (fs.existsSync(liveFixturePath)) await test('Authorized live responses pass the app parser without treating an empty camera as learning', () => {
    const fixtures=JSON.parse(fs.readFileSync(liveFixturePath,'utf8'));
    const phone=fixtures.find(row=>row.case==='single_phone'); const empty=fixtures.find(row=>row.case==='empty_camera');
    assert.equal(phone.status,200); assert.equal(empty.status,200);
    assert.equal(P.parse(phone.content,1).signal,D.DISTRACTED);
    assert.equal(P.parse(empty.content,2).signal,D.UNKNOWN);
  });
  const output={tests:results,scope:'Actual ArkTS service logic with mocked SDK/network; actual page methods extracted without ArkUI rendering.'};
  fs.mkdirSync(path.join(root,'test-results'),{recursive:true});
  fs.writeFileSync(path.join(root,'test-results/vision_fix_checks.json'),JSON.stringify(output,null,2));
  console.log(JSON.stringify({passed:results.filter(r=>r.passed).length,total:results.length,failures:results.filter(r=>!r.passed)},null,2));
  if(results.some(r=>!r.passed)) process.exitCode=1;
})();

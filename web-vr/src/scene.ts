import * as T from 'three';
import {OrbitControls} from 'three/addons/controls/OrbitControls.js';
import {StereoEffect} from 'three/addons/effects/StereoEffect.js';
import {buildGreenhouse,greenhouseView} from './greenhouse';
import {buildLearningForest,forestView} from './learning-forest';
import type {ForestState} from './forest-state';
export type Mode='overview'|'immersive'|'follow';
export type Devices={fan:boolean|null;led:boolean|null;pump:boolean|null};
export type Device=keyof Devices;
export const deviceNames:Record<Device,string>={fan:'通风风扇',led:'补光照明',pump:'灌溉水泵'};
export type Pose={p:number[];q:number[]};

export function createScene(host:HTMLElement,emitPose:(p:Pose)=>void,gazeAction:(d:Device)=>void,gazeProgress:(v:number)=>void){
  const scene=new T.Scene();scene.background=new T.Color('#dde1d2');scene.fog=new T.Fog('#d6dac9',32,85);
  const renderer=new T.WebGLRenderer({antialias:true,powerPreference:'high-performance'});
  renderer.setPixelRatio(Math.min(devicePixelRatio,1.5));renderer.shadowMap.enabled=true;renderer.shadowMap.type=T.PCFSoftShadowMap;
  renderer.toneMapping=T.ACESFilmicToneMapping;renderer.toneMappingExposure=1;host.appendChild(renderer.domElement);
  const camera=new T.PerspectiveCamera(55,1,.08,120);camera.position.set(...greenhouseView.overview);
  const controls=new OrbitControls(camera,renderer.domElement);controls.target.set(...greenhouseView.target);controls.enableDamping=true;
  controls.maxPolarAngle=Math.PI*.49;controls.minDistance=5;controls.maxDistance=27;controls.update();
  const stereo=new StereoEffect(renderer);stereo.setEyeSeparation(.064);
  scene.add(new T.HemisphereLight('#e1e9f1','#796b4f',1.45));
  const sun=new T.DirectionalLight('#fff1d0',2.6);sun.position.set(-9,16,5);sun.castShadow=true;sun.shadow.mapSize.set(2048,2048);
  Object.assign(sun.shadow.camera,{left:-11,right:11,top:12,bottom:-12,near:.5,far:45});sun.shadow.normalBias=.025;sun.shadow.bias=-.00015;sun.shadow.radius=3;scene.add(sun);
  const beforeGreenhouse=new Set(scene.children);
  const greenhouse=buildGreenhouse(scene,renderer);
  const greenhouseObjects=scene.children.filter(object=>!beforeGreenhouse.has(object));
  const learningForest=buildLearningForest(scene);
  let world:'forest'|'greenhouse'='forest';
  const forestBackground=new T.Color('#dce8da');
  let greenhouseBackground:T.Scene['background']=scene.background;
  const uiTextures:T.Texture[]=[];
  function label(text:string,w:number){
    const canvas=document.createElement('canvas');canvas.width=512;canvas.height=128;const c=canvas.getContext('2d')!;
    c.fillStyle='#e9eddf';c.beginPath();c.roundRect(0,0,512,128,12);c.fill();c.strokeStyle='#77907b';c.lineWidth=4;c.stroke();
    c.fillStyle='#203e30';c.font='600 31px Microsoft YaHei, sans-serif';c.textAlign='center';c.textBaseline='middle';c.fillText(text,256,64);
    const map=new T.CanvasTexture(canvas);map.colorSpace=T.SRGBColorSpace;uiTextures.push(map);
    const sprite=new T.Sprite(new T.SpriteMaterial({map,depthTest:true,toneMapped:false}));sprite.scale.set(w,w/4,1);sprite.userData.canvas=canvas;return sprite;
  }
  const buttons:T.Sprite[]=[];
  for(const [device,x,y,z,w] of [['fan',0,2.78,-6.15,1.8],['led',2.35,2.46,1.2,1.65],['pump',1.8,1.65,3.8,1.25]] as const){
    const b=label(deviceNames[device]+' · 注视操作',w);b.position.set(x,y,z);b.userData.device=device;scene.add(b);buttons.push(b);
  }
  const dataCanvas=document.createElement('canvas');dataCanvas.width=1024;dataCanvas.height=256;
  const dataTexture=new T.CanvasTexture(dataCanvas);dataTexture.colorSpace=T.SRGBColorSpace;uiTextures.push(dataTexture);
  const dataPanel=new T.Mesh(new T.PlaneGeometry(3.4,.85),new T.MeshBasicMaterial({map:dataTexture,toneMapped:false}));dataPanel.position.set(0,3.55,-6.5);scene.add(dataPanel);
  let mode:Mode='overview',devices:Devices={fan:false,led:false,pump:false},vr=false,active=true,lastSend=0,hasOrientation=false,vrStarted=0;
  let targetPose:Pose|null=null,headingOffset:T.Quaternion|null=null;const rawQ=new T.Quaternion();
  const ray=new T.Raycaster(),center=new T.Vector2(),clock=new T.Clock();let gazeKey='',gazeStart=0,gazeUsed=false;
  let dragging=false,lastX=0,lastY=0,yaw=0,pitch=0;
  const screenQ=new T.Quaternion(),screenAxis=new T.Vector3(0,0,1),q1=new T.Quaternion(-Math.sqrt(.5),0,0,Math.sqrt(.5));
  function resize(){const r=host.getBoundingClientRect();if(!r.width||!r.height)return;renderer.setSize(r.width,r.height);stereo.setSize(r.width,r.height);camera.aspect=r.width/r.height;camera.updateProjectionMatrix();}
  const observer=new ResizeObserver(resize);observer.observe(host);resize();
  function orientation(e:DeviceOrientationEvent){
    if(e.alpha===null||e.beta===null||e.gamma===null)return;hasOrientation=true;
    rawQ.setFromEuler(new T.Euler(T.MathUtils.degToRad(e.beta),T.MathUtils.degToRad(e.alpha),-T.MathUtils.degToRad(e.gamma),'YXZ'));rawQ.multiply(q1);
    rawQ.multiply(screenQ.setFromAxisAngle(screenAxis,-(screen.orientation?.angle??0)*Math.PI/180));
    if(!headingOffset){const facing=new T.Vector3(0,0,-1).applyQuaternion(rawQ);headingOffset=new T.Quaternion().setFromAxisAngle(new T.Vector3(0,1,0),Math.atan2(facing.x,-facing.z));}
  }
  window.addEventListener('deviceorientation',orientation);
  const down=(e:PointerEvent)=>{if(mode!=='immersive'||vr)return;dragging=true;lastX=e.clientX;lastY=e.clientY;renderer.domElement.setPointerCapture(e.pointerId);};
  const move=(e:PointerEvent)=>{if(!dragging)return;yaw-=(e.clientX-lastX)*.004;pitch=Math.max(-1.15,Math.min(1.15,pitch-(e.clientY-lastY)*.004));lastX=e.clientX;lastY=e.clientY;};
  const up=()=>{dragging=false;};renderer.domElement.addEventListener('pointerdown',down);renderer.domElement.addEventListener('pointermove',move);renderer.domElement.addEventListener('pointerup',up);renderer.domElement.addEventListener('pointercancel',up);
  function setMode(next:Mode){
    mode=next;vr=false;controls.enabled=next==='overview';targetPose=null;buttons.forEach(b=>b.visible=world==='greenhouse'&&next!=='overview');
    const view=world==='forest'?forestView:greenhouseView;
    if(next==='overview'){camera.position.set(view.overview[0],view.overview[1],view.overview[2]);controls.target.set(view.target[0],view.target[1],view.target[2]);controls.update();}
    else if(next==='immersive'){camera.position.set(view.eye[0],view.eye[1],view.eye[2]);camera.lookAt(0,view.eye[1],-5);yaw=pitch=0;}
    resize();
  }
  function setWorld(next:'forest'|'greenhouse'){
    world=next;greenhouseObjects.forEach(object=>object.visible=next==='greenhouse');learningForest.group.visible=next==='forest';
    dataPanel.visible=next==='greenhouse';
    if(next==='forest'){if(scene.background!==forestBackground)greenhouseBackground=scene.background;scene.background=forestBackground;}
    else scene.background=greenhouseBackground;
    scene.fog=new T.Fog(next==='forest'?'#dce8da':'#d6dac9',32,85);setMode(mode);
  }
  setWorld('forest');
  renderer.setAnimationLoop(()=>{
    if(!active)return;const dt=Math.min(clock.getDelta(),.05),now=performance.now();learningForest.tick(dt,now);
    if(world==='forest'&&scene.background!==forestBackground){greenhouseBackground=scene.background;scene.background=forestBackground;}
    if(mode==='overview')controls.update();
    else if(mode==='follow'&&targetPose){camera.position.lerp(new T.Vector3(...targetPose.p as [number,number,number]),.3);camera.quaternion.slerp(new T.Quaternion(...targetPose.q as [number,number,number,number]),.3);}
    else if(mode==='immersive'){if(vr&&hasOrientation&&headingOffset)camera.quaternion.copy(headingOffset).multiply(rawQ);else camera.quaternion.setFromEuler(new T.Euler(pitch,yaw,0,'YXZ'));}
    if(devices.fan===true)greenhouse.rotor.rotation.z-=dt*12;
    greenhouse.lightMaterial.emissiveIntensity=devices.led===true?2.1:0;greenhouse.growLights.forEach(l=>l.intensity=devices.led===true?9:0);
    greenhouse.waterFlow.visible=devices.pump===true;
    if(devices.pump===true)greenhouse.waterFlow.children.forEach((drop,i)=>{drop.position.z=3.25+((now*.0015+i*.19)%1)*.85;});
    greenhouse.pumpIndicator.color.set(devices.pump===true?'#34ad9b':devices.pump===false?'#60716a':'#b9aa83');
    if(mode!=='follow'&&now-lastSend>100){emitPose({p:camera.position.toArray(),q:camera.quaternion.toArray()});lastSend=now;}
    if(vr){
      ray.setFromCamera(center,camera);const hit=ray.intersectObjects(buttons)[0],key=hit?.object.userData.device||'';
      if(key!==gazeKey){gazeKey=key;gazeStart=now;gazeUsed=false;}
      const fraction=key?Math.min((now-gazeStart)/3000,1):0;gazeProgress(!hasOrientation&&now-vrStarted>4000?-1:fraction);
      if(fraction===1&&!gazeUsed){gazeUsed=true;gazeAction(key as Device);}stereo.render(scene,camera);
    }else renderer.render(scene,camera);
  });
  return {
    setMode,setWorld,
    setForest(value:ForestState|null){learningForest.setState(value);},
    // Kept for existing connection callers; natural mode has no animated communication paths.
    setFlowActive(_value:boolean){},
    setDevices(value:Devices){devices=value;for(const b of buttons){const key=b.userData.device as Device,state=value[key],c=(b.userData.canvas as HTMLCanvasElement).getContext('2d')!;c.clearRect(0,0,512,128);c.fillStyle='#e9eddf';c.fillRect(0,0,512,128);c.fillStyle='#203e30';c.textAlign='center';c.textBaseline='middle';c.font='600 31px Microsoft YaHei, sans-serif';c.fillText(deviceNames[key]+' · '+(state===null?'状态未知':state?'已开启':'已关闭'),256,44);c.font='24px Microsoft YaHei, sans-serif';c.fillText('注视操作',256,94);b.material.map!.needsUpdate=true;}},
    setTelemetry(data:{temp:number;humi:number;light:number}|null,source:string){
      const c=dataCanvas.getContext('2d')!;c.fillStyle='#f0f1e6';c.fillRect(0,0,1024,256);c.textAlign='center';c.textBaseline='middle';c.fillStyle='#506853';c.font='38px Microsoft YaHei';c.fillText(source,512,67);
      c.fillStyle='#213e2b';c.font='51px Microsoft YaHei';c.fillText(data?`${data.temp.toFixed(1)}℃   /   ${data.humi.toFixed(1)}%   /   ${Math.round(data.light)} Lux`:'等待实物环境数据',512,166);dataTexture.needsUpdate=true;
    },
    setPose(p:Pose){targetPose=p;},
    async enterVR(){const eventClass=globalThis.DeviceOrientationEvent as unknown as {requestPermission?:()=>Promise<string>}|undefined;if(eventClass?.requestPermission&&await eventClass.requestPermission()!=='granted')throw new Error('需要允许手机运动与方向权限');setMode('immersive');vr=true;vrStarted=performance.now();headingOffset=null;hasOrientation=false;gazeKey='';gazeUsed=false;resize();},
    exitVR(){vr=false;headingOffset=null;setMode('immersive');},
    dispose(){
      active=false;renderer.setAnimationLoop(null);observer.disconnect();window.removeEventListener('deviceorientation',orientation);controls.dispose();greenhouse.dispose();uiTextures.forEach(t=>t.dispose());
      const geometries=new Set<T.BufferGeometry>(),materials=new Set<T.Material>();
      scene.traverse(o=>{if(o instanceof T.Mesh||o instanceof T.Line||o instanceof T.Points)geometries.add(o.geometry);if(o instanceof T.Mesh||o instanceof T.Sprite||o instanceof T.Line||o instanceof T.Points)(Array.isArray(o.material)?o.material:[o.material]).forEach(m=>materials.add(m));});
      geometries.forEach(g=>g.dispose());materials.forEach(m=>m.dispose());renderer.dispose();renderer.domElement.remove();
    }
  };
}

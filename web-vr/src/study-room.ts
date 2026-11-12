import * as T from 'three';

// Metres: one learner's desk, with two terminals and the existing three IoT nodes.
export const studyRoomView={overview:[7,5.4,8.5],target:[0,1,-.9],eye:[0,1.6,.1]} as const;

export function buildStudyRoom(scene:T.Scene){
  const root=new T.Group();root.name='学习环境舱';scene.add(root);
  const textures:T.Texture[]=[];
  const mat=(color:string,roughness=.7)=>new T.MeshStandardMaterial({color,roughness});
  const ivory=mat('#f4efe3'),mint=mat('#dbe8dc'),wood=mat('#c7a477'),dark=mat('#334a48'),metal=mat('#8d9f99',.4);
  const teal=mat('#3e8c7c'),leaf=mat('#668e59'),soil=mat('#675844'),paper=mat('#fff8e8'),blue=mat('#668b9a');
  function mesh(geometry:T.BufferGeometry,material:T.Material,x:number,y:number,z:number,parent:T.Object3D=root){
    const object=new T.Mesh(geometry,material);object.position.set(x,y,z);object.castShadow=true;object.receiveShadow=true;parent.add(object);return object;
  }
  const box=(w:number,h:number,d:number,m:T.Material,x:number,y:number,z:number,parent:T.Object3D=root)=>mesh(new T.BoxGeometry(w,h,d),m,x,y,z,parent);
  function rod(a:T.Vector3,b:T.Vector3,r:number,m:T.Material=metal,parent:T.Object3D=root){
    const object=mesh(new T.CylinderGeometry(r,r,a.distanceTo(b),12),m,0,0,0,parent);
    object.position.copy(a).add(b).multiplyScalar(.5);object.quaternion.setFromUnitVectors(new T.Vector3(0,1,0),b.clone().sub(a).normalize());return object;
  }
  const v=(x:number,y:number,z:number)=>new T.Vector3(x,y,z);
  function sign(text:string,x:number,y:number,z:number,width=1.1,height=.23,bg='#edf2e9',fg='#34544c'){
    const canvas=document.createElement('canvas');canvas.width=768;canvas.height=192;const ctx=canvas.getContext('2d')!;
    ctx.fillStyle=bg;ctx.fillRect(0,0,768,192);ctx.fillStyle=fg;ctx.font='600 58px Microsoft YaHei, sans-serif';ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillText(text,384,96);
    const texture=new T.CanvasTexture(canvas);texture.colorSpace=T.SRGBColorSpace;textures.push(texture);
    return mesh(new T.PlaneGeometry(width,height),new T.MeshBasicMaterial({map:texture,toneMapped:false}),x,y,z);
  }
  // Open cutaway walls keep the overview legible; the eye-level view faces the desk.
  box(8.8,.16,7.1,ivory,0,-.08,0);
  box(8.8,3.8,.12,mint,0,1.9,-3.55);
  box(.12,3.8,7.1,ivory,-4.4,1.9,0);
  for(let x=-4;x<4.4;x+=.55)box(.012,.003,7.05,wood,x,.005,0);
  box(8.6,.08,.06,wood,0,.08,-3.46);
  box(.06,.08,6.9,wood,-4.31,.08,0);
  // Daylight window and a quiet wall identity, without a second agricultural scene.
  box(2.7,1.85,.045,wood,-2.5,2.25,-3.45);
  box(2.5,1.65,.04,mat('#c6dee1'),-2.5,2.25,-3.41);
  box(.06,1.66,.06,ivory,-2.5,2.25,-3.37);box(2.5,.06,.06,ivory,-2.5,2.25,-3.37);
  sign('鸿芯智学',.8,3.35,-3.46,2.2,.47);
  sign('观察 · 陪伴 · 生长',.8,3.0,-3.45,2.5,.27);
  // Single learning desk and chair.
  box(4.7,.12,1.65,wood,0,.86,-1.6);
  for(const x of [-2.1,2.1])for(const z of [-2.22,-.99])box(.09,.8,.09,ivory,x,.4,z);
  box(4.5,.15,.06,ivory,0,.65,-2.23);
  box(.84,.12,.8,teal,-.1,.51,.0);box(.84,.84,.1,teal,-.1,.96,.36);
  for(const x of [-.43,.23])for(const z of [-.3,.3])box(.05,.45,.05,metal,x,.23,z);
  const rug=mesh(new T.CircleGeometry(1.45,64),mat('#c0d5c4'),0,.012,.1);rug.rotation.x=-Math.PI/2;
  // A: camera terminal. B: forest terminal. Decorative screens carry roles, not fabricated results.
  function terminal(x:number,label:string,camera:boolean){
    box(.72,.07,.42,dark,x,.955,-1.88);box(.07,.25,.07,metal,x,1.1,-2.02);
    box(.91,.6,.07,dark,x,1.42,-2.02);box(.82,.49,.015,mat(camera?'#d5e5e2':'#c7d6b7'),x,1.42,-1.975);
    sign(label,x,1.42,-1.96,.74,.18,camera?'#d5e5e2':'#c7d6b7');
    if(camera){const lens=mesh(new T.CylinderGeometry(.04,.04,.035,16),dark,x,1.76,-2.015);lens.rotation.x=Math.PI/2;}
  }
  terminal(-1.15,'A · 观察终端',true);terminal(.05,'B · 森林终端',false);
  // Open notebook and pen show the target single-person activity.
  box(.81,.025,.5,paper,-.4,.94,-1.03);box(.012,.027,.5,wood,-.4,.955,-1.03);
  for(let line=0;line<5;line++)box(.27,.002,.006,blue,-.2,.956,-1.2+line*.075);
  rod(v(.17,.96,-.85),v(.46,.96,-1.15),.012,dark);
  // Desk lamp; intensity is updated only from the existing device state.
  mesh(new T.CylinderGeometry(.2,.22,.05,24),dark,-2,.965,-1.43);
  rod(v(-2,.99,-1.43),v(-2,1.85,-1.43),.035,dark);
  rod(v(-2,1.85,-1.43),v(-1.53,1.85,-1.43),.035,dark);
  box(.61,.09,.19,dark,-1.52,1.83,-1.43);
  const lightMaterial=new T.MeshStandardMaterial({color:'#fff3cb',emissive:'#ffe6a1',emissiveIntensity:0});
  box(.55,.018,.16,lightMaterial,-1.52,1.777,-1.43);
  const light=new T.PointLight('#ffe9b8',0,2.7,2);light.position.set(-1.52,1.71,-1.43);root.add(light);
  // Small desk fan, retaining the existing state-driven rotor animation.
  const fan=new T.Group();fan.position.set(1.12,1.38,-1.95);root.add(fan);
  box(.36,.05,.3,ivory,0,-.43,0,fan);rod(v(0,-.4,0),v(0,-.02,0),.035,metal,fan);
  const ring=mesh(new T.TorusGeometry(.26,.026,8,32),dark,0,0,0,fan);
  const rotor=new T.Group();rotor.position.z=.01;fan.add(rotor);
  for(let i=0;i<3;i++){const blade=mesh(new T.SphereGeometry(.12,12,6),teal,Math.cos(i*2*Math.PI/3)*.11,Math.sin(i*2*Math.PI/3)*.11,0,rotor);blade.scale.set(1,.42,.12);blade.rotation.z=i*2*Math.PI/3;}
  mesh(new T.SphereGeometry(.045,12,6),dark,0,0,.035,fan);ring.castShadow=false;
  // One desktop pot, with a manual watering channel, not a crop-irrigation bed.
  const pot=new T.Group();pot.position.set(1.91,.94,-1.22);root.add(pot);
  mesh(new T.CylinderGeometry(.19,.14,.32,24),mat('#c68c68'),0,.16,0,pot);
  mesh(new T.CylinderGeometry(.173,.173,.015,24),soil,0,.325,0,pot);
  rod(v(0,.33,0),v(0,.98,0),.018,leaf,pot);
  for(let i=0;i<6;i++){const angle=i*2.4;const foliage=mesh(new T.SphereGeometry(.16,12,7),leaf,Math.cos(angle)*.12,.48+i*.07,Math.sin(angle)*.12,pot);foliage.scale.set(1,.24,.48);foliage.rotation.set(0,-angle,.4);}
  // Visible reservoir/pump and state indicator: no water-flow measurement is claimed.
  mesh(new T.CylinderGeometry(.12,.13,.32,20),blue,2.04,1.1,-2.02);
  box(.23,.14,.17,ivory,1.75,1.02,-2.02);
  rod(v(1.75,1.1,-2.02),v(1.91,1.37,-1.22),.012,blue);
  const pumpIndicator=new T.MeshStandardMaterial({color:'#60716a'});
  mesh(new T.SphereGeometry(.025,10,6),pumpIndicator,1.75,1.11,-1.93);
  const waterFlow=new T.Group();waterFlow.name='水泵回报状态动效';root.add(waterFlow);waterFlow.visible=false;
  for(let i=0;i<3;i++)mesh(new T.SphereGeometry(.014,8,6),blue,1.91,1.31+i*.03,-1.22,waterFlow);
  // LoRa sensor, gateway and relay modules beside the desk, with their existing roles.
  box(.9,1.3,.38,ivory,3.2,.65,-1.95);
  for(let type=0;type<3;type++){
    const x=2.92+type*.28;
    box(.23,.29,.07,dark,x,1.53,-1.94);box(.19,.24,.012,teal,x,1.53,-1.898);
    box(.09,.08,.025,blue,x,1.55,-1.878);rod(v(x+.06,1.68,-1.94),v(x+.06,1.9,-1.94),.007,metal);
  }
  sign('采集 / 网关 / 执行',3.2,1.19,-1.74,1.1,.19);
  // Bookcase is a simple setting cue, with no external textures or model downloads.
  box(1.3,2,.35,wood,-3.45,1,-2.8);
  for(let row=0;row<3;row++){
    box(1.2,.035,.38,ivory,-3.45,.17+row*.62,-2.57);
    for(let book=0;book<5;book++)box(.13,.36+book*.015,.21,[teal,blue,paper][book%3],-3.9+book*.22,.39+row*.62,-2.52);
  }
  return {root,rotor,lightMaterial,deskLights:[light],waterFlow,pumpIndicator,dispose(){textures.forEach(texture=>texture.dispose());}};
}

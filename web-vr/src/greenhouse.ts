import * as T from 'three';
import {RGBELoader} from 'three/addons/loaders/RGBELoader.js';

// Metres throughout: the planting beds sit on the ground and the eye point is in the aisle.
export const greenhouseView={overview:[9,5.9,11.8],target:[0,1.05,-.5],eye:[0,1.65,4.8]} as const;

export function buildGreenhouse(scene:T.Scene,renderer:T.WebGLRenderer){
  const textures=new Set<T.Texture>();let alive=true;let environment:T.WebGLRenderTarget|null=null;
  const load=new T.TextureLoader();
  function texture(file:string,repeat:number,color=false){
    const t=load.load('/materials/'+file);t.wrapS=t.wrapT=T.RepeatWrapping;t.repeat.set(repeat,repeat);
    t.anisotropy=Math.min(renderer.capabilities.getMaxAnisotropy(),8);if(color)t.colorSpace=T.SRGBColorSpace;textures.add(t);return t;
  }
  const soilColor=texture('soil-color.jpg',3,true),soilNormal=texture('soil-normal.jpg',3),soilRough=texture('soil-rough.jpg',3);
  const soil=new T.MeshStandardMaterial({map:soilColor,normalMap:soilNormal,normalScale:new T.Vector2(.24,.24),roughnessMap:soilRough,roughness:1,color:'#b19b7f'});
  const groundColor=texture('field-color.jpg',24,true);
  const ground=new T.MeshStandardMaterial({map:groundColor,color:'#d3d2b6',roughness:1});
  const steel=new T.MeshStandardMaterial({color:'#a8afaa',metalness:.76,roughness:.42});
  const black=new T.MeshStandardMaterial({color:'#252b28',roughness:.72});
  const plastic=new T.MeshStandardMaterial({color:'#e0ded3',roughness:.76});
  const white=new T.MeshStandardMaterial({color:'#eceee4',roughness:.55});
  const wood=new T.MeshStandardMaterial({color:'#9b8666',roughness:.98});
  const concrete=new T.MeshStandardMaterial({color:'#a59f8d',roughness:1});
  const pcb=new T.MeshStandardMaterial({color:'#216346',roughness:.66});
  const blue=new T.MeshStandardMaterial({color:'#296eae',roughness:.58});
  const film=new T.MeshPhysicalMaterial({color:'#f0f2dd',roughness:.38,metalness:0,transparent:true,opacity:.16,side:T.DoubleSide,depthWrite:false});
  const root=new T.Group();root.name='温室与设备';scene.add(root);
  function mesh(g:T.BufferGeometry,m:T.Material,x=0,y=0,z=0,parent:T.Object3D=root,shadow=true){const o=new T.Mesh(g,m);o.position.set(x,y,z);o.castShadow=shadow;o.receiveShadow=true;parent.add(o);return o;}
  function box(w:number,h:number,d:number,m:T.Material,x:number,y:number,z:number,parent:T.Object3D=root){return mesh(new T.BoxGeometry(w,h,d),m,x,y,z,parent);}
  function rod(a:T.Vector3,b:T.Vector3,r=.027,m:T.Material=steel,parent:T.Object3D=root){const o=mesh(new T.CylinderGeometry(r,r,a.distanceTo(b),10),m,0,0,0,parent);o.position.copy(a).add(b).multiplyScalar(.5);o.quaternion.setFromUnitVectors(new T.Vector3(0,1,0),b.clone().sub(a).normalize());return o;}
  const v=(x:number,y:number,z:number)=>new T.Vector3(x,y,z);
  mesh(new T.PlaneGeometry(110,110),ground,0,-.065,0).rotation.x=-Math.PI/2;
  box(10.6,.035,15,soil,0,-.05,-.65);
  // Gravel-coloured compacted central path, with low concrete edging rather than a display plinth.
  box(1.35,.055,15,concrete,0,-.012,-.15);
  for(const x of [-.76,.76])box(.10,.15,12.3,concrete,x,.04,-.65);
  for(const x of [-2.35,2.35]){
    box(2.65,.22,11.7,soil,x,.065,-.65);
    for(const side of [-1,1])box(.055,.20,11.8,wood,x+side*1.35,.055,-.65);
    for(const z of [-6.5,5.2])box(2.75,.2,.055,wood,x,.055,z);
    // Drip lines connect to the irrigation manifold at the front of the beds.
    for(const dx of [-.62,.62])rod(v(x+dx,.205,-6.25),v(x+dx,.205,5),.012,black);
  }
  // Realistic polytunnel geometry: bent galvanised ribs, longitudinal purlins and wall film.
  const ribs=[-6.7,-4.7,-2.7,-.7,1.3,3.3,5.3];
  for(const z of ribs){
    for(const x of [-4.4,4.4]){rod(v(x,0,z),v(x,2.55,z),.033);box(.15,.07,.18,concrete,x,.015,z);}
    const points=Array.from({length:41},(_,i)=>{const a=i/40*Math.PI;return v(Math.cos(a)*4.4,2.55+Math.sin(a)*1.75,z);});
    mesh(new T.TubeGeometry(new T.CatmullRomCurve3(points),40,.033,8,false),steel);
  }
  for(const a of [.0,.42,.82,1.18,1.57,1.96,2.32,2.72,Math.PI]){
    const x=Math.cos(a)*4.4,y=2.55+Math.sin(a)*1.75;rod(v(x,y,-6.7),v(x,y,5.3),.022);
  }
  for(const x of [-4.4,4.4]){rod(v(x,.3,-6.7),v(x,.3,5.3),.024);rod(v(x,1.45,-6.7),v(x,1.45,5.3),.02);}
  // One double-sided indexed roof surface avoids overlapping panes and their depth flicker.
  const roofPositions:number[]=[],roofIndices:number[]=[],roofUV:number[]=[];
  for(let j=0;j<=12;j++)for(let i=0;i<=40;i++){const a=i/40*Math.PI;roofPositions.push(Math.cos(a)*4.4,2.55+Math.sin(a)*1.75,-6.7+j);roofUV.push(i/40,j/12);}
  for(let j=0;j<12;j++)for(let i=0;i<40;i++){const a=j*41+i,b=a+41;roofIndices.push(a,b,a+1,b,b+1,a+1);}
  const roofGeo=new T.BufferGeometry();roofGeo.setAttribute('position',new T.Float32BufferAttribute(roofPositions,3));roofGeo.setAttribute('uv',new T.Float32BufferAttribute(roofUV,2));roofGeo.setIndex(roofIndices);roofGeo.computeVertexNormals();
  const roofMesh=mesh(roofGeo,film,0,0,0,root,false);roofMesh.name='拱形棚膜';
  for(const x of [-4.41,4.41]){const wall=mesh(new T.PlaneGeometry(12,2.55),film,x,1.275,-.7,root,false);wall.rotation.y=Math.PI/2;}
  box(8.8,2.55,.015,film,0,1.275,-6.72);
  // Front entry, open to the central aisle.
  for(const x of [-.8,.8])rod(v(x,0,5.3),v(x,2.42,5.3),.031);
  rod(v(-.8,2.42,5.3),v(.8,2.42,5.3),.031);
  for(const x of [-4.4,4.4])rod(v(x,0,-6.7),v(0,4.3,-6.7),.016);
  rod(v(-4.4,2.7,-6.65),v(4.4,2.7,-6.65),.024);
  for(const x of [-1.7,1.7])rod(v(x,2.7,-6.6),v(x,4.05,-6.6),.017);

  // One instanced mesh for the curved leaves keeps the phone stereo workload bounded.
  let seed=11317;const random=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;};
  const leafGeo=new T.BufferGeometry(),positions:number[]=[],uvs:number[]=[],indices:number[]=[],colors:number[]=[];
  const sx=10,sy=18;
  for(let j=0;j<=sy;j++)for(let i=0;i<=sx;i++){
    const t=j/sy,u=i/sx*2-1;
    const width=Math.pow(Math.sin(Math.PI*t),.66)*(.22+.012*Math.sin(t*42+u*5));
    positions.push(u*width,.16*Math.sin(t*Math.PI)+.035*u*u*Math.sin(t*Math.PI)+.012*Math.sin(t*37+u*9)*Math.abs(u),t*.65);
    uvs.push(i/sx,t);const rib=Math.exp(-Math.abs(u)*23)*.24,edge=Math.abs(u)*.06;colors.push(.60+rib-edge,.80+rib-edge,.36+rib*.7);
  }
  for(let j=0;j<sy;j++)for(let i=0;i<sx;i++){let a=j*(sx+1)+i,b=a+sx+1;indices.push(a,b,a+1,b,b+1,a+1);}
  leafGeo.setAttribute('position',new T.Float32BufferAttribute(positions,3));leafGeo.setAttribute('uv',new T.Float32BufferAttribute(uvs,2));leafGeo.setAttribute('color',new T.Float32BufferAttribute(colors,3));leafGeo.setIndex(indices);leafGeo.computeVertexNormals();
  const leafCanvas=document.createElement('canvas');leafCanvas.width=256;leafCanvas.height=512;const lc=leafCanvas.getContext('2d')!;
  lc.fillStyle='#c1d69b';lc.fillRect(0,0,256,512);
  for(let i=0;i<7000;i++){const a=random();lc.fillStyle=a>.5?'#91ad733b':'#e0edbd32';lc.fillRect(random()*256,random()*512,1+random()*3,1+random()*4);}
  lc.strokeStyle='#dae9b773';lc.lineWidth=2;lc.beginPath();lc.moveTo(128,0);lc.lineTo(128,512);lc.stroke();
  for(let j=40;j<500;j+=44)for(const side of [-1,1]){lc.lineWidth=.9;lc.beginPath();lc.moveTo(128,j);lc.quadraticCurveTo(128+side*46,j+20,128+side*125,j+74);lc.stroke();}
  const leafMap=new T.CanvasTexture(leafCanvas);leafMap.colorSpace=T.SRGBColorSpace;textures.add(leafMap);
  const leafMat=new T.MeshStandardMaterial({map:leafMap,color:'#c1d5a7',roughness:.76,metalness:0,side:T.DoubleSide,vertexColors:true});
  const leaves=new T.InstancedMesh(leafGeo,leafMat,4*14*17);leaves.castShadow=true;leaves.receiveShadow=true;leaves.name='弯曲叶片作物';root.add(leaves);
  const dummy=new T.Object3D();let k=0;
  for(const x of [-2.98,-1.72,1.72,2.98])for(let row=0;row<14;row++){
    if(x>0&&row>=11)continue; // Reserve a clear service bay for the pump and its concrete pad.
    const px=x+(random()-.5)*.12,pz=-5.95+row*.80+(random()-.5)*.12,scale=.74+random()*.27;
    for(let leaf=0;leaf<17;leaf++){
      const inner=leaf>10,angle=leaf*2.39996+random()*.18;
      dummy.position.set(px,.205+(inner?.04:0),pz);dummy.rotation.set(inner?-.65-random()*.5:-.12-random()*.28,angle,(random()-.5)*.10);
      const f=scale*(inner?.58:.88)*(1+random()*.18);dummy.scale.set(f,f,f);dummy.updateMatrix();leaves.setMatrixAt(k,dummy.matrix);leaves.setColorAt(k,new T.Color().setHSL(.23+random()*.035,.35+random()*.13,.54+random()*.1));k++;
    }
  }
  leaves.count=k;leaves.instanceMatrix.needsUpdate=true;
  // A few small stones add scale, without hundreds of separate draw calls.
  const stones=new T.InstancedMesh(new T.IcosahedronGeometry(.035,0),concrete,120);root.add(stones);
  for(let i=0;i<120;i++){dummy.position.set((random()-.5)*1.14,.023,-6.8+random()*13.3);dummy.rotation.set(random()*3,random()*3,random()*3);dummy.scale.setScalar(.45+random());dummy.updateMatrix();stones.setMatrixAt(i,dummy.matrix);}

  function sticker(text:string,w:number,h:number){const c=document.createElement('canvas');c.width=512;c.height=192;const ctx=c.getContext('2d')!;ctx.fillStyle='#e7e7d9';ctx.fillRect(0,0,512,192);ctx.fillStyle='#243931';ctx.font='600 44px Microsoft YaHei';ctx.textAlign='center';ctx.fillText(text,256,112);const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;textures.add(t);return mesh(new T.PlaneGeometry(w,h),new T.MeshStandardMaterial({map:t,roughness:.86}),0,0,0,root,false);}
  // The three green circuit boards follow the supplied sensor/gateway/relay hardware.
  function enclosure(x:number,y:number,z:number,type:number){
    const g=new T.Group();g.position.set(x,y,z);root.add(g);
    box(.53,.69,.16,plastic,0,0,0,g);box(.42,.55,.025,pcb,0,0,.096,g);
    box(.14,.29,.035,blue,-.075,.005,.126,g);box(.085,.085,.02,black,-.075,.005,.153,g);
    if(type<2){box(.17,.13,.045,steel,.10,.15,.13,g);rod(v(.14,.34,0),v(.14,.81,0),.012,black,g);}
    if(type===0){box(.07,.07,.03,white,.1,-.08,.13,g);box(.07,.075,.03,black,.1,-.21,.13,g);}
    if(type===1)box(.09,.13,.04,black,.1,-.1,.13,g);
    if(type===2)for(let i=0;i<3;i++)box(.115,.13,.095,blue,-.13+i*.13,-.13,.165,g);
    for(const a of [-.21,.21])for(const b of [-.29,.29]){const screw=mesh(new T.CylinderGeometry(.018,.018,.01,8),steel,a,b,.091,g);screw.rotation.x=Math.PI/2;}
    const cover=new T.MeshPhysicalMaterial({color:'#e6ece7',roughness:.22,transparent:true,opacity:.15,depthWrite:false});box(.47,.61,.02,cover,0,0,.226,g);
    return g;
  }
  for(const [x,z,type] of [[-3.92,-1.1,0],[-3.92,3.1,1],[3.92,2.9,2]]){
    rod(v(x,0,z),v(x,1.95,z),.027);enclosure(x,1.37,z,type);
    const s=sticker(['采集节点','本地网关','执行节点'][type],.61,.23);s.position.set(x,1.88,z+.24);
    rod(v(x,1.0,z+.03),v(x,.15,z+.03),.012,black);
  }
  const fan=new T.Group();fan.position.set(0,2.03,-6.47);root.add(fan);
  box(1.02,1.02,.17,plastic,0,0,0,fan);
  const opening=mesh(new T.CylinderGeometry(.43,.43,.18,36),black,0,0,.02,fan);opening.rotation.x=Math.PI/2;
  const rotor=new T.Group();rotor.position.z=.13;fan.add(rotor);
  const bladeGeo=new T.Shape();bladeGeo.moveTo(.05,.03);bladeGeo.bezierCurveTo(.29,.03,.48,.17,.35,.32);bladeGeo.bezierCurveTo(.22,.41,.1,.32,.05,.03);
  for(let i=0;i<5;i++){const blade=mesh(new T.ShapeGeometry(bladeGeo,10),black,0,0,0,rotor);blade.rotation.z=i*Math.PI*2/5;}
  const hub=mesh(new T.SphereGeometry(.1,16,8),black,0,0,.03,rotor);hub.scale.z=.45;
  for(let i=1;i<=4;i++){const ring=mesh(new T.TorusGeometry(i*.105,.008,5,40),steel,0,0,.19,fan);ring.castShadow=false;}
  for(let i=0;i<8;i++){const a=i*Math.PI/4;rod(v(Math.cos(a)*.43,Math.sin(a)*.43,.19),v(-Math.cos(a)*.43,-Math.sin(a)*.43,.19),.006,steel,fan);}
  const fs=sticker('通风风扇',.85,.25);fs.position.set(0,2.76,-6.2);

  // Generic pump placement follows the relay channel; no flow or water-level measurements are implied.
  const pump=new T.Group();pump.position.set(1.8,.2,3.8);pump.name='灌溉水泵与储水桶';root.add(pump);
  box(1.35,.12,1.5,concrete,0,.04,0,pump);
  mesh(new T.CylinderGeometry(.3,.32,.86,28),plastic,-.35,.53,-.15,pump);
  mesh(new T.CylinderGeometry(.32,.32,.055,28),black,-.35,.985,-.15,pump);
  const pumpBody=mesh(new T.CylinderGeometry(.14,.14,.48,24),blue,.32,.27,-.1,pump);pumpBody.rotation.z=Math.PI/2;
  box(.55,.055,.28,steel,.32,.12,-.1,pump);
  for(let i=0;i<5;i++){const rib=mesh(new T.TorusGeometry(.145,.008,6,24),steel,.23+i*.045,.27,-.1,pump);rib.rotation.y=Math.PI/2;}
  mesh(new T.SphereGeometry(.14,20,12),black,.08,.27,-.1,pump);
  rod(v(-.35,.20,-.15),v(-.35,.20,.18),.025,black,pump);
  rod(v(-.35,.20,.18),v(.08,.20,.18),.025,black,pump);
  rod(v(.08,.20,.18),v(.08,.27,-.1),.025,black,pump);
  rod(v(.08,.27,-.1),v(.08,.27,-.55),.026,black,pump);
  const pipeGlass=new T.MeshPhysicalMaterial({color:'#d4e3d9',transparent:true,opacity:.23,roughness:.2,depthWrite:false});
  rod(v(1.88,.47,3.25),v(1.88,.47,4.1),.035,pipeGlass);
  rod(v(1.88,.47,4.1),v(1.88,.205,4.7),.025,black);
  rod(v(-3.05,.205,4.7),v(3.05,.205,4.7),.022,black);
  for(const x of [-2.97,-1.73,1.73,2.97])rod(v(x,.205,4.7),v(x,.205,5),.019,black);
  rod(v(3.92,.85,2.93),v(3.92,.10,2.93),.01,black);
  rod(v(3.92,.10,2.93),v(2.25,.10,3.8),.01,black);
  const pumpIndicator=new T.MeshStandardMaterial({color:'#60716a',roughness:.5});
  mesh(new T.SphereGeometry(.025,10,6),pumpIndicator,.32,.38,.01,pump);
  const waterFlow=new T.Group();waterFlow.name='水泵状态可视化';waterFlow.visible=false;root.add(waterFlow);
  const dropGeometry=new T.SphereGeometry(.018,8,6),water=new T.MeshBasicMaterial({color:'#3b9dca',toneMapped:false});
  for(let i=0;i<5;i++)mesh(dropGeometry,water,1.88,.47,3.25+i*.17,waterFlow,false);
  const ps=sticker('灌溉水泵',.75,.22);ps.position.set(1.8,.82,4.15);

  const lightMaterial=new T.MeshStandardMaterial({color:'#e4dfc2',roughness:.42,emissive:'#fff1b5',emissiveIntensity:0});
  const growLights:T.PointLight[]=[];
  for(const x of [-2.35,2.35])for(const z of [-3.7,1.2]){
    box(.12,.09,1.65,steel,x,2.27,z);box(.10,.022,1.57,lightMaterial,x,2.214,z);
    for(const end of [-.67,.67])rod(v(x,2.33,z+end),v(x,3.98,z+end),.005);
    const glow=new T.PointLight('#fff2cc',0,4.4,2);glow.position.set(x,2.15,z);root.add(glow);growLights.push(glow);
  }
  // The meadow environment and textured ground replace the earlier display-stage surroundings.
  for(const x of [-14,14])for(let z=-18;z<13;z+=4){rod(v(x,0,z),v(x,1.2,z),.045,wood);}
  new RGBELoader().load('/materials/meadow.hdr',hdr=>{
    if(!alive){hdr.dispose();return;}
    hdr.mapping=T.EquirectangularReflectionMapping;
    const pmrem=new T.PMREMGenerator(renderer);environment=pmrem.fromEquirectangular(hdr);scene.environment=environment.texture;
    scene.environmentIntensity=.65;scene.background=hdr;scene.backgroundIntensity=1;scene.backgroundBlurriness=.045;textures.add(hdr);pmrem.dispose();
  },undefined,()=>{/* Daylight hemisphere lighting remains usable if an asset cannot load. */});
  return {rotor,lightMaterial,growLights,waterFlow,pumpIndicator,root,dispose(){alive=false;environment?.dispose();textures.forEach(t=>t.dispose());}};
}

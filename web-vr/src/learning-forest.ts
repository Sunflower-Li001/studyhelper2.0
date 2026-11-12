import * as T from 'three';
import {treeLayout,type ForestState} from './forest-state';

export const forestView={overview:[13,10,15] as [number,number,number],target:[0,.8,0] as [number,number,number],eye:[0,1.7,6] as [number,number,number]};
export function buildLearningForest(scene:T.Scene){
  const group=new T.Group();scene.add(group);
  const grass=new T.MeshStandardMaterial({color:'#718c5b',roughness:1});
  const soil=new T.MeshStandardMaterial({color:'#9c8c66',roughness:1});
  const bark=new T.MeshStandardMaterial({color:'#79573b',roughness:1});
  const leaf=new T.MeshStandardMaterial({color:'#3a7950',roughness:.9});
  const muted=new T.MeshStandardMaterial({color:'#a38b60',roughness:1});
  const ground=new T.Mesh(new T.CylinderGeometry(11,11.3,.6,64),grass);ground.position.y=-.35;ground.receiveShadow=true;group.add(ground);
  const path=new T.Mesh(new T.CircleGeometry(2.1,48),soil);path.rotation.x=-Math.PI/2;path.position.y=-.035;path.receiveShadow=true;group.add(path);
  const ring=new T.Mesh(new T.TorusGeometry(2.2,.035,8,80),new T.MeshStandardMaterial({color:'#cae7ad',emissive:'#528b48',emissiveIntensity:.35}));ring.rotation.x=Math.PI/2;ring.position.y=.01;group.add(ring);
  const trunkGeometry=new T.CylinderGeometry(.09,.15,1,7),leafGeometry=new T.ConeGeometry(.82,1.5,9);
  function tree(){
    const root=new T.Group();const trunk=new T.Mesh(trunkGeometry,bark);trunk.position.y=.5;trunk.castShadow=true;root.add(trunk);
    for(let i=0;i<3;i++){const crown=new T.Mesh(leafGeometry,leaf);crown.position.y=1.25+i*.55;crown.scale.setScalar(1-i*.16);crown.castShadow=true;root.add(crown);}
    group.add(root);return root;
  }
  const trees=Array.from({length:36},()=>tree()),current=tree();trees.forEach(t=>t.visible=false);current.visible=false;
  const stoneMaterial=new T.MeshStandardMaterial({color:'#b5b9a0',roughness:1});
  for(let i=0;i<24;i++){
    const stone=new T.Mesh(new T.DodecahedronGeometry(.22+(i%3)*.08,0),stoneMaterial);
    const a=i/24*Math.PI*2;stone.position.set(Math.cos(a)*10.6,.05,Math.sin(a)*10.6);stone.scale.y=.6;stone.castShadow=true;group.add(stone);
  }
  const hillMaterial=new T.MeshStandardMaterial({color:'#829a73',roughness:1,flatShading:true});
  for(let i=0;i<9;i++){
    const hill=new T.Mesh(new T.ConeGeometry(5+(i%3),4+(i%4),5),hillMaterial);
    const a=i/9*Math.PI*2;hill.position.set(Math.cos(a)*25,-.7,Math.sin(a)*25);hill.rotation.y=i;group.add(hill);
  }
  const fireflies=new T.BufferGeometry();const points=new Float32Array(48*3);
  for(let i=0;i<48;i++){points[i*3]=Math.sin(i*8.7)*8;points[i*3+1]=.8+(i%7)*.32;points[i*3+2]=Math.cos(i*6.1)*8;}
  fireflies.setAttribute('position',new T.BufferAttribute(points,3));
  const glints=new T.Points(fireflies,new T.PointsMaterial({color:'#e4f7bd',size:.055,transparent:true,opacity:.55}));group.add(glints);
  let forest:ForestState|null=null,displayGrowth=.1,targetGrowth=.1;
  return {group,
    setState(value:ForestState|null){
      if(!value)return;forest=value;const layout=treeLayout(value);
      trees.forEach((root,i)=>{const t=layout[i];root.visible=!!t;if(!t)return;root.position.set(t.x,0,t.z);root.scale.setScalar(t.scale);
        for(const crown of root.children.slice(1))(crown as T.Mesh).material=t.healthy?leaf:muted;});
      current.visible=value.mode!=='idle';targetGrowth=.12+value.growth*.95;
      const currentLeaf=new T.Color(value.health>=80?'#4d9657':value.health>=50?'#829c50':'#a2915c');
      // One material per current tree; replace its color rather than allocate every heartbeat.
      for(const crown of current.children.slice(1)){
        const mesh=crown as T.Mesh;
        if(mesh.material===leaf)mesh.material=leaf.clone();
        (mesh.material as T.MeshStandardMaterial).color.copy(currentLeaf);
      }
    },
    tick(dt:number,time:number){
      displayGrowth=T.MathUtils.damp(displayGrowth,targetGrowth,5,dt);current.scale.setScalar(displayGrowth);
      current.rotation.z=Math.sin(time*.0007)*.012;
      glints.rotation.y=time*.000015;glints.visible=!!forest;
      ring.material.emissiveIntensity=forest?.fresh&&forest.mode==='rest'?.6:.25;
    }
  };
}

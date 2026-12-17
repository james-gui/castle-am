// Night shift. A practical miniature set, with one seekable rig per shot.
// Distances are in stage units, +Z faces the audience, Y=0 is the tabletop.
import * as T from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { awsDisclosure } from './figures.js';

const { PI, sin, cos, exp, max, min, abs } = Math;
const TAU = 2*PI;
const ink = '#161932', navy = '#233256', steel = '#586888', white = '#f3f5ff';
const orange = '#ff8125', gold = '#ffbc43', ice = '#72edff';
const sides = [-1,1];
const clamp = x => max(0,min(1,x));
const ease = x => x*x*(3-2*x);
const ramp = (u,a,b) => ease(clamp((u-a)/(b-a)));
const beat = (u,a,b,c,d) => ramp(u,a,b)-ramp(u,c,d);
const color = s => new T.Color(s);

function paint(w,h,fn) {
  const canvas = document.createElement('canvas');
  canvas.width=w; canvas.height=h;
  fn(canvas.getContext('2d'),w,h);
  const tex = new T.CanvasTexture(canvas);
  tex.colorSpace = T.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

function stage(scene, style, camera) {
  const world = new T.Scene();
  const textures = [], geo = new Map(), materials = new Map(), updates = [];
  const {id, topic, symbol, variant=0, changePct} = scene;
  const up = (scene.delta ?? changePct ?? 0) >= 0;
  const trend = scene.delta===0 ? white : up ? '#40f3b1' : '#ff526d';
  const accent = style.palette?.[0] || gold;
  const motion = style.motion;
  const sign = variant%2 ? -1 : 1;
  const pop = (u,delay=0,span=.25) => {
    let x = clamp((u-delay)/span);
    if (motion==='smooth') return 1-(1-x)**3;
    if (motion==='snap') x=min(1, x*1.6);
    return 1-(1-x)**3 * cos(6*x);
  };
  let seed = 15123;
  function random() {
    seed = Math.imul(seed,1664525)+1013904223|0;
    return (seed>>>0)/4294967296;
  }
  function place(parent,obj,x,y,z) {
    parent.add(obj);
    obj.position.set(x,y,z);
    return obj;
  }
  const group = (p,x=0,y=0,z=0) => place(p,new T.Group(),x,y,z);
  function shape(key,fn) {
    if (!geo.has(key)) geo.set(key,fn());
    return geo.get(key);
  }
  function mat(c) {
    if (c.isMaterial) return c;
    if (!materials.has(c)) materials.set(c,new T.MeshPhongMaterial({
      color:c, specular:0x191926, shininess:27,
    }));
    return materials.get(c);
  }
  function make(opts, C=T.MeshBasicMaterial) {
    const m = new C(opts);
    materials.set(m,m);
    return m;
  }
  function glow(c) {
    const key = '+'+c;
    if(!materials.has(key)) materials.set(key,new T.MeshBasicMaterial({color:c}));
    return materials.get(key);
  }
  function tex(...args) {
    const t = paint(...args);
    textures.push(t);
    return t;
  }
  function mesh(p,g,c,x,y,z) {
    const obj = place(p,new T.Mesh(g,mat(c)),x,y,z);
    obj.castShadow = obj.receiveShadow = !obj.material.isMeshBasicMaterial;
    return obj;
  }
  function box(p,c,x,y,z,w,h,d,r=.035) {
    if(!r) {
      const o=mesh(p,shape('cube',()=>new T.BoxGeometry()),c,x,y,z);
      o.scale.set(w,h,d);
      return o;
    }
    return mesh(p,shape([w,h,d,r].join(),()=>new RoundedBoxGeometry(w,h,d,r>.13?2:1,r)),c,x,y,z);
  }
  function ball(p,c,x,y,z,w,h=w,d=w) {
    const o=mesh(p,shape('sphere',()=>new T.SphereGeometry(1,20,12)),c,x,y,z);
    o.scale.set(w,h,d);
    return o;
  }
  function disk(p,c,x,y,z,r,h,front=false) {
    const o=mesh(p,shape('cyl',()=>new T.CylinderGeometry(1,1,1,40)),c,x,y,z);
    o.scale.set(r,h,r);
    if(front) o.rotation.x=PI/2;
    return o;
  }
  function ring(p,c,x,y,z,r,t,flat=false) {
    const o=mesh(p,shape('ring'+[r,t],()=>new T.TorusGeometry(r,t,8,48)),c,x,y,z);
    if(flat) o.rotation.x=PI/2;
    return o;
  }
  function panel(p,c,x,y,z,w,h) {
    const o=mesh(p,shape('plane',()=>new T.PlaneGeometry()),c,x,y,z);
    o.scale.set(w,h,1);
    return o;
  }
  function line(p,c,a,b,r=.025) {
    const A=new T.Vector3(...a), B=new T.Vector3(...b);
    const o=disk(p,c,...A.lerp(B,.5).toArray(),r,2*A.distanceTo(B));
    o.quaternion.setFromUnitVectors(new T.Vector3(0,1,0),B.sub(A).normalize());
    return o;
  }
  const haze = tex(128,128,ctx=>{
    const g=ctx.createRadialGradient(64,64,0,64,64,64);
    g.addColorStop(0,'white'); g.addColorStop(.35,'#ffffff75'); g.addColorStop(1,'#ffffff00');
    ctx.fillStyle=g; ctx.fillRect(0,0,128,128);
  });
  function bloom(p,c,x,y,z,size,opacity=.5) {
    const m=make({map:haze,color:c,transparent:true,opacity,depthWrite:false,blending:T.AdditiveBlending},T.SpriteMaterial);
    const spr = place(p,new T.Sprite(m),x,y,z);
    spr.scale.setScalar(size);
    return spr;
  }
  function shade(p,x,y,z,w,d,opacity=.69) {
    const m=make({map:haze,color:'#04051c',transparent:true,opacity,depthWrite:false});
    const o=panel(p,m,x,y+.005,z,w,d);
    o.rotation.x=-PI/2;
    return o;
  }
  function lamp(p,c,x,y,z,strength,range=5) {
    return place(p,new T.PointLight(c,strength,range),x,y,z);
  }
  function stamp(p,label,x,y,z,w,h,bg=ink,fg=white) {
    const map=tex(512,160,(ctx,W,H)=>{
      if(bg){ ctx.fillStyle=bg; ctx.fillRect(0,0,W,H); }
      ctx.fillStyle=fg; ctx.font='900 120px Arial'; ctx.textAlign='center';
      ctx.fillText(label,W/2,122,W*.89);
    });
    return panel(p,make({map,transparent:!bg}),x,y,z,w,h);
  }
  function castle(p,c,x,y,z,s) {
    const o=group(p,x,y,z);
    o.scale.setScalar(s);
    box(o,c,0,-.07,0,1,.62,.06,.025);
    for(const i of [-1,0,1]) box(o,c,.37*i,.28,0,.26,.3,.06,.02);
  }
  // Target width at the subject plane stays constant across output resolutions.
  function dolly(x,y,z,width,yaw,pitch) {
    const d=width/(2*camera.aspect*Math.tan(camera.fov*PI/360));
    camera.position.set(x+d*sin(yaw)*cos(pitch),y+d*sin(pitch),z+d*cos(yaw)*cos(pitch));
    camera.lookAt(x,y,z);
  }
  function lens(y,z,width,a=0,pitch=.18,swing=.18) {
    updates.push((u,t)=>{
      const v=ramp(u,-.14,1.14);
      const zoom=scene.camera==='pull'?v-.5:.5-v;
      const slide=scene.camera==='slide' ? sign*.4*(v-.5) : 0;
      const pan=swing*(scene.camera==='orbit'?1.7:1);
      dolly(slide,y+.045*sin(3*u),z,width*(1+zoom*.165+.055*(1-variant)),
        a+sign*pan*(2*v-1), pitch+.048*cos(PI*u));
    });
  }
  const key=place(world,new T.DirectionalLight('#ffdebe',3.19),-4,7,5);
  key.castShadow=true;
  Object.assign(key.shadow.camera,{left:-4,right:4,bottom:-4,top:4,near:.5,far:20});
  key.shadow.mapSize.set(1024,1024);
  key.shadow.normalBias=.016;
  key.shadow.bias=-.00022;
  key.shadow.radius=3;
  place(world,new T.DirectionalLight('#77c8ff',5.3),4,4,-4);
  world.add(new T.HemisphereLight('#d8e5ff','#a17eae',1.17));
  world.background=color('#172344');
  world.fog=new T.FogExp2('#202e5c',.048);

  // Distant skyline on a wraparound cyclorama. Defocus only the far towers.
  function city(sunset=false) {
    const sky=tex(3072,1024,(ctx,W,H)=>{
      const gr=ctx.createLinearGradient(0,80,0,680);
      gr.addColorStop(0,'#101535'); gr.addColorStop(.48,'#344d97');
      gr.addColorStop(.7,sunset?'#fa9479':'#726fca'); gr.addColorStop(.91,'#243e73');
      ctx.fillStyle=gr; ctx.fillRect(0,0,W,H);
      for(let i=0;i<760;i++) {
        ctx.fillStyle='#e9f7ff';ctx.globalAlpha=random()*.8;
        ctx.beginPath();ctx.arc(random()*W,random()*470,random()*2,0,TAU);ctx.fill();
      }
      for(let l=0;l<3;l++) {
        const depth=l===0?'#494b81':l===1?'#272f61':'#131d42';
        for(let x=-10;x<W;) {
          const w=35+Math.floor(random()*70), y=Math.floor(326+random()*160+73*l);
          ctx.globalAlpha=1;
          ctx.fillStyle=depth;
          ctx.fillRect(x,y,w,H-y);
          ctx.fillRect(x+10,y-9,w/3,10);
          if(random()>.46) {
            ctx.fillRect(x+15,y-49,2,40);
            ctx.fillStyle='#ff6275';ctx.fillRect(x+14,y-51,4,4);
          }
          ctx.fillStyle='#070d2b55';ctx.fillRect(x+.72*w,y,.28*w,H-y);
          ctx.fillStyle=random()>.55?'#8beaff':'#ffc889';
          if(random()>.73) ctx.fillRect(x,y,w,3);
          for(let j=y+8;j<H;j+=13) for(let i=x+4;i<=x+w-8;i+=10) {
            if(random()>.39) continue;
            ctx.globalAlpha=.23+.72*random();
            ctx.fillRect(i,j,6,6);
          }
          x+=w+2;
        }
      }
      ctx.globalAlpha=1; ctx.filter='blur(2px)'; ctx.drawImage(ctx.canvas,0,0);
    });
    sky.wrapS=T.RepeatWrapping; sky.repeat.x=2;
    mesh(world,shape('sky',()=>new T.CylinderGeometry(18,18,38,56,1,true)),
      make({map:sky,side:T.BackSide,fog:false}),0,2,0);
    for(let i=-4;i<=4;i++) {
      const x=i*3.5+1.82;
      box(world,ink,x,2,-3.5,.13,18,.26);
      box(world,navy,x,2,-3.35,.06,18,.03);
    }
    for(const y of [.46,5.8]) box(world,navy,0,y,-3.5,35,.13,.29);
    box(world,navy,0,-1,-3.5,32,2.86,.3);
    box(world,glow(ice),0,.4,-3.3,32,.035,.08);
  }
  function table() {
    box(world,'#263353',0,-.115,0,15,.23,5.6,.08);
    box(world,ink,0,-1,0,15,1.66,5.42);
    box(world,glow(accent),0,-.26,2.72,15,.025,.02);
    for(const x of sides) {
      box(world,navy,x*2.89,2.5,-2.1,.2,10,.4);
      box(world,glow('#9deaff'),x*2.89,2.5,-1.89,.057,8,.05);
      bloom(world,'#648dff',x*2.89,2.1,-1.85,2.5,.45);
    }
  }


  function presenter(vehicle) {
    const skin='#ffb27f', hair='#241831', fringe='#392337', jacket='#364b9b';
    const host=vehicle ? group(vehicle,.082,.788,.377) : group(world,0,0,-.47);
    if(vehicle) {
      host.rotation.y=-PI/2;
      host.scale.setScalar(.305);
    }
    const torso=group(host);
    box(torso,jacket,0,.41,0,1.37,1.48,.78,.21);
    box(torso,orange,0,.68,.329,.77,.97,.19,.08);
    box(torso,'#e16328',0,1.04,-.12,1.43,.58,.99,.24);
    for(const i of sides) {
      box(torso,jacket,i*.485,.48,.32,.37,1.08,.23,.09).rotation.z=-i*.11;
      box(torso,gold,i*.32,1.03,.28,.62,.28,.43,.13).rotation.z=i*.32;
      line(torso,white,[i*.18,.92,.52],[i*.19,.56,.52],.02);
      disk(torso,ink,i*.19,.54,.52,.025,.08);
    }
    const neck=group(torso,0,1.17,0);
    const head=group(neck,0,.69,0);
    box(head,skin,0,0,0,1.57,1.46,1.33,.305);
    box(head,hair,0,.46,-.25,1.68,.91,1.17,.27);
    box(head,hair,0,.7,.12,1.77,.67,1.34,.27).rotation.z=.055;
    // Swept, stepped locks have independent silhouettes from both camera angles.
    for(const [x,y,z,w,h,d,a] of [
      [-.67,.43,.42,.36,.47,.48,-.33],[-.38,.71,.55,.74,.4,.56,.45],
      [-.04,.75,.59,.85,.39,.57,.44],[.36,.83,.56,.7,.44,.55,.59],
      [.61,.6,.44,.41,.59,.57,.43],[.18,1,.01,.6,.34,.57,.49],
    ]) box(head,fringe,x,y,z,w,h,d,.126).rotation.z=a;
    box(head,'#754059',-.22,.83,.865,.26,.045,.03).rotation.z=.44;
    box(head,'#754059',-.02,.93,.865,.077,.045,.03).rotation.z=.44;

    const eyes=[],arms=[];
    for(const i of sides) {
      box(head,hair,i*.731,.22,.23,.18,.58,.58,.086);
      // Over-ear cans and headband.
      box(head,ink,i*.86,.32,-.13,.1,1.12,.22,.04).rotation.z=i*.072;
      disk(head,ink,i*.813,-.066,-.05,.375,.22).rotation.z=PI/2;
      disk(head,orange,i*.93,-.066,-.05,.331,.19).rotation.z=PI/2;
      disk(head,gold,i*1.027,-.066,-.05,.24,.027).rotation.z=PI/2;
      disk(head,ink,i*1.05,-.066,-.05,.124,.026).rotation.z=PI/2;
      disk(head,glow(accent),i*1.07,-.066,-.05,.079,.026).rotation.z=PI/2;
      const eye=group(head,i*.318,-.057,.663);
      ball(eye,'#201626',0,0,0,.093,.147,.035);
      ball(eye,glow(white),-.028,.052,.033,.026,.032,.012);
      const brow=box(head,hair,i*.336,.196,.672,.267,.079,.062,.039);
      ball(head,'#fa876f',i*.46,-.234,.663,.108,.044,.009);
      eyes.push({i,eye,brow});

      // Shoulders rotate into a bent elbow, hand and thumb local to forearm.
      const shoulder=group(torso,i*.649,.898,0);
      box(shoulder,jacket,0,-.302,0,.452,.85,.52,.16);
      const elbow=group(shoulder,0,-.693,0);
      box(elbow,jacket,0,0,.246,.449,.432,.794,.147);
      box(elbow,orange,0,0,.6,.424,.395,.134,.06);
      box(elbow,skin,0,0,.836,.394,.35,.427,.116);
      box(elbow,skin,-i*.19,.09,.806,.146,.193,.266,.071);
      arms.push({i,shoulder,elbow});
    }
    line(head,ink,[.92,-.145,.12],[.72,-.427,.569],.032);
    line(head,ink,[.72,-.427,.569],[.399,-.442,.789],.031);
    box(head,ink,.405,-.438,.791,.239,.141,.158,.065);

    const mouth=group(head,0,-.343,.667);
    const smile = group(mouth);
    const arc=new T.Shape();
    arc.moveTo(-.2,.035);arc.quadraticCurveTo(0,-.005,.2,.035);
    arc.bezierCurveTo(.156,-.157,-.152,-.191,-.2,.035);
    mesh(smile,shape('mouth',()=>new T.ShapeGeometry(arc)),glow('#491931'),0,0,0);
    ball(smile,glow('#f16a69'),0,-.082,.005,.09,.027,.003);
    box(smile,glow('#fff4e6'),0,-.003,.005,.277,.034,.007,.003);
    const talk=ball(mouth,glow('#401c2a'),0,-.012,.003,.079,.103,.011);
    const frown=group(mouth);
    for(const i of sides) box(frown,hair,i*.069,0,.002,.16,.036,.022,.013).rotation.z=-i*.26;
    const closing=id==='outro', counting=id==='recap'||id==='news';
    const screenLight=vehicle ? lamp(vehicle,white,-.46,1.436,.714,1.03,1.2) : lamp(world,ice,0,1.19,.88,1.37,3.4);
    updates.push((u,t)=>{
      const greet=vehicle ? 0 : closing ? ramp(u,.13,.49) : counting ? ramp(u,.6,.85) : beat(u,.41,.64,.885,1.09);
      const look=1-greet;
      const excited=up||Boolean(vehicle);
      const react=vehicle?0:beat(u,.15,.31,.43,.65);
      const wave = excited&&!counting?greet:0;
      const nod=beat(u,.61,.69,.72,.83);
      torso.position.y=.021*sin(4*t)-.053*look+.058*react;
      torso.rotation.y=-.079*look+.081*sin(5*u);
      neck.rotation.order='YXZ';
      neck.rotation.set((vehicle?.021:.267)*look+.116*nod-.064*react+.025*cos(t*6),
        (vehicle?.386+.327*sin(u*PI):counting?-.355*cos(PI*u):-.111)*look+.058*sin(5*t),.094*greet+.038*sin(4*t));
      head.position.y=.686+.024*sin(5*t);
      const blink=max(id==='intro' ? beat(u,.096,.115,.119,.142) : beat(u,.23,.25,.254,.28),beat(u,.77,.79,.8,.82));
      eyes.forEach(({i,eye,brow})=>{
        const wink=closing&&i===1&&excited?beat(u,.63,.68,.76,.825):0;
        eye.scale.y=(1-.91*max(wink,blink))*(1+.12*react);
        eye.position.y=-.037-.048*look;
        eye.position.x=i*.318-.027*look;
        brow.rotation.z=i*(.14-.36*react-.39*(!excited));
        brow.position.y=.2+.071*react+.043*sin(6*t+i*.68)-wink*.078;
      });
      const speaking=sin(t*16)>.48 && u<.83;
      talk.visible=(!excited && speaking)||react>.9;
      smile.visible=excited&&!talk.visible;
      frown.visible=!excited&&!talk.visible;
      smile.scale.y=.69+greet*.49+.166*sin(13*t);
      arms.forEach(({i,shoulder,elbow})=>{
        const hello=i===1?wave:0;
        const type=vehicle?-.46:.08*sin(18*t+i*1.6)*look;
        shoulder.rotation.set(-.15-type,-i*.08,i*(.34+hello*(1.55+.131*sin(10*t))));
        elbow.rotation.order='XYZ';
        elbow.rotation.set(type+.138+1.166*hello,-i*.41+(1.41+.28*cos(10*t))*hello,0);
      });
      if(!vehicle) screenLight.intensity=.75+look*.69+react*.41;
    });
  }
  function workstation() {
    const laptop=group(world,-.155,.09,1.13);
    laptop.rotation.y=-.119;
    shade(laptop,0,-.09,-.45,2.99,1.83);
    box(laptop,'#7781a0',0,-.04,-.497,1.92,.082,1.11);
    const lid=group(laptop);
    box(lid,'#495779',0,.57,0,1.944,1.157,.092,.045);
    box(lid,'#2b3656',0,.57,-.04,1.848,1.071,.031);
    castle(lid,glow(accent),0,.59,.061,.363);
    box(lid,'#495779',0,.508,.079,.082,.123,.052);
    bloom(lid,accent,0,.58,.14,.79,.25);
    updates.push((u)=>{
      const open=id==='outro'?1-ramp(u,.18,.48):pop(u,-.064,.383);
      lid.rotation.x=-PI*.49+open*1.746;
    });
    const cup=group(world,1.447,0,.82);
    shade(cup,0,0,0,1.04,.73);
    disk(cup,orange,0,.267,0,.252,.525);
    disk(cup,'#703332',0,.533,0,.228,.009);
    ring(cup,gold,0,.527,0,.24,.019,true);
    ring(cup,orange,.26,.26,0,.15,.048);
    for(let i=0;i<3;i++) {
      const vapor=bloom(cup,white,0,.6,0,.28,.155);
      updates.push((u,t)=>{
        const life=(t*.7+i/3)%1;
        vapor.position.set(.074*sin(life*7+i),.53+.73*life,0);
        vapor.material.opacity=.119*sin(PI*life);
        vapor.scale.set(.191,.53,1);
      });
    }
    const plant=group(world,-1.644,0,.421);
    disk(plant,'#e4dcdd',0,.207,0,.271,.416);
    disk(plant,ink,0,.421,0,.246,.015);
    shade(plant,0,0,0,1,.76);
    for(let j=0;j<9;j++) {
      const leaf=group(plant,0,.4,0);
      leaf.rotation.order='YXZ';
      leaf.rotation.set(.26+j*.098,j*2.39,0);
      ball(leaf,j%2?'#15b39b':'#3fd889',0,.27,0,.111,.349,.068);
    }
  }


  function pad(hue, radius=1.64) {
    shade(world,0,0,0,radius*3,radius*3);
    disk(world,ink,0,.08,0,radius,.15);
    disk(world,glow(hue),0,.17,0,radius-.04,.043);
    disk(world,navy,0,.22,0,radius,.09);
    ring(world,glow(hue),0,.27,0,radius*.81,.014,true);
    for(const i of sides) bloom(world,hue,radius*.76*i,.24,.67,1.69,.27);
    lamp(world,hue,-.5,1,.88,1.88,3.4);
  }
  function warehouse() {
    const wall=group(world,0,.18,-2.49);
    for(let j=-2;j<5;j++) {
      const y=j*1.74;
      box(wall,navy,0,y,0,23,.131,1.14);
      box(wall,glow('#6fa7d6'),0,y,.577,20,.033,.018);
      for(let k=-7;k<=7;k++) {
        const x=k*1.69;
        if(!j) box(wall,steel,x+.84,2,0,.096,14,1.176);
        if(random()<.21) continue;
        const height=.7+.8*random();
        box(wall,random()<.5?'#645577':'#47577f',x,y+.075+height/2,0,1.494,height,.903);
        box(wall,navy,x,y+.075+height/2,0,.26,height,.935,0);
        box(wall,steel,x-.48,y+.46,.456,.31,.25,.01,0);
      }
    }
    for(const i of sides) {
      box(world,ink,0,-.19,i*1.011,15,.36,.149);
      box(world,glow(gold),0,-.12,i*1.09,15,.046,.016);
      box(world,steel,0,4.51,i*.571,18,.3,.14);
      box(world,glow(white),0,4.366,i*.57,18,.04,.084);
    }
    box(world,ink,0,-1,0,15,1.63,2.01);
    for(let j=-16;j<=16;j++) {
      const roll=disk(world,'#7588ae',.292*j,-.148,0,.142,1.957,true);
      const cap=disk(world,navy,j*.292,-.18,1.088,.088,.041,true);
      const mark=box(world,steel,0,0,1.113,.078,.067,.005,.004);
      updates.push(u=>{
        roll.rotation.y=26*u;
        mark.position.set(cap.position.x+.031*cos(26*u),-.18-.031*sin(26*u),1.113);
        mark.rotation.z=-26*u;
      });
    }
    function parcel(p) {
      box(p,'#dd904a',0,.689,0,1.67,1.366,1.433,.052);
      box(p,'#28213a',0,.695,0,.311,1.389,1.446,.011);
      for(const z of sides) {
        box(p,'#ffce8a',z*.493,1.377,0,.095,.015,1.402,.004);
      }
      stamp(p,symbol,-.04,.791,.73,1.332,.42);
      box(p,white,-.476,.24,.728,.451,.245,.014,.006);
      for(let k=0;k<15;k++) {
        box(p,ink,-.657+.025*k,.246,.741,random()*.015+.007,.173,.007,0);
      }
      for(const x of [.471,.634]) {
        for(const i of sides) box(p,ink,x+i*.032,.332,.73,.114,.044,.012,0).rotation.z=-i*.81;
        box(p,ink,x,.25,.73,.042,.164,.012,0);
      }
      const side=group(p,.837,.731,0);
      side.rotation.y=PI/2;
      stamp(side,symbol,0,0,0,.942,.282);
    }
    const pack=group(world), claw=group(world);
    parcel(pack);
    const next=group(world); parcel(next);
    const last=group(world); parcel(last);
    const contact=shade(world,0,0,0,2.76,2.31);
    box(claw,orange,0,.234,0,2.236,.371,.837,.088);
    box(claw,navy,0,1.899,0,.498,3.3,.474,.065);
    box(claw,steel,0,.467,0,.792,.18,.62);
    for(let j=-4;j<=4;j++) box(claw,ink,.226*j,.234,.42,.102,.297,.018,.009).rotation.z=-.41;
    const beacon=glow('#77fbf2');
    for(const i of sides) {
      const finger=group(claw,i*1,0,0);
      box(finger,steel,0,-.431,0,.188,1.132,.486,.061);
      box(finger,ink,-i*.092,-.743,0,.159,.426,.38);
      disk(finger,navy,0,.01,.292,.134,.12,true);
      disk(finger,beacon,0,.01,.365,.079,.035,true);
      updates.push(u=>{finger.rotation.z=i*.398*ramp(u,.39,.54);});
    }
    lamp(world,orange,2,1,2,3.39,4);
    lamp(world,ice,-2,2.7,-.68,5,5);
    updates.push(u=>{
      const x=-1.26*(1-ramp(u,-.11,.31));
      const y=.797*(1-ramp(u,.174,.4));
      const shift=3.684*ramp(u,.51,1.25);
      pack.position.set(x+shift,y,0);
      next.position.set(shift-3.295,0,0);
      last.position.set(2.674+shift,0,0);
      contact.position.x=x+shift; contact.material.opacity=.76-.74*y;
      claw.position.set(x-1.442*ramp(u,.679,1),1.38+y+1.656*ramp(u,.51,.837),0);
    });
    lens(1.016,0,4.227,.28,.212,.186);
  }

  function datacenter(profit) {
    table();
    const blue=glow(ice);
    for(const i of sides) {
      for(let j=0;j<5;j++) {
        const rack=group(world,i*(2.753+.205*j),0,-j*1.89);
        rack.rotation.y=-i*.914;
        box(rack,navy,0,2,0,1.742,7,1.143);
        box(rack,ink,0,2,.571,1.53,6.889,.117);
        box(rack,blue,-i*.837,2,.589,.024,6.944,.028,0);
        for(let k=0;k<11;k++) {
          box(rack,'#344878',0,.468*k,.629,1.425,.374,.055);
          box(rack,ink,-.172,.468*k,.661,.88,.123,.038,0);
          box(rack,(k+j)%3?blue:glow(gold),.524,.468*k,.66,.157,.043,.017,0);
        }
      }
      bloom(world,ice,i*1.697,1.137,-.54,2.214,.418);
    }
    for(let i=0;i<6;i++) box(world,blue,0,4.484,-i*1.5,6,.057,.12);
    pad(ice);
    if(profit) {
      // Match-cut on the same cloud, now dispensing coins onto the podium.
      for(let j=-1;j<=1;j++) {
        const count=10-abs(j)*3;
        for(let k=0;k<count;k++) {
          const token=coin(world,j*.785,0,.41,.361);
          updates.push(u=>{
            const p=clamp((u-.046*k-.101*abs(j)-.043*j)/.316);
            const y=.343+k*.132;
            token.visible=p>0;
            token.scale.setScalar(.001+.361*ramp(p,0,.22));
            token.position.y=y+(1.918-y)*(1-p*p);
            token.rotation.z=.262*(1-p)*cos(k);
          });
        }
      }
      lamp(world,gold,-.899,.976,1.481,2.4,3.2);
    }
    if(!profit) for(let i=0;i<3;i++) {
      const module=group(world,0,.457+.336*i,0);
      box(module,'#4f699c',0,0,0,1.924,.297,1.369,.073);
      box(module,ink,0,0,.702,1.764,.199,.056);
      for(let j=-6;j<=1;j++) box(module,steel,.094*j-.197,0,.738,.047,.106,.018,.006);
      for(let j=0;j<3;j++) {
        const led=disk(module,j===2?glow(gold):blue,.39+.167*j,0,.742,.047,.021,true);
        updates.push((u,t)=>{led.visible=cos(t*8+i+j*3)>-.62;});
      }
      updates.push(u=>{module.position.z=(1-pop(u,i*.063,.286))*.725;});
    }
    const cloud=group(world);
    // A scalloped silhouette with a softly bevelled lip.
    const outline=new T.Shape();
    outline.moveTo(-.89,-.431);
    outline.bezierCurveTo(-1.576,-.426,-1.531,.582,-.901,.53);
    outline.bezierCurveTo(-.782,1.363,.463,1.306,.593,.58);
    outline.bezierCurveTo(1.515,.749,1.644,-.436,.857,-.431);
    outline.closePath();
    mesh(cloud,shape('cloud',()=>new T.ExtrudeGeometry(outline,
      {depth:.347,bevelSize:.077,bevelThickness:.104,bevelSegments:4,curveSegments:12})),
      '#c6f0ff',0,0,-.174);
    stamp(cloud,symbol,0,.124,.284,1.481,.484,null,'#1254af');
    bloom(cloud,ice,0,.177,-.452,4.724,.712);
    if(!profit) for(let j=-2;j<=2;j++) {
      const stream=box(world,j%2?blue:glow('#afc8ff'),j*.327,1.1,0,.054,.23,.054,.024);
      updates.push((u,t)=>{
        const v=(t*1.662+(j+2)*.284)%1;
        stream.position.y=1.157+v*.783;
        stream.scale.y=.3+sin(PI*v);
      });
    }
    updates.push((u,t)=>{
      cloud.position.y=(profit?2.309:2.261)+.105*sin(3*t);
      cloud.rotation.y=profit?.213*cos(PI*u):.268*sin(4*u);
      cloud.scale.setScalar(profit?.823:.586+.37*pop(u,.053,.444));
    });
    if(profit) lens(1.402,.513,4.307,.254,.244,.102);
    else lens(1.487,0,4.647,-.115,.166,.23);
  }


  function device() {
    const social=topic==='social', laptop=topic==='software';
    city(); table(); pad('#726bff');
    const gadget=group(world);
    const w=laptop?3:1.58, h=laptop?1.91:2.866;
    const backdrop=social?'#2262ed':laptop?'#2f66b3':'#9564ff';
    box(gadget,'#b5c5f1',0,0,0,w,h,.194,.094);
    box(gadget,ink,0,0,.062,w-.051,h-.054,.121,.06);
    box(gadget,glow(backdrop),0,0,.119,w-.149,h-.178,.043,.021);
    if(laptop) {
      box(gadget,steel,0,-h/2,.581,w,.13,1.361,.064);
      box(gadget,navy,0,-h/2+.064,.53,w-.282,.049,.781);
      box(gadget,navy,0,-h/2+.064,1.061,.748,.022,.266);
    } else {
      box(gadget,ink,0,h/2-.164,.145,.446,.105,.037);
      box(gadget,white,-.801,.515,0,.035,.277,.09);
      box(gadget,white,-.801,.116,0,.035,.277,.09);
    }
    stamp(gadget,symbol,0,h/2-.433,.149,1.145,.359,null);
    if(social) {
      box(gadget,glow('#bfe9ff'),0,.035,.163,1.276,1.176,.037);
      const buddy=group(gadget,0,.152,.195);
      box(buddy,'#9b4b38',0,0,0,.697,.656,.467,.158);
      box(buddy,gold,0,-.482,-.013,1.002,.378,.416,.146);
      for(let j=0;j<7;j++) {
        const a=PI*j/6;
        ball(buddy,'#30203d',.347*cos(a),.079+.224*sin(a),.022,.14,.17,.172);
      }
      for(const i of sides) ball(buddy,ink,i*.147,-.011,.232,.046,.07,.022);
      box(buddy,white,0,-.148,.232,.154,.047,.022);
      box(gadget,glow(white),-.143,-.786,.144,.914,.067,.031);
      box(gadget,glow('#8fcdff'),-.264,-.953,.144,.692,.067,.031);
      updates.push((u,t)=>{buddy.rotation.z=.157*cos(t*4);});
    } else {
      for(let j=0;j<(laptop?2:4);j++) for(let i=-1;i<=1;i++) {
        const x=i*(laptop?.815:.421), y=(laptop?.172:.498)-j*.445;
        const icon=box(gadget,[white,ice,orange,'#fe497c'][(j+i+1)%4],x,y,.18,laptop?.728:.335,.334,.105,.05);
        updates.push(u=>{icon.scale.setScalar(.001+pop(u,(i+j+1)*.069,.351));});
      }
    }
    const outline=new T.Shape();
    outline.moveTo(0,-.42);
    outline.bezierCurveTo(-1.08,.368,-.276,.824,0,.339);
    outline.bezierCurveTo(.276,.824,1.08,.368,0,-.42);
    for(let j=0;j<7;j++) {
      const item=group(world);
      if(laptop) {
        // Files moving up from the workstation.
        box(item,white,0,0,0,.76,1.043,.153,.073);
        for(let k=0;k<4;k++) box(item,k===0?'#4979ea':navy,-.021,.296-k*.183,.082,.5,.073,.015,.006);
      } else if(j%3===1) {
        box(item,'#10c7b1',0,0,0,1.217,.827,.338,.139);
        box(item,'#10c7b1',-.229,-.331,0,.386,.386,.209).rotation.z=PI/4;
        for(let i=-1;i<=1;i++) ball(item,white,i*.276,0,.177,.082);
      } else if(j%3===2) {
        ball(item,gold,0,0,0,.49);
        for(const i of sides) ball(item,ink,i*.169,.077,.451,.058,.113,.04);
        ball(item,ink,0,-.127,.465,.157,.091,.022);
      } else {
        mesh(item,shape('heart',()=>new T.ExtrudeGeometry(outline,{depth:.156,bevelSize:.056,
          bevelThickness:.068,bevelSegments:3,curveSegments:10})),'#ff285c',0,0,0);
      }
      updates.push((u,t)=>{
        const v=(.823*u+j/7)%1;
        item.position.set((j%2?1:-1)*((laptop?1.629:1.189)+.179*sin(5*v+j)),.19+3.594*v,.411+.35*cos(j+t));
        item.rotation.set(.179*sin(7*v),.434*sin(9*v+j),.215*cos(8*v+j));
        item.scale.setScalar(.001+(laptop?.491:.623)*sin(PI*v));
      });
    }
    updates.push((u,t)=>{
      gadget.position.y=(laptop?1.421:1.957)+.081*cos(t*3);
      gadget.rotation.y=.466*cos(4*u);
      gadget.rotation.z=.065*sin(5*u+1);
    });
    lens(1.578,0,4.26,.078,.071,.149);
  }

  function silicon() {
    const neon='#aafb49', pcb='#166b59';
    const core=group(world);
    const tracing=glow(neon);
    box(core,'#124c48',0,-.123,0,28,.238,21,.064);
    for(let j=0;j<4;j++) {
      const bank=group(core);
      bank.rotation.y=j*PI/2;
      for(let i=-5;i<=5;i++) {
        const x=.198*i;
        const z=1.336+abs(i)*.214;
        const route=i%4===0 ? tracing : '#4f9483';
        line(bank,route,[x,0,1],[x,0,z],.02);
        line(bank,route,[x,0,z],[x*2.3,0,z+.85],.02);
        line(bank,route,[x*2.3,0,z+.85],[x*2.3,0,9],.02);
        box(bank,'#d3ae5d',x,.171,1.389,.094,.145,.228,.016);
        const signal=box(bank,tracing,x*2.3,.012,4,.055,.035,.315,0);
        updates.push((u,t)=>{signal.position.z=z+.891+((t*2.7+abs(i)*.4)%4);});
      }
      for(let k=-1;k<=1;k++) {
        box(bank,ink,k*1.121,.218,4.021,.687,.415,1.243,.059);
        for(let l=0;l<6;l++) box(bank,steel,k*1.121,.428,3.584+l*.174,.656,.111,.055,.011);
        disk(bank,steel,k*.514+2.924,.223,1.92,.18,.446);
        disk(bank,navy,k*.514+2.924,.448,1.92,.129,.014);
      }
    }
    shade(core,0,.001,0,5,5);
    box(core,steel,0,.084,0,2.787,.167,2.787,.064);
    box(core,tracing,0,.243,0,2.614,.121,2.614,.034);
    box(core,ink,0,.314,0,2.411,.126,2.411);
    const chip=group(core);
    box(chip,pcb,0,.07,0,2.284,.143,2.284);
    box(chip,ink,0,.19,0,1.976,.139,1.976,.061);
    box(chip,'#343549',0,.269,0,1.683,.029,1.683,.01);
    for(const i of sides) {
      box(chip,tracing,0,.292,i*.485,1.359,.012,.025,0);
      for(const j of sides) disk(chip,gold,i*.929,.266,j*.929,.064,.032);
      bloom(chip,neon,i*.981,.471,.68,1.21,.35);
    }
    stamp(chip,symbol,0,.303,0,1.471,.474,null,neon).rotation.x=-PI/2;
    lamp(world,neon,1.404,1,1.09,3.16,4);
    updates.push(u=>{
      const land=ramp(u,.223,.491);
      chip.position.y=.376+1.17*(1-land)+.125*beat(u,.491,.534,.548,.608);
      chip.rotation.y=-.264*(1-pop(u,.041,.41));
      core.rotation.y=-.22+.476*u;
    });
    lens(.479,.331,4.61,-.147,.807,.179);
  }


  function electric() {
    // The wheel travel and the lane marks use the same road distance.
    city(true);
    box(world,'#2a3346',0,-.17,1,34,.34,12);
    const car=group(world);
    const wheelRadius=.417;
    const lacquer='#fb2344', glass=make({color:'#51bbef',transparent:true,opacity:.122,depthWrite:false});
    shade(car,0,0,0,5.412,2.834,.93);
    box(car,ink,0,.41,0,3.58,.255,1.749,.105);
    box(car,lacquer,0,.693,0,3.784,.641,1.837,.235);
    // Open cabin with swept windscreen and a working miniature of our driver.
    box(car,ink,.394,.991,.287,.185,.877,.651,.088).rotation.z=-.119;
    box(car,ink,.394,.991,-.417,.185,.877,.651,.088).rotation.z=-.119;
    box(car,navy,-.693,.922,0,.439,.359,1.597,.144);
    presenter(car);
    ring(car,ink,-.322,1.096,.273,.193,.032).rotation.y=-PI/2;
    box(car,lacquer,.244,1.749,0,1.773,.151,1.632,.073);
    box(car,glass,-.937,1.352,0,.011,1.064,1.561,.005).rotation.z=-.727;
    box(car,glass,.142,1.344,.787,1.049,.672,.018,.007);
    box(car,lacquer,-1.411,.937,0,.827,.242,1.657,.104).rotation.z=.097;
    box(car,ink,-1.898,.591,0,.081,.158,1.203);
    const plate=group(car,-1.946,.572,0); plate.rotation.y=-PI/2;
    stamp(plate,symbol,0,0,0,.583,.162,white,ink);
    for(const i of sides) {
      line(car,lacquer,[-1.293,.972,.787*i],[-.581,1.752,.787*i],.061);
      line(car,lacquer,[1.533,.935,.787*i],[.984,1.755,.787*i],.123);
      box(car,lacquer,.616,1.341,i*.798,.101,.775,.062).rotation.z=.06;
      box(car,ink,.121,.999,i*.823,1.819,.041,.053);
      box(car,navy,.12,.888,i*.926,.237,.044,.037);
      box(car,glow(white),-1.866,.819,i*.563,.067,.115,.423);
      bloom(car,ice,-1.896,.824,i*.59,1.388,.7);
      box(car,glow('#ff6566'),1.874,.771,i*.55,.044,.144,.496);
      box(car,lacquer,-.776,1.091,i*.947,.246,.145,.286,.068);
      box(world,navy,0,.196,i*2.332,32,.379,.271);
      box(world,glow(ice),0,.371,i*2.327,32,.035,.285);
      for(const j of sides) {
        const wheel=group(car,1.229*j,wheelRadius,i*.916);
        disk(wheel,'#11152a',0,0,0,wheelRadius,.245,true);
        disk(wheel,steel,0,0,i*.131,.283,.026,true);
        disk(wheel,ink,0,0,i*.149,.239,.026,true);
        for(let k=0;k<5;k++){
          const a=k*TAU/5;
          box(wheel,white,.131*cos(a),.131*sin(a),i*.167,.228,.077,.027).rotation.z=a;
        }
        disk(wheel,steel,0,0,i*.182,.088,.025,true);
        updates.push((u,t)=>{wheel.rotation.z=(t*6.816)/wheelRadius;});
      }
    }
    for(let j=0;j<9;j++) {
      const markers=group(world);
      for(const i of sides) box(markers,white,0,.004,i*1.521,1.461,.01,.089,0);
      if(j%3===0) {
        box(markers,steel,0,2.45,-2.427,.078,4.897,.087);
        box(markers,glow(white),0,4.859,-1.761,.111,.093,1.421);
        bloom(markers,ice,0,4.836,-1.229,1.283);
      }
      updates.push((u,t)=>{markers.position.x=-12+((t*6.816+j*2.774)%24.966);});
    }
    updates.push((u,t)=>{
      car.position.set(.229-.473*u,.012*cos(t*11),.061*cos(t*3));
      car.rotation.z=.009*sin(t*11);
    });
    lens(.766,0,5.317,-.538,.165,.13);
  }
  function coin(p,x,y,z,r=.31) {
    const root=group(p,x,y,z);
    root.scale.setScalar(r);
    disk(root,'#f69b1d',0,0,0,1,.314);
    disk(root,'#ffe268',0,.162,0,.948,.033);
    ring(root,gold,0,.178,0,.844,.061,true);
    return root;
  }
  function vault() {
    city(); table();
    box(world,steel,0,1.331,0,2.766,2.648,1.652,.149);
    box(world,navy,0,1.331,.846,2.558,2.409,.129,.064);
    box(world,ink,0,1.331,.921,2.104,2.053,.065);
    shade(world,0,0,0,4.716,3.28);
    const hinge=group(world,-1.171,1.331,1.034);
    box(hinge,'#41577e',1.17,0,0,2.31,2.216,.172,.083);
    const wheel=group(hinge,1.17,0,.274);
    disk(wheel,ink,0,0,-.14,.777,.056,true);
    ring(wheel,gold,0,0,0,.69,.068);
    for(let i=0;i<3;i++) box(wheel,orange,0,0,0,.121,1.376,.087).rotation.z=PI*i/3;
    disk(wheel,gold,0,0,.078,.282,.147,true);
    for(const s of sides) disk(hinge,steel,-.025,.691*s,0,.086,.43);
    stamp(hinge,symbol,1.169,.94,.092,.948,.286);
    const chest=group(world,0,.388,.99);
    box(chest,steel,0,-.089,0,2.043,.148,.787,.046);
    const coins=group(chest);
    for(let j=-1;j<=1;j++) for(let k=0;k<10-abs(j)*3;k++) {
      coin(coins,j*.615,k*.118+.049,0,.302);
    }
    const light=lamp(world,gold,.241,1.06,1.47,4.339,3.918);
    const shine=bloom(chest,gold,0,.568,.251,2.132,.436);
    updates.push(u=>{
      const shown=ramp(u,.252,.618);
      wheel.rotation.z=-TAU*pop(u,0,.344);
      hinge.rotation.y=-1.774*shown;
      chest.position.z=.968+.703*ramp(u,.551,.92);
      coins.scale.setScalar(.001+pop(u,.403,.391));
      light.intensity=4.361*shown;
      shine.material.opacity=.286*shown;
    });
    lens(1.037,.839,4.627,.216,.186,.189);
  }
  function report() {
    city(); table(); presenter();
    const ledger=group(world,0,.095,.962);
    ledger.scale.set(1,.869,1);
    shade(ledger,0,-.095,0,3.028,1.041);
    box(ledger,orange,0,.466,0,1.921,1.152,.111,.055);
    box(ledger,orange,-.566,1.073,0,.761,.173,.114,.052);
    const papers=group(ledger,0,.092,.125);
    for(let i=0;i<3;i++) {
      const page=box(papers,i===2?white:'#a9bcd8',.01*i,.449,.033*i,1.793,1.084,.044,.02);
      page.rotation.z=(i-2)*.091;
    }
    stamp(papers,symbol,-.336,.664,.097,.898,.263);
    for(let j=0;j<3;j++) box(papers,navy,-.339,.411-.134*j,.093,.885,.038,.012,.005);
    box(papers,'#5482e4',.541,.526,.091,.506,.546,.039,.018);
    castle(papers,white,.541,.536,.128,.286);
    box(ledger,orange,0,.155,.248,1.931,.418,.096);
    updates.push((u,t)=>{
      papers.position.y=.003+.303*pop(u,.103,.487);
      ledger.rotation.y=.34*sin(5*u);
      ledger.rotation.z=.069*cos(3*t);
      ledger.rotation.x=-.191;
    });
    lens(1.317,.483,4.323,.157,.106,.163);
  }

  function balance() {
    const tray=group(world,0,.04,.962);
    const parts=scene.parts?.length?scene.parts:[{symbol,change:scene.delta||0}];
    const step=min(.76,3.321/parts.length);
    const largest=max(...parts.map(p=>abs(p.change)))||1;
    shade(tray,0,-.04,0,4.097,1.617);
    box(tray,ink,0,.087,0,3.493,.237,.859,.056);
    for(const [j,part] of parts.entries()) {
      const x=step*(j-(parts.length-1)/2);
      const tint=part.change===0?white:part.change>0?'#66ffd0':'#ff7585';
      const height=abs(part.change)/largest;
      const radius=step*.447;
      const count=Math.ceil(height/(.364*radius));
      box(tray,glow(tint),x,.191,.413,step*.824,.027,.039,.012);
      stamp(tray,part.symbol,x,.082,.438,step*.894,.152,null,tint);
      for(let k=0;k<count;k++) {
        const token=coin(tray,x,0,0,radius);
        const target=.206+(k+.5)*height/count;
        updates.push(u=>{
          const v=ramp(u,j*.082+k*.031,.209+j*.082+k*.031);
          token.position.y=target+.451*(1-v);
          token.rotation.z=.617*(1-v)*cos(j*4);
          token.scale.set(.001+radius*v,.001+height*v/(.36*count),.001+radius*v);
        });
      }
    }
    for(const i of sides) bloom(tray,trend,i*1.248,.112,.509,1.075,.284);
  }

  if(id==='intro' || id==='outro' || id==='recap') {
    city(id==='outro'); table(); presenter();
    if(id==='recap') balance(); else workstation();
    if(id==='recap') lens(1.275,.51,4.916,-.073,.161,.131);
    else if(id==='outro') lens(1.361,.281,4.213,-.081,.109,.16);
    else lens(1.31,.269,4.284,.06,.134,.196);
  } else if(id==='news' && (scene.title==='Position size'||scene.title==='Quarterly filing')) report();
  else if(topic==='retail'||(symbol==='AMZN' && id!=='news')) warehouse();
  else if(topic==='cloud') datacenter(awsDisclosure(scene)&&scene.title==='Operating profit');
  else if(topic==='chips') silicon();
  else if(topic==='cars') electric();
  else if(topic==='earnings'||topic==='finance') vault();
  else device();

  return {
    world,
    pose(t,globalTime) {
      const u=clamp(t/(scene.duration||4));
      for(const update of updates) update(u,t,globalTime);
    },
    dispose() {
      for(const collection of [geo,materials,textures]) {
        for(const item of collection.values()) item.dispose();
      }
      key.shadow.dispose();
    }
  };
}

export function createLayer(width,height) {
  const renderer=new T.WebGLRenderer({antialias:true,alpha:false,preserveDrawingBuffer:true});
  renderer.setSize(width,height,false);
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=T.PCFSoftShadowMap;
  const camera=new T.PerspectiveCamera(48,width/height,.09,46);
  let active, loaded;
  return {
    draw(scene,style,t,globalTime) {
      const hash=[scene.id,scene.symbol,scene.topic,scene.delta,scene.changePct,
        scene.duration,scene.title,awsDisclosure(scene),JSON.stringify(scene.parts),scene.camera,scene.variant,style.motion,style.palette].join('|');
      if(hash!==loaded) {
        active?.dispose();
        active=stage(scene,style,camera);
        loaded=hash;
      }
      active.pose(t,globalTime);
      renderer.render(active.world,camera);
      return renderer.domElement;
    },
    dispose() {
      active?.dispose();
      renderer.dispose();
    }
  };
}

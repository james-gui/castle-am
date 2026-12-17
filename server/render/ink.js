// Night desk. The staging and all the artwork use a 720 × 1280 drawing board.
const ink = '#090c20', fur = '#20243e', light = '#454a78', paper = '#fff2cf',
  gold = '#ffbd57', coral = '#ff6b68', aqua = '#79f8f2', tau = Math.PI*2
const {sin,cos,abs,min,max,PI} = Math
const clamp = x => max(0,min(1,x))
const ease = x => (x=clamp(x), x*x*(3-2*x))
const step = (a,b,t) => ease((t-a)/(b-a))
const span = (a,b,c,d,t) => step(a,b,t)-step(c,d,t)
function randomSource(seed) {
  return () => ((seed = Math.imul(1664525,seed) + 1013904223 >>> 0)/4294967296)
}

export function createLayer(width,height) {
  function surface(w,h) {
    const el = document.createElement('canvas')
    el.width=w; el.height=h
    return el
  }
  const board = surface(width,height)
  const ctx = board.getContext('2d',{alpha:false})
  let c=ctx, t, time, u, scene, style, accent, positive, color
  const paths = new Map()
  function shape(d,fill,stroke,strokeWidth=5) {
    let p=paths.get(d)
    if(!p) {
      p=new Path2D(d)
      if(paths.size<500) paths.set(d,p)
    }
    if(fill){c.fillStyle=fill; c.fill(p)}
    if(stroke){c.strokeStyle=stroke; c.lineWidth=strokeWidth; c.stroke(p)}
    return p
  }
  const line = (d,col,w=4) => shape(d,null,col,w)
  function paint(fill,stroke,w) {
    if(fill){c.fillStyle=fill; c.fill()}
    if(stroke){c.strokeStyle=stroke; c.lineWidth=w; c.stroke()}
  }
  function oval(x,y,rx,ry,col,border,w=5) {
    c.beginPath(); c.ellipse(x,y,rx,ry,0,0,tau); paint(col,border,w)
  }
  function rect(x,y,w,h,fill,r=0,border,bw=5) {
    if(!r&&!border){c.fillStyle=fill; c.fillRect(x,y,w,h); return}
    c.beginPath(); c.roundRect(x,y,w,h,r); paint(fill,border,bw)
  }
  function group(x=0,y=0,r=0,sx=1,sy=sx) {
    c.save(); c.translate(x,y)
    if(r)c.rotate(r)
    if(sx!==1||sy!==1)c.scale(sx,sy)
  }
  const end = () => c.restore()
  function stops(g,colors) {
    colors.forEach((v,i)=>g.addColorStop(i/(colors.length-1),v))
    return g
  }
  const grad = (y,h,...colors)=>stops(c.createLinearGradient(0,y,0,y+h),colors)
  function glow(x,y,r,col) {
    const g=c.createRadialGradient(x,y,0,x,y,r)
    g.addColorStop(0,col);g.addColorStop(1,col.slice(0,7)+'00')
    rect(x-r,y-r,2*r,2*r,g)
  }
  function star(x,y,size,col=paper,rot=0) {
    if(size<=0)return
    group(x,y,rot,size/20)
    shape('M0 -25 Q1 -2 17 0 Q1 2 0 25 Q-1 2 -17 0 Q-1 -2 0 -25Z',col)
    end()
  }
  function pop(a,b) {
    const p=clamp((u-a)/(b-a))
    if(style.motion==='smooth')return ease(p)
    if(style.motion==='snap')return 1-(1-p)**5
    return 1-(1-p)**3*cos(p*6.5)
  }
  // Cache the painted skyline and the screen-print texture independently.
  const skyline = surface(960,1500)
  const noise = surface(320,320)
  const dots = surface(10,10)
  function paintCity() {
    const rng=randomSource(99)
    c=skyline.getContext('2d')
    c.translate(120,110)
    rect(-120,-110,960,1500,grad(-60,960,'#090e24','#29385e','#ae6b89','#f4a169'))
    glow(518,372,270,'#ffcf9877')
    oval(518,372,69,69,'#ffe9bd')
    for(let i=0; i<19; ++i) {
      const x=rng()*1000-150, y=100+rng()*360
      shape('M'+x+' '+y+' l240 -8 l-25 6 l110 1 l-115 5Z','#b7c3ed26')
    }
    for(let layer=0;layer<3;++layer) {
      let x=-124
      while(x<850) {
        const w=43+rng()*80+layer*14
        const y=385+layer*126+rng()*200
        const base=['#53476b','#272d50','#141b35'][layer]
        rect(x,y,w,1200-y,base)
        rect(x,y+3,w*.21,1200-y,'#080d212e')
        if(rng()>.48) {
          rect(x+12,y-13,w*.56,14,base)
          rect(x+22,y-60,2,61,base)
          oval(x+23,y-60,3,3,'#ff7d8b')
        }
        for(let j=1;j<w/13-1;j++)for(let k=0; k<22; k++) {
          if(rng()<.47) continue
          const wx=x+j*13,wy=y+14+k*21
          const col=rng()>.38?'#fed691':'#8bbfee'
          c.globalAlpha=.12+rng()*.72
          rect(wx,wy,7,11,col)
          if(rng()>.75)glow(wx+4,wy+5,15,col+'90')
        }
        c.globalAlpha=1
        x+=w-2
      }
    }
    rect(-120,-110,960,1500,grad(280,740,'#06132926','#221a530a','#070e2ae6'))
    c=noise.getContext('2d')
    const im=c.createImageData(320,320)
    for(let i=0;i<im.data.length;i+=4) {
      im.data[i]=im.data[i+1]=im.data[i+2]=rng()>.52?255:0
      im.data[i+3]=rng()*31
    }
    c.putImageData(im,0,0)
    c=dots.getContext('2d')
    oval(2,2,1.7,1.7,ink);oval(7,7,1.7,1.7,ink)
    c=ctx
  }
  paintCity()
  const grain=ctx.createPattern(noise,'repeat'), print=ctx.createPattern(dots,'repeat')
  const rainRandom=randomSource(133)
  const drops=Array.from({length:105},()=>[rainRandom()*1200,rainRandom()*1250, .3+rainRandom()*.7])
  function city(dx,inside=true) {
    c.drawImage(skyline,-120+dx*.4,-110)
    group(dx*.7,0)
    for(const [x,y,z] of drops) {
      const yy=(y+time*780*z)%1260-150
      const xx=x-85-yy*.24
      c.fillStyle=z>.7?'#d4edff45':'#e8edff25'
      c.beginPath(); c.moveTo(xx,yy); c.lineTo(xx+1.4,yy); c.lineTo(xx-z*11,yy+z*47); c.fill()
    }
    end()
    if(!inside)return
    group(dx,0)
    for(const x of [-5,184,665]) {
      rect(x,0,25,960,ink);rect(x+19,0,4,960,'#3f4762')
    }
    for(const y of [286,765]) {
      rect(-120,y,960,23,ink);rect(-120,y,960,4,'#495073')
    }
    for(let i=0;i<8;i++) {
      rect(-120,i*41-38,960,31,'#10152a')
      rect(-120,i*41-8,960,2,'#394062')
    }
    rect(605,0,2,388,ink);oval(606,389,6,11,ink)
    shape('M-120 0H30Q87 282 28 702L105 998H-120Z','#2f2340',ink,7)
    shape('M-8 0Q57 500 1 711L31 939H-122V0Z','#16142d')
    rect(-120,859,960,76,ink);rect(-120,859,960,6,'#59516d')
    end()
  }
  function shade(dx) {
    group(83+dx,328,.025*sin(time*2))
    rect(-6,-405,12,343,ink)
    rect(-27,-95,54,53,'#314566',12,ink)
    shape('M-55 -66Q-107 -49 -131 25Q-135 40 -123 40H120Q135 40 129 24Q104 -55 54 -66Z','#203453',ink,7)
    shape('M-109 21Q-84 -46 -48 -55H-17Q-59 -44 -78 21Z','#446185')
    shape('M53 -65Q77 -35 83 20H115Q96 -42 53 -65Z','#142037')
    oval(0,35,131,16,gold,ink,7)
    oval(0,38,47,27,paper)
    shape('M-115 39 L-388 648 H432L115 39Z',grad(38,610,'#ffc16445','#ffc16400'))
    glow(0,36,180,'#ffaf4f98')
    end()
  }
  // The analyst is rigged around the bridge of the spectacles.
  function ear(side,angle) {
    group(side*124,-104,angle*side,side,1)
    shape('M-83 -6 Q-39 -90 48 -137 Q63 -144 64 -120 Q75 -42 59 46Z',fur,ink,9)
    shape('M-48 -7 Q-11 -70 45 -106 L39 12Z','#a05169',ink,5)
    shape('M-23 -26 Q6 -72 44 -95 L36 -72 Q5 -60 -23 -26Z','#ffac83')
    shape('M4 -20L28 -46L26 -29L46 -47L35 -1Z',light)
    shape('M-47 -54Q-10 -101 49 -132L30 -111Q-5 -91 -47 -54Z',side<0?gold:aqua)
    end()
  }
  function glasses(side,lookX,lookY,blink,shock,joy,worry,reflection) {
    group(side*86,0,0,side,1)
    oval(0,3,80,80,'#171c34',ink,12)
    oval(0,0,77,77,grad(-73,151,'#284159','#1e253e','#2e354e'))
    group(-3,1,0,1,max(.02,(1-blink)*(1-joy)))
    oval(0,0,48+shock*3,51+shock*7,paper,ink,5)
    oval(0,3,42,47,'#ffca65')
    const x=side*lookX-5,y=lookY
    oval(x,y,26-9*shock,36-9*shock,ink)
    oval(x-8*side,y-15,9,10,'#fff9e9'); oval(x+7*side,y+10,3,4,paper)
    end()
    if(blink>.5||joy>.5) {
      c.beginPath(); c.moveTo(-44,5);c.quadraticCurveTo(0,13-53*joy,41,4)
      paint(null,paper,8)
    }
    group()
    oval(0,0,75,75,null);c.clip()
    group(0,0,0,side,1)
    shape('M-105 5L-18 -94H19L-98 38Z M-103 55L28 -94H37L-97 60Z','#c7f7ff35')
    if(reflection>0) {
      c.globalAlpha=reflection
      trace(-117,-10,255,74,positive,4)
    }
    end()
    end()
    oval(0,0,78,78,null,'#b66c48',7)
    line('M-78 0 A78 78 0 0 1 78 0',paper,6)
    line('M-72 30 A78 78 0 0 0 70 34',gold,5)
    line('M-40 59Q-10 78 18 68',aqua,3)
    group(2,-91-14*shock-6*sin(5*t+side),.36*worry-.12*side*shock)
    shape('M-36 1Q-21 -20 14 -15Q29 -13 37 -5Q38 0 28 -2Q-7 -9 -29 6Q-44 13 -36 1Z',paper,ink,4)
    end()
    end()
  }
  function face(x,y,scale,rot,{gazeX=0,gazeY=0,wake=1,surprise=0,happy=0,worry=0,glint=0}) {
    const blink=max(1-wake,span(.206,.222,.231,.251,u),span(.689,.701,.712,.731,u))
    group(x,y,rot,scale*(1+.024*surprise),scale)
    const twitch = span(.35,.4,.41,.49,u)
    for(const side of [-1,1])ear(side,.13*(1-wake)+.23*worry-.08*surprise+(side<0?.17*twitch:0))
    const head='M-183 -70Q-155 -143 -65 -153L-82 -174Q-48 -172 -14 -157L-26 -182Q7 -179 30 -158Q139 -156 182 -74L193 -5L220 19L203 19L228 46L202 45Q190 125 62 150Q-23 171 -117 134Q-180 110 -200 52L-222 55L-207 31L-227 33L-193 -4Z'
    shape(head,fur,ink,9)
    shape('M-185 -71Q-117 -165 28 -150Q99 -147 147 -103Q36 -131 -5 -100Q-150 -135 -183 19Z',light)
    shape('M-59 -146L-77 -168L-9 -150L-21 -176L28 -155L53 -138Z',light)
    shape('M-178 -79Q-157 -120 -94 -138Q-141 -117 -170 -64L-189 5Z',gold)
    shape('M0 -156L-5 -169L27 -153L11 -145Z',paper)
    shape('M186 -57Q164 -118 103 -134Q150 -107 177 -51L181 -12L215 17L191 13L221 43L197 41Q172 107 104 123Q192 113 204 47L224 45L198 21L216 19L190 -8Z',aqua)
    shape('M-192 36Q-168 108 -52 111Q114 124 192 61Q160 134 38 153Q-154 166 -192 36Z','#13182e')
    shape('M-162 81Q-50 139 115 104Q57 150 -40 142Q-124 134 -162 81Z',print)
    for(const s of [-1,1]){
      group(0,0,0,s,1)
      shape('M148 52Q209 31 249 45Q199 44 148 58Z M145 65Q201 59 238 79Q199 69 145 70Z',s===1?aqua:paper,ink,2)
      shape('M160 -26L195 -42V-27L161 -12Z',gold,ink,4)
      end()
    }
    line('M-27 -8Q-1 -31 26 -7',ink,15)
    line('M-27 -8Q-1 -31 26 -7',gold,7)
    for(const s of [-1,1]) glasses(s,gazeX+sin(time*2)*1.5,gazeY,blink,surprise,happy,worry,glint)
    group(gazeX*.24,47+gazeY*.33)
    shape('M-17 -6Q0 -12 17 -6Q20 -2 15 3L5 12Q0 17 -6 12L-16 2Q-20 -1 -17 -6Z','#ff8f86',ink,4)
    line('M-10 -3L-4 -4',paper,3)
    if(surprise>.22){
      oval(0,35,11+surprise*5,6+surprise*11,ink)
      oval(0,38+surprise*6,8,4,coral)
    } else if(worry>.5) {
      line('M-21 37Q-10 27 4 33L21 37',ink,10);line('M-21 37Q-10 27 4 33L21 37',paper,4)
    } else {
      line('M0 15V24Q-14 42 -30 25 M0 24Q15 42 30 25',ink,9)
      line('M0 16V24Q-14 42 -30 25 M0 24Q15 42 30 25',paper,3.5)
    }
    end()
    const twinkle=span(.25,.305,.325,.41,u)+span(.77,.8,.81,.88,u)
    star(-136,-55,twinkle*27,paper,.3)
    if(worry>.5) {
      group(163,-109+24*sin(t*3),-.24,worry)
      shape('M0 -30C-5 -20 -22 -4 -19 9C-14 33 18 29 19 8Q20 0 0 -30Z','#78c6f5',ink,4)
      line('M-5 -7Q-17 8 -7 13',paper,4)
      end()
    }
    if(surprise>.2){
      group(158,-174,-.25,surprise)
      shape('M-9 -26L-14 -101L14 -99L9 -26Z',gold,ink,6)
      oval(0,-5,10,10,gold,ink)
      end()
    }
    end()
  }
  function suit(x,y,scale) {
    group(x,y,0,scale)
    shape('M-248 710L-235 366L-207 201Q-204 170 -171 154L-90 117H90L174 151Q202 168 207 201L236 366L246 710Z',grad(100,233,'#4d58a1','#262a59'),ink,9)
    shape('M-235 365L-205 198Q-194 167 -168 157L-128 144Q-177 169 -184 212Z',gold)
    shape('M228 350L199 195Q193 169 161 156L122 143Q167 169 182 215Z',aqua)
    shape('M-90 127L-1 335L93 129Z','#d2d5e4',ink)
    shape('M-12 198L-29 290L1 338L30 290L12 198Z',coral,ink)
    shape('M-31 162H33L14 202H-13Z','#ff8469',ink)
    for(const s of [-1,1]){
      group(0,0,0,s,1)
      shape('M-109 128L-58 225L-9 157Z',paper,ink)
      shape('M-98 131L0 352L-143 227L-115 207L-149 195L-132 144Z','#6873c4',ink,6)
      shape('M-139 228L-111 211L-130 232L-31 322Z','#b9c8ff')
      end()
    }
    end()
  }
  function paw(x,y,s,angle,size=1,elbowX,elbowY) {
    // Bend the sleeve around the elbow as the hand changes elevation.
    if(elbowX!=null) {
      c.beginPath()
      c.moveTo(353+s*150,798)
      c.lineTo(elbowX,elbowY)
      c.lineTo(x,y)
      paint(null,ink,88*size)
      paint(null,'#494f8b',74*size)
      c.beginPath(); c.moveTo(elbowX,elbowY)
      c.lineTo(x,y)
      paint(null,'#6771b7',66*size)
    }
    group(x,y,angle,size*s,size)
    if(elbowX==null)shape('M-36 394Q-42 85 -43 44L37 36L52 394Z',light,ink,7)
    shape('M-49 35L45 31L48 65L-44 70Z',paper,ink,6)
    oval(29,49,5,5,gold,ink,3)
    shape('M-42 29C-74 13 -56 -27 -31 -25Q-19 -51 5 -37Q32 -43 43 -16Q65 -3 46 28Q11 58 -42 29Z',fur,ink,8)
    shape('M-51 -4Q-47 -23 -30 -22Q-20 -45 4 -33Q31 -39 39 -15Q23 -29 9 -21Q-13 -31 -25 -12Q-42 -14 -51 -4Z',s===1?aqua:gold)
    line('M-30 -20Q-37 -10 -29 2 M5 -31Q-4 -19 3 -5',ink,5)
    end()
  }
  function trace(x,y,w,h,up,sw=6) {
    group(x,y)
    const reveal=step(.045,.55,u)
    // Reflections are symbolic. Only the handset carries the quoted series.
    const quoted=(scene.id==='lead'||scene.id==='second')&&scene.history?.length>1
    const values=quoted?scene.history:(up?[0,2,1,6,5,8]:[8,5,6,1,2,0])
    const lo=min(...values),hi=max(...values)
    const points=values.map(v=>hi===lo?.5:(hi-v)/(hi-lo))
    const last=points.length-1
    c.beginPath()
    for(let i=0;i<=Math.ceil(last*reveal);i++){
      const p=min(last*reveal,i),j=Math.floor(p)
      const yy=points[j]+((points[j+1]??points[j])-points[j])*(p-j)
      c.lineTo(p*w/last,h*yy)
    }
    paint(null,ink,sw+5)
    paint(null,color,sw)
    end()
  }
  function cloudTop() {
    const puff='M-112 43C-198 44 -196 -71 -126 -74Q-115 -120 -58 -106C-20 -208 113 -165 111 -72C196 -70 193 45 113 43Z'
    group(0,-8+sin(4*t)*6)
    shape(puff,'#4074a2',ink,10)
    group(0,-16)
    shape(puff,grad(-142,192,paper,'#bcf3ff','#75c8f1'),ink,7)
    line('M-155 -30Q-153 -57 -121 -61 M-48 -102Q-7 -174 67 -127',paper,10)
    shape('M-137 16Q-118 32 -77 32H104Q147 31 154 9Q112 12 81 -3Q11 26 -40 2Q-82 23 -137 16Z','#659bda')
    end()
    end()
  }
  function cloud() {
    cloudTop()
    for(const s of [-1,1]){
      group(s*124,55+sin(t*3+s)*7,0,.81)
      for(let i=0;i<3;i++){
        group(0,54*i)
        rect(-58,-21,121,53,'#272e58',9,ink,6)
        rect(-59,-23,116,45,'#5968a1',8,ink,6)
        rect(-50,-14,98,28,'#172239',5)
        for(let k=0;k<4;k++)rect(-40+k*12,-7,6,14,k===(Math.floor(t*6+i)%4)?aqua:'#546392')
        oval(34,0,7,7,(Math.floor(t*4)+i)%2?gold:aqua)
        end()
      }
      end()
    }
    group(0,35+sin(t*6)*10,-.05+.04*sin(t*4))
    shape('M-7 -100H61L15 -14H62L-42 121L-19 22H-67Z',gold,ink,8)
    shape('M-3 -94H37L-22 3H-50Z',paper)
    shape('M-29 91L24 0H44Z','#ff8053')
    end()
  }
  function chip() {
    group(0,0,-.16+.12*sin(t*2))
    for(let i=0;i<4;i++){
      group(0,0,i*PI/2)
      for(let j=-3;j<=3;j++)rect(30*j-8,-158,16,55,gold,4,ink,4)
      end()
    }
    rect(-120,-108,240,242,'#2e485f',25,ink,8)
    rect(-120,-125,240,244,'#5ecca4',24,ink,8)
    rect(-108,-114,216,218,'#2a7577',17)
    rect(-92,-99,184,187,ink,14)
    rect(-80,-87,160,155,grad(-88,147,'#baff89','#56d199','#1f898a'),9,'#dafdaf',4)
    for(let i=-1;i<2;i++)for(let j=-1;j<2;j++) {
      rect(i*47-19,j*45-29,39,39,(Math.floor(t*6)+i+3*j+9)%9===0?paper:'#1c4256',6)
      rect(i*47-13,j*45-23,27,27,'#48afa0',3)
    }
    shape('M-79 -85H18L-79 17Z M-79 32L31 -85H45L-79 47Z','#ddffbe55')
    oval(-99,95,6,6,gold)
    star(77,-76,18+11*sin(6*t))
    end()
  }
  function social() {
    function bubble(x,y,rot,s,bg,icon,delay) {
      const scale=pop(delay,delay+.21)
      if(scale<.01) return
      group(x,y+sin(3*t+delay*27)*10,rot+.04*sin(3*t),scale*s)
      shape('M-50 59Q-97 54 -97 -5Q-97 -78 -4 -78Q96 -78 97 -8Q102 54 24 61Q-5 85 -50 86L-28 60Z',bg,ink,9)
      line('M-79 -23Q-70 -57 -26 -60',paper,6)
      if(icon==='heart'){
        group(0,-5,0,.93+.08*sin(8*t))
        shape('M0 -19C-40 -66 -92 -5 0 40C92 -8 37 -63 0 -19Z',paper,ink,5)
        end()
      }else if(icon==='chat'){
        for(let i=-1;i<=1;i++)oval(i*41,-4+sin(t*8-i*1.1)*10,12,12,ink)
      }else {
        oval(-23,-17,8,16,ink);oval(23,-17,8,16,ink)
        shape('M-40 8Q0 16 40 8Q0 74 -40 8Z',ink)
      }
      end()
    }
    bubble(-89,-51,-.2,.94,'#70e1de','chat',0)
    bubble(77,-37,.18,1.13,coral,'heart',.07)
    bubble(-14,77,-.04,.95,gold,'smile',.14)
  }
  function car() {
    group(0,0,-.08+.03*sin(t*3))
    for(let i=0;i<7;i++){
      const x=((i*117-t*485)%490+490)%490-350
      rect(x,131+i*9,74,4,'#c8e8fa77',2)
    }
    for(const x of [-106,115]){
      oval(x,72,44,44,ink);oval(x,72,31,31,'#637098')
      group(x,72,t*6)
      for(let i=0;i<5;i++){rect(-6,4,12,23,ink,4);c.rotate(tau/5)}
      oval(0,0,10,10,paper)
      end()
    }
    group(0,sin(t*12)*2)
    shape('M-185 -10L-136 -21Q-59 -148 78 -29L162 -9Q189 0 190 71L161 76C141 -2 71 1 66 75H-54C-61 5 -145 3 -155 75L-189 66Z',coral,ink,8)
    shape('M-112 -21Q-56 -99 58 -27Z','#35446d',ink,6)
    shape('M-88 -29L-64 -46L-29 -54L-46 -29Z M-28 -30L-11 -51L0 -47L-13 -30Z',aqua)
    line('M-49 -53L-48 -21M-31 0H-10',ink,6)
    shape('M148 -4L176 3L185 27L163 23Z',paper,ink,5)
    glow(181,13,95,'#ffbc5989')
    end()
    end()
    group(-15,-126,.22,.34)
    shape('M-10 -90H67L10 -10H67L-42 117L-14 24H-64Z',gold,ink,12)
    end()
  }
  function parcel() {
    group(0,16,-.08+.06*sin(3*t))
    shape('M-133 -61L-7 -110L132 -55V84L5 144L-133 84Z','#bf6c44',ink,8)
    shape('M-133 -61L-6 -3L-5 138L-133 84Z','#ffba5a',ink,7)
    shape('M-133 -61L-7 -110L132 -55L-6 1Z','#5a3450',ink,7)
    shape('M-80 -35L-44 -21V53L-82 31Z',paper)
    line('M33 60L52 24L72 43M52 24V89',paper,8)
    for(let side of [-1,1]){
      group(-5,0,-side*(.22+.19*sin(4*t)),side,1)
      shape('M0 0L137 -58L187 -7L54 57Z','#ffcf78',ink,7)
      end()
    }
    for(let i=0;i<3;i++)star((i-1)*78,-104+sin(5*t+i)*28,22+10*sin(i+4*t))
    end()
  }
  function software(mobile) {
    group(0,0, .09*sin(t*2))
    const w=mobile?94:163,h=mobile?159:112
    if(!mobile)shape('M-200 140L-160 88H160L200 140L180 154H-180Z','#a6b9e6',ink,8)
    rect(-w,-h,w*2,h*2,'#878bb1',23,ink,8)
    rect(10-w,10-h,w*2-20,h*2-20,grad(-h,2*h,'#1e3257','#3873a1'),17,ink,6)
    rect(-28,9-h,56,10,ink,5)
    const cols=mobile?2:4
    for(let x=0;x<cols;x++)for(let y=0;y<(mobile?3:2);y++){
      group((x-(cols-1)/2)*66,(y-(mobile?1:.5))*67,0,.88+sin(4*t-y-x)*.08)
      rect(-28,-28,56,56,[aqua,coral,gold,'#c9a6ff'][(x+2*y)%4],14,ink,5)
      oval(0,0,10,10,paper)
      end()
    }
    end()
  }
  function vault() {
    rect(-157,-140,312,293,'#373f63',27,ink,8)
    rect(-157,-149,312,275,'#717fb1',27,ink,8)
    oval(0,-12,106,106,'#253558',ink,7)
    oval(0,-12,85,85,'#424c7a',ink,5)
    group(0,-12,t*.3+pop(.21,.49)*2)
    for(let i=0;i<3;i++){
      rect(-11,-77,22,154,paper,11,ink,5)
      c.rotate(PI/3)
    }
    oval(0,0,27,27,gold,ink)
    end()
    for(let i=0;i<4;i++){
      const y=136-26*i-(1-pop(i*.07,.24+.07*i))*315
      oval(110,y,62,23,'#be7038',ink,6)
      oval(110,y-12,62,23,gold,ink,6)
      oval(110,y-13,43,12,'#ffd792')
    }
  }
  function subject(scale=1) {
    group(0,6*sin(t*2.9),0,scale)
    switch(scene.topic){
      case 'cloud': cloud();break
      case 'social': social();break
      case 'chips': chip();break
      case 'cars': car();break
      case 'mobile': software(true);break
      case 'software': software(false);break
      case 'retail': parcel();break
      default: vault()
    }
    end()
  }
  function ticker(x,y,size) {
    c.font='900 '+size+'px Arial, sans-serif'
    c.textAlign='center'
    c.textBaseline='middle'
    c.fillStyle=paper
    c.fillText(scene.symbol||'',x,y,266)
  }
  function alertRays(x,y,side) {
    const scale=.84+.16*sin(t*11)
    group(x,y,side*.36,side*scale,scale)
    shape('M12 -24L21 -81L40 -76Z M30 -8L84 -53L97 -33Z M39 12L104 0L100 19Z',gold,ink,5)
    end()
  }
  function phone(front) {
    rect(-179,-298,374,628,'#435078',55,ink,9)
    rect(-192,-312,375,632,'#111428',56,ink,9)
    rect(-183,-304,357,614,front?'#0b132a':'#36436a',48,'#96a2c7',3)
    rect(-199,-181,10,62,'#91aac0',4,ink,3)
    rect(-199,-105,10,62,'#91aac0',4,ink,3)
    if(!front){
      rect(-158,-273,130,126,'#19213c',27,ink,7)
      for(const x of [-121,-66]){
        oval(x,-234,22,22,ink,'#7385a8',4)
        oval(x-5,-241,7,7,'#c3deff')
      }
      oval(-117,-178,13,13,paper)
      shape('M-18 -304L174 -112V-192L61 -304Z','#6378a9')
      return
    }
    group()
    rect(-168,-288,326,580,fur,35); c.clip()
    rect(-168,-288,326,580,grad(-288,580,'#182645','#304468','#141a33'))
    for(let i=-6;i<7;i++)rect(i*31,-283,2,590,'#91c5e610')
    for(let i=-10;i<10;i++)rect(-170,i*31+(t*15)%31,340,2,'#91c5e610')
    rect(-169,-290,330,132,'#0e182d')
    rect(-169,-162,330,4,color)
    rect(-59,-283,106,21,ink,16)
    ticker(-5,-203,54)
    glow(-8,-8,195,accent+'66')
    group(-5,-18)
    subject(.57+.12*pop(.07,.4))
    end()
    rect(-153,119,294,111,'#0a132cc4',18)
    for(let i=0;i<10;i++)rect(i*27-133,132,1.5,83,'#81b1d026')
    trace(-128,138,244,77,positive,8)
    rect(-60,267,110,8,paper,6)
    group(-485+step(.32,.81,u)*940,0,.42)
    rect(-42,-490,70,980,'#dcffff17');rect(40,-490,17,980,'#dcffff22')
    end()
    end()
  }
  function mug(x,y,s=1,r=0) {
    group(x,y,r,s)
    for(let i=0;i<3;i++){
      const f=(time*.56+i/3)%1
      group(i*26-25+10*sin(f*7),-60-125*f,.1*sin(5*t),.5+f*.9)
      c.globalAlpha=.48*sin(f*PI)
      shape('M0 26C-29 0 32 -13 0 -52C44 -15 -15 10 0 26Z','#f5ebe5')
      end()
    }
    oval(68,6,37,36,null,ink,26)
    oval(68,6,37,36,null,gold,13)
    shape('M-71 -43L-62 45Q-56 72 -1 72Q53 72 60 47L70 -43Z','#de713e',ink,7)
    shape('M-65 -38L-56 41Q-43 69 15 63L30 -41Z',gold)
    oval(0,-42,71,19,paper,ink,6)
    oval(0,-41,57,11,'#461f2b')
    oval(-9,25,20,12,'#482b37')
    for(let i=-1;i<=1;i++)oval(-9+i*18,3+abs(i)*6,6,8,'#482b37')
    end()
  }
  function desk() {
    shape('M-150 869H840L900 1330H-150Z',grad(867,407,'#7d4a4e','#331e31',ink),ink,9)
    line('M-130 882H850','#ed976a',5)
    shape('M-140 884L-9 884L365 918L363 949L-163 931Z','#ff9c4750')
    for(const y of [945,1048,1200])rect(-100,y,950,5,'#1e1429a0')
    oval(342,919,252,42,'#1e142969')
    group(357,915,-.01,1,.6)
    rect(-181,-29,370,134,ink,16)
    rect(-183,-46,370,124,'#677099',16,ink,7)
    for(let i=0;i<11;i++)for(let j=0;j<3;j++)rect(-166+i*31,-31+j*34,25,28,'#252c46',4,ink,3)
    end()
    group(-47,825,-.13)
    rect(-97,-183,280,387,'#1c253c',24,ink,9)
    rect(151,-165,11,353,'#4d6982',7)
    rect(170,-156,5,341,aqua)
    glow(166,32,170,'#51e3ff35')
    end()
  }
  function atDesk(outro) {
    const awake=outro ? 1 : pop(.07,.25)
    const lift=outro ? span(.09,.38,.54,.81,u) : pop(.24,.54)
    const shock=outro ? 0 : span(.09,.16,.36,.52,u)
    const sip=outro?span(.29,.39,.52,.64,u):0
    const relaxed=outro?step(.73,.86,u):0
    const peek=outro?0:step(.71,.87,u)
    const x=358+sin(time*2)*4+(outro?18*lift:0)
    const y=583+sin(time*3)*5+(1-awake)*56-9*shock+14*relaxed
    suit(352,578+sin(time*3)*5,1.04)
    face(x,y,1.025,(1-awake)*-.19+.03*sin(time*2)+.08*lift-.12*relaxed,{
      gazeX:outro?10*lift-11*relaxed:-13*shock+4*lift-15*peek, gazeY:outro?7*lift:4*shock+12*lift-15*peek,
      wake:awake,surprise:shock,happy:max(sip,relaxed),worry:(!outro&&!positive)?lift:0,glint:.17*lift
    })
    desk()
    if(!outro){
      mug(584,856,.93)
      const vibrate=(1-lift)*sin(47*t)
      group(338+vibrate*9+24*lift,970-lift*133+56*peek,.085*vibrate-.045*lift,.49)
      glow(0,-230,352,accent+'55')
      phone(false)
      if(lift<.6)for(const s of [-1,1])alertRays(s*195,-251,s)
      end()
      for(const s of [-1,1])paw(359+s*(86+(1-lift)*21),894-61*lift+33*peek,s,-s*(1.2-.42*lift+.26*peek),.94,352+s*151,908)
    } else {
      paw(262,883+sin(5*t)*4,-1,1.22,.97,178,904)
      oval(548,910,100,14,'#140b21a9')
      const mx=542-lift*156,my=834-lift*140,r=.26*lift+.06*sip
      mug(mx,my,1.06,r)
      paw(mx+95*cos(r)-17*sin(r),my+95*sin(r)+17*cos(r),1,1.12-1.43*lift,.94,542,901)
      for(let i=0;i<3;i++)star(118+231*i,469-i*36,relaxed*(19+10*sin(5*t+i)))
    }
  }
  function closePhone(side) {
    const lift=pop(0,.29)
    const tap=span(.33,.46,.53,.68,u)
    if(side) {
      suit(177,577,1.25)
      face(164,555,1.07,.13+.055*sin(t*3),{
        gazeX:14,gazeY:5,surprise:span(.16,.28,.41,.59,u),happy:positive?step(.68,.88,u):0,
        worry:positive?0:step(.36,.59,u),glint:.36*tap
      })
    }
    const x=side ? 483+(1-lift)*205 : 355+15*sin(t*1.7)
    const y=side ? 646+(1-lift)*363 : 636+(1-lift)*171
    group(x,y+6*sin(t*2.5),(side?.126:-.067)+.034*sin(t*2)+.15*(1-lift),side?.87:1.01)
    glow(0,0,430,accent+'4a')
    shape('M-194 179Q-311 221 -280 374L-233 697H-21L-40 213Z',fur,ink,10)
    phone(true)
    for(let i=0;i<3;i++){
      group(-195,32+i*58,.2-i*.16)
      rect(-46,-32,99,62,fur,32,ink,7)
      line('M-32 -12Q-24 -29 27 -21',light,6)
      end()
    }
    group(243-91*tap,295-109*tap,-.56+.12*tap)
    shape('M-61 600L-85 146Q-88 52 -69 -35C-64 -112 16 -120 16 -37L11 14Q68 9 77 86L113 603Z',fur,ink,9)
    shape('M-70 37Q-69 -87 -32 -87Q-3 -88 4 -61Q-34 -91 -50 -23Z',aqua)
    line('M11 15L9 51',ink,6)
    rect(-92,192,191,92,'#bbbfd4',12,ink,7)
    end()
    if(u>.425&&u<.61) {
      const f=step(.425,.61,u)
      group();c.globalAlpha=1-f
      oval(113,132,99*f,99*f,null,paper,6)
      end()
    }
    alertRays(-172,-203,-1)
    if(!side)alertRays(168,-203,1)
    end()
  }
  function profit() {
    // Two gold stacks in a field of three for the "nearly two thirds" cutaway.
    const rise=pop(0,.23)
    group(360,574)
    glow(-60,56,488,'#ffab467a')
    for(let i=0;i<23;i++) {
      const x=((i*397)%725)-360, y=((t*245+i*123)%1170)-610
      star(x,y,8+6*sin(t*3+i),gold,i)
    }
    for(let i=-1;i<=1;i++){
      const active=i<1
      group(i*165,192)
      oval(0,17,95,25,'#17143077')
      for(let j=0;j<6;j++){
        const start=.008+.09*j+.052*(i+1)
        const p=clamp((u-start)/.217)
        if(!p)continue
        const y=-j*24-(1-p*p)*(287-j*24)-10*span(start+.217,start+.24,start+.24,start+.27,u)
        group(0,y,.22*sin(5*p+i)*(1-p),.6+.4*p)
        oval(0,0,75,25,active?'#b55533':'#4f5779',ink,6)
        for(let k=-2;k<=2;k++)rect(k*24,3,6,12,active?'#ffbe59':'#adacc7')
        const depth=21+39*sin(p*PI)**2
        oval(0,-13,75,depth,active?gold:'#aabbd6',ink,6)
        oval(0,-13,53,depth*.7,active?'#ffe093':'#dbe2fa',active?'#b96333':'#616889',3)
        end()
      }
      if(active)star(-42,-157,step(.6,.74,u)*(18+12*sin(5*t+i)),paper)
      end()
    }
    group(0,-46+16*(1-rise),.022*sin(t*4),1.03+.13*rise)
    cloudTop()
    group(0,-36+sin(4*t)*6)
    for(const s of [-1,1]) {
      oval(s*60,-13,10,17*(1-.96*span(.32,.34,.35,.37,u)),ink)
      oval(s*88,0,15,6,'#f38989')
    }
    line('M-21 -10Q-1 16 21 -10',ink,7)
    end()
    end()
    end()
  }
  function headline() {
    if(scene.topic==='cloud'&&scene.title==='Operating profit') {
      profit()
    } else {
      const rise=pop(.01,.29)
      group(360,588)
      glow(0,0,567,accent+'79')
      const circuits = scene.topic==='chips'||scene.topic==='software'
      for(let i=0;i<20;i++){
        group(0,0,i*tau/20+(circuits?0:time*.035))
        if(circuits){
          line('M0 168V295L31 334V740',ink,12)
          line('M0 168V295L31 334V740',accent,5)
          oval(31,334+(t*117+i*77)%320,6,10,paper)
        }else{
          const l=(t*141+i*72)%408+204
          shape('M0 '+l+'l-18 404h55Z','#fff3ec27')
        }
        end()
      }
      group(0,139*(1-rise),(.23*(rise-1)+.03*sin(t*2)),1.17+.13*rise)
      glow(0,0,233,ink+'b3')
      subject()
      end()
      for(let i=0;i<9;i++) {
        const a=i*tau/9+t*.14
        star(cos(a)*269,sin(a)*252,12+13*sin(t*5+i*5),i%2?gold:paper,a)
      }
      end()
    }
    group(360,840+(1-pop(.01,.29))*153,-.032)
    rect(-190,-45,389,98,'#344569',18,ink,8)
    rect(-197,-53,390,94,ink,18,accent,5)
    ticker(-2,-1,59)
    for(const s of [-1,1])oval(s*166,-5,7,7,gold)
    end()
  }
  function recap() {
    const react=pop(.18,.45),enjoy=positive?span(.52,.6,.74,.86,u):0
    suit(352,551,1.76)
    face(352+12*sin(t),568+17*sin(3*t)-30*react,1.54+.11*react,.02-.085*react+.03*sin(t*3),{
      gazeX:-14+step(.09,.4,u)*28-step(.61,.74,u)*15,
      gazeY:7-13*react,glint:.82-.5*step(.43,.76,u),
      surprise:span(.16,.24,.38,.49,u),worry:positive?0:react,happy:enjoy
    })
    for(let i=0;i<2;i++){
      if(positive)star(69+548*i,409+i*340,react*(31+sin(7*t+i)*16),paper,.12)
      paw(123+i*480,998-react*161+16*sin(5*t+i),i===0?-1:1,i?-.22:.22,1.48)
    }
  }
  function draw(shot,look,seconds,globalTime) {
    scene=shot;style=look;t=seconds;time=globalTime??t;u=clamp(seconds/scene.duration)
    positive=(scene.delta??scene.changePct)>=0;color=positive?'#74ffbc':'#ff8278'
    accent=style.palette?.[0]||aqua
    c.setTransform(width/720,0,0,height/1280,0,0)
    c.lineJoin='round';c.lineCap='round'
    const drift = (scene.variant===1?-1:1)*(scene.camera==='slide'?(u-.5)*72:sin(PI*(u-.5))*22)
    const zoom=1.02+(scene.camera==='pull'?1-u:u)*.083
    c.fillStyle=ink;c.fillRect(0,0,720,1280)
    city(drift,scene.id!=='news')
    group(360-drift*.37,588,scene.camera==='orbit'?.036*sin(u*PI*1.5):0,zoom)
    c.translate(-360,-588)
    if(scene.id==='intro'||scene.id==='outro')shade(drift*.55)
    switch(scene.id) {
      case 'intro':atDesk(false);break
      case 'outro':atDesk(true);break
      case 'lead':closePhone(false);break
      case 'second':closePhone(true);break
      case 'recap':recap();break
      default:headline()
    }
    end()
    rect(0,0,720,1280,grad(790,485,'#06071a00','#06071a48','#06071ade'))
    if(style.texture!=='clean'){
      group()
      c.globalAlpha=style.texture==='halftone'?.24:.59
      rect(0,0,720,1280,style.texture==='halftone'?print:grain)
      end()
    }
    return board
  }
  return {draw}
}

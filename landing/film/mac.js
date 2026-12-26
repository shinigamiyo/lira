import * as T from 'three'
import {RoomEnvironment} from 'three/addons/environments/RoomEnvironment.js'
import {RoundedBoxGeometry} from 'three/addons/geometries/RoundedBoxGeometry.js'

const {sin,cos,PI}=Math
const matte=(color,metalness=.7,roughness=.35)=>new T.MeshStandardMaterial({color,metalness,roughness})
const basic=color=>new T.MeshBasicMaterial({color})
function mesh(g,shape,m,x=0,y=0,z=0){
  const n=new T.Mesh(shape,m)
  g.add(n);n.position.set(x,y,z)
  return n
}
const box=(g,w,h,d,r,m,x,y,z)=>mesh(g,new RoundedBoxGeometry(w,h,d,3,r),m,x,y,z)
function plate(g,w,h,d,r,bevel,material,x,y,z){
  const a=w/2-bevel,b=h/2-bevel
  const shape=new T.Shape()
  shape.moveTo(-a+r,-b);shape.lineTo(a-r,-b);shape.quadraticCurveTo(a,-b,a,-b+r)
  shape.lineTo(a,b-r);shape.quadraticCurveTo(a,b,a-r,b);shape.lineTo(-a+r,b)
  shape.quadraticCurveTo(-a,b,-a,b-r);shape.lineTo(-a,-b+r);shape.quadraticCurveTo(-a,-b,-a+r,-b)
  const geom=new T.ExtrudeGeometry(shape,{depth:d-bevel*2,bevelEnabled:bevel>0,bevelSegments:7,steps:1,bevelSize:bevel,bevelThickness:bevel,curveSegments:9})
  geom.translate(0,0,-d/2+bevel)
  return mesh(g,geom,material,x,y,z)
}
function texture(image){
  const map=new T.CanvasTexture(image)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  return map
}
function ink(g,w,h,x,y,z,map){
  const m=new T.MeshBasicMaterial({map,transparent:true,depthWrite:false})
  return mesh(g,new T.PlaneGeometry(w,h),m,x,y,z)
}
function canvas(w,h,draw){
  const el=document.createElement('canvas');el.width=w;el.height=h
  draw(el.getContext('2d'));return texture(el)
}
const icons=[
 '', '☀','☼','▦','search','mic','moon','◀◀','▶Ⅱ','▶▶','◁','◀','◀»','◎'
]
function engraving(x,icon){
  x.strokeStyle='#f8fbff';x.fillStyle=x.strokeStyle;x.lineWidth=7;x.lineCap='round';x.lineJoin='round'
  if(icon==='mic'){
    x.beginPath();x.roundRect(-17,-44,34,60,17);x.stroke()
    x.stroke(new Path2D('M-32 -6v6a32 32 0 0 0 64 0v-6 M0 32 V50 M-17 50 H17'))
  }else if(icon==='search'){
    x.beginPath();x.arc(-7,-8,31,0,PI*2);x.stroke()
    x.stroke(new Path2D('M16 15L41 40'))
  }else if(icon==='moon'){
    x.stroke(new Path2D('M-3 -42 A44 44 0 1 0 44 11 Q-2 14 -3 -42Z'))
  }else{
    x.font='500 65px system-ui';x.fillText(icon,0,0)
  }
}
// Rounded machined top plate. Local z is the height over the keyboard.
function keyboard(g,silver,graphite){
  const black=basic(0x121418), rim=matte(0x4c5261,.38,.34)
  plate(g,8,5.23,.211,.255,.051,silver,0,-2.62,-.166)
  plate(g,7.982,5.215,.034,.246,.01,rim,0,-2.62,-.261)
  plate(g,7.975,5.21,.074,.245,.031,silver,0,-2.62,-.298)
  plate(g,6.73,2.77,.018,.116,.005,rim,0,-1.769,-.055)
  plate(g,6.70,2.74,.026,.097,.007,black,0,-1.769,-.048)
  plate(g,3.54,1.88,.013,.105,.004,rim,0,-4.158,-.058)
  plate(g,3.518,1.86,.015,.1,.004,silver,0,-4.158,-.057)
  box(g,1.46,.061,.071,.028,graphite,0,-5.205,-.119)
  const holes=canvas(130,1000,c=>{
    c.fillStyle='#242938'; for(let i=0;i<99;i++)for(let j=0;j<12;j++){
      c.beginPath();c.arc(10+10*j,10+i*10,3.2,0,PI*2);c.fill()
    }
  })
  for(const s of [-1,1]) {
    ink(g,.35,2.64,s*3.643,-1.78,-.056,holes)
    for(const z of [-.54,-1.09,-1.63]) box(g,.012,.263,.083,.01,black,3.998*s,z,-.171)
  }
  const rows=[
    [['esc',1.33],...Array.from({length:12},(_,i)=>['F'+(i+1),1]),['',1]],
    [...'~1234567890-='].map(v=>[v,1]).concat([['delete',1.52]]),
    [['tab',1.52],...[...'QWERTYUIOP[]\\'].map(v=>[v,1])],
    [['caps lock',1.75],...[..."ASDFGHJKL;'"].map(v=>[v,1]),['return',1.77]],
    [['shift',2.24],...[...'ZXCVBNM,./'].map(v=>[v,1]),['shift',2.28]],
    [['fn',1],['control',1],['option',1],['⌘',1.31],['',5.9],['⌘',1.31],['option',1],['◂',1],['▴',1],['▸',1]]
  ]
  let mic, halo
  const f5=matte(0x171b23,.19,.52)
  const keymat=matte(0x16181d,.19,.52)
  const grain=canvas(256,256,ctx=>{
    let seed=823
    const px=ctx.createImageData(256,256)
    for(let i=0;i<px.data.length;i+=4){
      seed=(Math.imul(seed,1664525)+1013904223)>>>0
      px.data[i]=px.data[i+1]=px.data[i+2]=190+(seed%66);px.data[i+3]=255
    }
    ctx.putImageData(px,0,0)
  })
  grain.wrapS=grain.wrapT=T.RepeatWrapping
  grain.repeat.set(3.1,3.1)
  for(const m of [keymat,f5]){m.map=grain;m.bumpMap=grain;m.bumpScale=.00014}
  for(const [j,row] of rows.entries()){
    const unit=6.636/row.reduce((tot,[,cw])=>tot+cw,0)
    let offset=-3.318
    row.forEach(([label,span],i)=>{
      const w=unit*span-.038,h=.411,b=new T.Group()
      const focus=label==='F5'
      g.add(b);b.position.set(offset+unit*span/2,-.641-j*.451,.011)
      offset+=unit*span
      if(focus){
        mic=b
        const glow=basic(0x70c9ff)
        halo=plate(g,w+.026,h+.026,.016,.063,.006,glow,b.position.x,b.position.y,-.015)
      }
      plate(b,w,h,.067,.039,.017,focus?f5:keymat,0,0,0)
      if(!label&&j!==0)return
      const scale=(!j&&i>=4&&i<=6)?1:.39
      const mark=canvas(Math.round(400*w/h*scale),Math.round(400*scale),x=>{
        x.scale(scale,scale);x.fillStyle='#f8fbff';x.textAlign='center';x.textBaseline='middle'
        const cx=200*w/h
        if(j===0&&i!==0){
          x.translate(cx,160);engraving(x,icons[i])
          x.font='480 59px Inter';x.fillText(label,0,152)
        }else{
          x.font=label.length===1?'470 120px Inter':'490 61px Inter'
          x.fillText(label,cx,label.length===1?202:298)
        }
      })
      ink(b,w*.92,h*.92,0,0,.0347,mark)
    })
  }
  return {mic,f5,halo}
}
export function laptop(W,H,TL,p,mix,desktop){
  const renderer=new T.WebGLRenderer({alpha:true,antialias:true,preserveDrawingBuffer:true,powerPreference:'low-power'})
  renderer.setSize(W,H)
  const scene=new T.Scene(),cam=new T.PerspectiveCamera(29,W/H,.21,61)
  const pmrem=new T.PMREMGenerator(renderer), room=new RoomEnvironment()
  scene.environment=pmrem.fromScene(room,.016).texture;room.dispose();pmrem.dispose()
  scene.environmentIntensity=.74
  const light=(color,power,x,y,z)=>{
    const l=new T.DirectionalLight(color,power);l.position.set(x,y,z);scene.add(l);return l
  }
  const soft=light(0xffffff,1.64,-5,9,4)
  light(0xbde3ff,1.51,7,3,-4);light(0xe4edff,.75,-2,.1,6)
  scene.add(new T.HemisphereLight(0xe7f5ff,0xaab3cf,.68))
  const silver=matte(0xc3c9d1,.84,.29), graphite=matte(0x282e37,.58,.36)
  const body=new T.Group(),lid=new T.Group(),base=new T.Group()
  scene.add(body);body.add(lid,base);base.rotation.x=-PI/2
  const {mic,f5,halo}=keyboard(base,silver,graphite)
  const keyLight=new T.PointLight(0x009dff,0,1.1)
  base.add(keyLight);keyLight.position.set(mic.position.x-.12,mic.position.y+.1,.33)
  const pivot=mesh(body,new T.CylinderGeometry(.096,.096,6.86,32),graphite,0,.014,.067)
  pivot.rotation.z=PI/2
  lid.position.set(0,.01,0)
  plate(lid,7.994,5.205,.108,.226,.03,silver,0,2.61,-.054)
  plate(lid,7.954,5.166,.021,.214,.008,basic(0x17191e),0,2.61,.004)
  plate(lid,7.927,5.134,.015,.2,.004,basic(0x080a0f),0,2.61,.016)
  const display=texture(desktop)
  ink(lid,7.72,4.89,0,2.646,.026,display)
  const glass=canvas(640,406,c=>{
    const g=c.createLinearGradient(0,0,400,490)
    g.addColorStop(0,'#ffffff3b');g.addColorStop(.31,'#def4ff12');g.addColorStop(.315,'#ccddee01');g.addColorStop(1,'#7896ff06')
    c.fillStyle=g;c.fillRect(0,0,640,406)
  })
  ink(lid,7.73,4.88,0,2.644,.029,glass)
  plate(lid,.789,.164,.015,.04,.003,basic(0x06070a),0,5.038,.036)
  mesh(lid,new T.CircleGeometry(.032,28),basic(0x1c2431),0,5.02,.049)
  mesh(lid,new T.CircleGeometry(.012,16),basic(0x2a4663),.005,5.025,.05)
  const K=TL.key,A=TL.app,F=TL.wide
  return function render(t){
    const show=p(t,F.reveal,F.frame,'io'),zoom=p(t,K.travel,K.macro,'io')
    const down=p(t,K.press,K.touch,'io')-p(t,K.release,K.up,'out')
    const pull=p(t,A.pull,A.full,'io'), close=zoom-pull
    const breath=p(t,F.frame,K.macro), drift=p(t,A.pull,A.rest)
    const lean=.135*show+.043*breath
    lid.rotation.x=-lean
    const open=show-close
    const pos=(u,v,l,r)=>u*(1-show)+v*(show-zoom)+l*close+r*pull
    const aimX=pos(0,0,mic.position.x,0)
    const aimY=pos(2.65,1.67,0,1.87)
    const aimZ=pos(.025,1.71,-mic.position.y,1.72)
    const pan=pos(0,-.453+.125*breath,.28-.36*p(t,K.travel,A.pull),.31-.23*drift)
    const altitude=pos(0,.26+.085*breath,.98+.21*p(t,K.travel,A.pull),.225-.055*drift)
    const distance=pos(6.78,18.72,1.28+.38*(1-p(t,K.travel,A.pull)),18.25-1.09*drift)
    const roll=pos(0,.048,-.20+.26*p(t,K.travel,A.pull),-.055+.055*drift)
    cam.position.set(aimX+distance*sin(pan)*cos(altitude),aimY+distance*sin(altitude),aimZ+distance*cos(pan)*cos(altitude))
    cam.lookAt(aimX,aimY,aimZ)
    cam.rotateZ(roll)
    const glow=p(t,K.press-.23,K.touch,'out')-p(t,K.release,K.up+.31,'out')
    mic.position.z=.011-.031*down;f5.color.setHex(0x16181d).lerp(new T.Color(0x0752d0),glow)
    halo.visible=glow>.015;halo.material.color.setHex(0x181a24).lerp(new T.Color(0x74cfff),glow)
    keyLight.intensity=.103*glow
    soft.position.x=-6+6*drift
    display.needsUpdate=true
    renderer.render(scene,cam)
    return {image:renderer.domElement,close,open,pull}
  }
}

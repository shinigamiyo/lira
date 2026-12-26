import * as T from 'three'
import {RoundedBoxGeometry} from 'three/addons/geometries/RoundedBoxGeometry.js'
import {RoomEnvironment} from 'three/addons/environments/RoomEnvironment.js'

const pi=Math.PI, sin=Math.sin
function texture(w,h,draw){
 const canvas=document.createElement('canvas');canvas.width=w;canvas.height=h
 const x=canvas.getContext('2d')
 draw(x,w,h)
 const t=new T.CanvasTexture(canvas)
 t.colorSpace=T.SRGBColorSpace;t.anisotropy=4
 return t
}
const metal=(color,metalness=.7,roughness=.3,extra={})=>new T.MeshStandardMaterial({color,roughness,metalness,...extra})
const ink=metal(0x161921,.38,.31),rim=metal(0xbcbebd,.91,.2),chrome=metal(0xe4e7ed,.98,.12)
const silver=metal(0xd8d8d6,.69,.36)
const blue=metal(0x024fe4,.3,.28)
const plastic=metal(0xf8f8ef,.05,.31)
const black=new T.MeshBasicMaterial({color:0x0d111a})
function attach(group,geo,mat,x=0,y=0,z=0){
 const m=new T.Mesh(geo,mat)
 group.add(m); m.position.set(x,y,z);return m
}
function box(g,w,h,d,r,m,x,y,z,n=4){return attach(g,new RoundedBoxGeometry(w,h,d,n,r),m,x,y,z)}
function dot(g,r,h,m,x,y,z){
 const ob=attach(g,new T.CylinderGeometry(r,r,h,32),m,x,y,z)
 ob.rotation.x=pi/2;return ob
}
function decal(g,w,h,x,y,z,tex){
 const mat=new T.MeshBasicMaterial({map:tex,transparent:true,depthWrite:false})
 return attach(g,new T.PlaneGeometry(w,h),mat,x,y,z)
}
function bolt(g,x,y,z,i){
 dot(g,.109,.011,ink,x,y,z)
 dot(g,.096,.014,chrome,x,y,z+.004)
 dot(g,.084,.013,rim,x,y,z+.008)
 const b=dot(g,.044,.009,ink,x,y,z+.014)
 b.geometry.dispose();b.geometry=new T.CylinderGeometry(.044,.045,.009,6);b.rotateY(1.7*i)
}
function screwset(group,cy,h,z){
 for(let i=0;i<4;i++)bolt(group,(i%2?1:-1)*2.46,cy+(i<2?1:-1)*(h/2-.224),z,i)
}
function wire(g){
 const path=new T.CatmullRomCurve3([
  [-2.84,-.74,-.05],[-3.4,-.78,-.03],[-4.59,-1.92,-.25],[-3.8,-2.62,-.48],[-2.2,-2.14,-1.2],[-1.47,-1.86,-2.19],[-2.98,.54,-2.45],[-2.72,2.52,-1.25],[-.15,2.36,-1.4],[2.69,2.66,-1.55],[4.19,1.02,-.16],[5.98,.81,.65],[9,1.92,.17]
 ].map(p=>new T.Vector3(...p)),false,'centripetal')
 const fabric=texture(2048,96,(ctx,w,h)=>{
   ctx.fillStyle='#242732';ctx.fillRect(0,0,w,h)
   for(let j=0;j<8;j++){
    for(let i=-1;i<=128;i++){
     let x=i*16+(j%2)*8,y=j*12
     ctx.fillStyle=(i+Math.floor(j/2))%4<2?'#eae9d9':'#45494d'
     ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(x+13,y);ctx.lineTo(x+13+(j%2?-8:8),y+11);ctx.lineTo(x+(j%2?-8:8),y+11);ctx.fill()
    }
   }
 })
 fabric.wrapS=fabric.wrapT=T.RepeatWrapping;fabric.repeat.set(3.2,1)
 attach(g,new T.TubeGeometry(path,220,.065,14,false),metal(0xffffff,.07,.63,{map:fabric,bumpMap:fabric,bumpScale:.01}))
 box(g,.45,.32,.32,.05,blue,-2.84,-.74,0)
 for(let i=0;i<4;i++)box(g,.038,.286-i*.023,.286-i*.023,.013,blue,-3.04-i*.044,-.74,0)
 return path
}

function key(g,i){
 const k=new T.Group();g.add(k);k.position.set((i-1)*1.30,-.76,.36)
 const sapphire=new T.MeshPhysicalMaterial({color:0x0348d5,roughness:.42,metalness:.04,specularIntensity:.36,clearcoat:.19,clearcoatRoughness:.4})
 const face=i==2?sapphire:plastic
 box(k,1.25,1.14,.28,.105,i==2?blue:rim,0,0,-.038)
 const geo=new RoundedBoxGeometry(1.227,1.12,.44,5,.122)
 const a=geo.attributes.position
 for(let j=0;j<a.count;j++){
   const scale=1-(a.getZ(j)+.22)*.338
   a.setXYZ(j,a.getX(j)*scale,a.getY(j)*scale,a.getZ(j))
 }
 geo.computeVertexNormals()
 attach(k,geo,face,0,0,.082)
 const label=texture(448,390,(x,w,h)=>{
   x.strokeStyle=x.fillStyle=i==2?'#ffffff':'#25282c'
   x.textAlign='center'; x.lineCap='round';x.lineJoin='round';x.lineWidth=19
   if(i==2){x.font='630 238px Inter';x.fillText('D',224,280);return}
   x.beginPath()
   if(i==0){x.moveTo(151,192);x.lineTo(224,111);x.lineTo(297,192)}
   else {x.moveTo(116,109);x.lineTo(177,109);x.lineTo(264,216);x.lineTo(329,216);x.moveTo(259,109);x.lineTo(329,109)}
   x.stroke()
   x.font='540 54px Inter';x.fillText(i?'option':'control',224,321)
 })
 decal(k,.905,.79,0,0,.306,label)
 return k
}
export function machine(width,height,logo,TL,prog,mix){
 const renderer=new T.WebGLRenderer({alpha:true,antialias:true,preserveDrawingBuffer:true,powerPreference:'low-power'})
 renderer.setSize(width,height)
 const scene=new T.Scene(),cam=new T.PerspectiveCamera(33,width/height,.05,50)
 const pmrem=new T.PMREMGenerator(renderer)
 const room=new RoomEnvironment()
 scene.environment=pmrem.fromScene(room,.023).texture;room.dispose();pmrem.dispose()
 scene.environmentIntensity=.81
 const keyLight=new T.DirectionalLight(0xfff4e3,1.58);keyLight.position.set(-5,7,5);scene.add(keyLight)
 const fillLight=new T.DirectionalLight(0xd5e9ff,1.25);fillLight.position.set(6,4,-3);scene.add(fillLight)
 scene.add(new T.HemisphereLight(0xcfe8ff,0xaab881,.76))
 const body=new T.Group();scene.add(body)
 const bottom=new T.Group(),top=new T.Group()
 body.add(bottom,top)
 wire(bottom)
 function panel(group,y,h){
   box(group,5.37,h,.43,.148,silver,0,y,-.073)
   box(group,5.343,h-.022,.15,.068,ink,0,y,.045)
   box(group,5.39,h,.227,.112,rim,0,y,.198,6)
   box(group,5.354,h-.034,.215,.105,silver,0,y,.219,6)
   screwset(group,y,h,.328)
 }
 panel(bottom,-.76,1.785);panel(top,1.108,1.40)
 box(bottom,4.35,1.46,.125,.061,rim,0,-.76,.304)
 box(bottom,4.283,1.39,.109,.053,ink,0,-.76,.336)
 box(bottom,4.142,1.34,.097,.046,black,0,-.76,.351)
 const keys=[0,1,2].map(n=>key(bottom,n))
 for(let i=0;i<5;i++){
  const m=box(bottom,.041,.134,.042,.016,ink,2.12+i*.071,-1.653,-.102)
  m.rotation.x=pi/2;m.rotation.y=-.3
 }
 const strip=texture(1800,52,(x,w,h)=>{
  x.fillStyle='#293341';x.textAlign='center';x.font='600 35px monospace';x.fillText('L I R A    /    M A C',w*.5,40)
  for(let i=0;i<111;i++){if(Math.abs(i-55)<18) continue;x.fillRect(i*16+15,4,2.8,i%5?12:26)}
 })
 decal(bottom,4.02,.105,0,-1.53,.331,strip)
 const connector=box(body,.84,.59,.056,.02,metal(0xff9a27,.4,.325),0,.237,0)
 for(let i=-7;i<=7;i++)box(connector,.015,.558,.003,.001,metal(0xffca51,.83,.3),i*.052,0,.031,1)
 box(top,4.36,1.115,.102,.049,chrome,0,1.097,.326)
 box(top,4.276,1.046,.102,.049,ink,0,1.097,.35)
 const screen=texture(1280,270,()=>{})
 screen.generateMipmaps=false;screen.minFilter=T.LinearFilter
 const sc=screen.image.getContext('2d')
 decal(top,4.157,.89,0,1.097,.404,screen)
 const led=dot(top,.041,.01,new T.MeshBasicMaterial({color:0x4d5651}),2.45,1.102,.33)
 function lcd(t){
   const q=TL.s1,b=prog(t,q.press+.17,q.listen+.06)
   const {width:w,height:h}=sc.canvas
   sc.clearRect(0,0,w,h)
   const grad=sc.createLinearGradient(0,0,w,h)
   grad.addColorStop(0,'#1b2430');grad.addColorStop(.55,'#070d17');grad.addColorStop(1,'#111a25')
   sc.fillStyle=grad;sc.beginPath();sc.roundRect(0,0,w,h,26);sc.fill()
   if(b<1){
    sc.globalAlpha=1-b;sc.fillStyle='white';sc.font='600 160px Inter';sc.letterSpacing='-8px'
    sc.drawImage(logo,398,41-160*b,188,188);sc.fillText('Lira',609,192-160*b);sc.letterSpacing='0px'
   }
   if(b>0){
    sc.globalAlpha=b
    for(let i=-28;i<=28;i++){
     const a=1-Math.abs(i)/29, k=.5+.24*sin(t*12+i*.54)+.19*sin(t*6-i*.43)+.11*sin(t*16+i*1.94)
     const ht=10+Math.pow(a,.5)*220*k*b
     sc.fillStyle=i%3?'#98d9ff':'#83caff';sc.beginPath();sc.roundRect(635+i*19,135-ht/2,11,ht,5);sc.fill()
    }
   }
   sc.globalAlpha=1;sc.fillStyle='#03091938'
   for(let n=0;n<h;n+=4)sc.fillRect(0,n,w,1)
   const glare=sc.createLinearGradient(w*(t*.35-.4),0,w*(t*.35+.07),h)
   glare.addColorStop(0,'#ffffff00');glare.addColorStop(.6,'#ffffff20');glare.addColorStop(1,'#ffffff00')
   sc.fillStyle=glare;sc.fillRect(0,0,w,h);screen.needsUpdate=true
   led.material.color.setHex(b>.25?0xacff42:0x707777)
 }
 return function render(t){
  const c=TL.s1
  const stamp=t
  const z=prog(stamp,c.release-.35,c.out,'io'),close=prog(stamp,c.zoom,c.out,'in')
  const s=prog(stamp,c.press-.88,c.press+.6,'io')
  const show=1
  const distance=10.16-.58*s-.58*z-7.73*close
  cam.position.set(0,0,distance);cam.lookAt(0,0,0)
  body.rotation.order='ZXY'
  body.rotation.set(mix(-.47+.058*sin(stamp*2.15),0,z),mix(.17-.28*s,0,z),mix(.155-.219*s+.019*sin(stamp*2),0,z)+(1-show)*.28)
  body.position.set(.13*sin(stamp*1.3)*(1-z),.085*sin(stamp*2.8)*(1-z)-1.10*z-(1-show)*6,-.07)
  top.position.y=.044*sin(stamp*2.6)
  top.rotation.z=.021*sin(stamp*2.1)
  keys.forEach((g,i)=>{
    const hit=prog(stamp,c.press+i*.103,c.press+.16+i*.103,'io')
    const up=prog(stamp,c.release+i*.038,c.release+.22+i*.038,'out')
    g.position.z=.54-.291*(hit-up)
  })
  lcd(stamp)
  renderer.render(scene,cam)
  return renderer.domElement
 }
}

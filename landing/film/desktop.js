const {sin,cos,PI}=Math
export function drawDisplay(screen,TL,p,mix,wallpaper,settings,logo){
 const ctx=screen.getContext('2d',{alpha:false}),w=screen.width,h=screen.height
 const {silk:S,app:A}=TL
 const white='#fbfdff', ink='#101e30', blue='#1476dd'
 function rect(x,y,a,b,r,color){
  ctx.fillStyle=color;ctx.beginPath();ctx.roundRect(x,y,a,b,r);ctx.fill()
 }
 function dot(x,y,r,color){ctx.fillStyle=color;ctx.beginPath();ctx.arc(x,y,r,0,PI*2);ctx.fill()}
 function stroke(d,color,width){
  ctx.strokeStyle=color;ctx.lineWidth=width;ctx.lineCap='round';ctx.lineJoin='round';ctx.stroke(new Path2D(d))
 }
 function type(s,x,y,size,weight,color,align='center',space=-.043){
  ctx.fillStyle=color;ctx.font=weight+' '+size+'px Inter';ctx.letterSpacing=size*space+'px';ctx.textAlign=align;ctx.fillText(s,x,y);ctx.letterSpacing='0px'
 }
 function gradient(c,x1,y1,x2,y2){
  const g=ctx.createLinearGradient(x1,y1,x2,y2)
  c.forEach((v,i)=>g.addColorStop(i/(c.length-1),v));return g
 }
 function layer(x,y,scale,opacity,draw){
  if(opacity<=0||scale<=0)return
  ctx.save();ctx.translate(x,y);ctx.scale(scale,scale);ctx.globalAlpha*=opacity
  draw()
  ctx.restore()
 }
 function lifted(x,y,a,b,r,fill,depth=1){
  ctx.save();ctx.shadowColor='#10326852';ctx.shadowOffsetY=28*depth;ctx.shadowBlur=65*depth
  rect(x,y,a,b,r,fill);ctx.restore()
  ctx.save();ctx.shadowColor='#1628501c';ctx.shadowOffsetY=4;ctx.shadowBlur=11
  rect(x,y,a,b,r,fill);ctx.restore()
 }
 function ribbon(t,q){
  const thickness=mix(186,47,q)
  ctx.strokeStyle=gradient(q>.58?['#399ff4','#7565ed','#bf62df','#eca1d6','#6dbefe']:['#63e5ff','#90a5fc','#ccc4ff','#f4acdf','#4dafff'],-410,0,360,0)
  const width=mix(1650,490,q)
  const alpha=ctx.globalAlpha
  for(let n=0;n<56;n++){
   const k=n/55-.5
   ctx.beginPath()
   ctx.globalAlpha=alpha*(n===0||n===55?.85:.19+.08*sin(n*.4))
   ctx.lineWidth=(n%11===0?2.45:1.75)
   for(let j=0;j<=222;j++){
    const u=j/222,x=(u-.5)*width
    const a=sin(PI*u)**1.39
    const y=thickness*a*(.55*sin(u*PI*5.4-t*5+k*2.7)+.42*cos(u*PI*8.46+t*3.86-k*2.57)+.73*sin(PI*3*u+k*1.1-t*6.2)*k)
    if(j===0)ctx.moveTo(x,y)
    else ctx.lineTo(x,y)
   }
   ctx.stroke()
  }
  ctx.globalAlpha=alpha
 }
 function menubar(){
  rect(0,0,w,46,0,'#ffffff3c')
  ctx.drawImage(logo,24,7,32,32)
  type('Lira',78,31,24,670,ink,'left')
  type('Файл      Правка      Вид      Окно',161,31,23,460,ink,'left',-.03)
  stroke('M1715 19q17-14 34 0 M1721 25q11-10 22 0 M1728 31q4-4 8 0',ink,3.8)
  rect(1770,14,39,20,5,ink);rect(1772,16,35,16,3,'#c7e4ff');rect(1775,18,26,12,2,ink);rect(1811,20,3,7,2,ink)
  type('10:24',1840,31,23,520,ink,'left')
 }
 const bg=document.createElement('canvas');bg.width=w;bg.height=h
 const paper=bg.getContext('2d')
 paper.drawImage(wallpaper,-120,-12,w+240,h+24)
 const veil=paper.createLinearGradient(0,0,0,h);veil.addColorStop(0,'#4082d511');veil.addColorStop(.8,'#d1e8ff11');veil.addColorStop(1,'#07344a11')
 paper.fillStyle=veil;paper.fillRect(0,0,w,h)
 return function draw(t){
  const reveal=p(t,S.unfold,S.pill,'io'),morph=p(t,S.lift,S.insert,'io')
  const disappear=p(t,A.menu,A.open)
  const ui=p(t,A.menu,A.open,'out')
  ctx.save()
  ctx.fillStyle='#0a111c';ctx.fillRect(0,0,w,h)
  ctx.beginPath();ctx.roundRect(0,0,w,h,[32,32,0,0]);ctx.clip()
  if(reveal>0){
    ctx.save()
    if(reveal<1){ctx.beginPath();ctx.ellipse(w/2,h/2,1200*reveal,860*reveal,0,0,2*PI);ctx.clip()}
    const m=1+.22*(1-reveal)+.029*cos(t*1.12)+.032
    ctx.drawImage(bg,(1-m)*w/2,(1-m)*h/2,w*m,h*m)
    menubar()
    ctx.restore()
  }
  layer(w/2,h/2,1,1-disappear,()=>{
   const plate=p(t,S.unfold+.22,S.pill,'io')
   const a=mix(1028,1190,morph),b=mix(171,247,morph)
   layer(0,0,.49+.51*plate,plate,()=>{
    lifted(-a/2,-b/2,a,b,mix(86,42,morph),white)
    layer(0,0,1,p(t,S.pill-.19,S.pill+.12)*(1-p(t,S.lift,S.insert-.16,'out')),()=>{
     dot(384,0,61,'#94d6ff')
     dot(128,0,8,'#91d215')
     type('0:02',189,14,40,550,ink)
     stroke('M359 0l17 18 31 -38',ink,7)
     stroke('M272 -12 l24 24 M296 -12 l-24 24','#78818d',5)
    })
   })
   const fold=p(t,S.unfold-.08,S.pill-.12,'io')
   layer(-182*fold,0,1-.56*morph,1-p(t,S.lift,S.lift+.21),()=>ribbon(t,fold))
   const toggle=p(t,S.lift+.21,S.insert,'out')
   layer(0,(1-toggle)*58,.935+.065*toggle,toggle,()=>{
    const str='Говорите как обычно.'
    ctx.font='510 94px Inter';ctx.letterSpacing='-4.9px'
    const len=ctx.measureText(str).width
    type(str,-9,30,94,510,ink,'center',-.052)
    if(t<S.hold+.06||cos((t-S.hold)*6.8)>0)rect(len/2-2,-61,6,118,3,blue)
   })
  })
  layer(w/2,h/2+17+(1-ui)*88,.88+.12*ui,ui,()=>{
   const sw=1460,sh=sw*584/840
   lifted(-sw/2,-sh/2,sw,sh,29,white,1.4)
   ctx.beginPath();ctx.roundRect(-sw/2,-sh/2,sw,sh,29);ctx.clip()
   ctx.drawImage(settings,-sw/2,-sh/2,sw,sh)
  })
  ctx.restore()
 }
}

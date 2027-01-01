'use strict';
(()=>{
 // Keep the key and both waves on a single canvas, including in cloned settings.
 // Coordinates match the 120 × 100 brand artwork.
 function makeKey(){
  const key=document.createElement('canvas');
  key.width=240;key.height=200;
  const g=key.getContext('2d');
  g.scale(2,2);
  function rect(x,y,w,h,r,fill){
   g.beginPath();g.roundRect(x,y,w,h,r);g.fillStyle=fill;g.fill()
  }
  rect(19,27,10,46,5,'#6fa8ff');
  rect(3,39,9,22,4.5,'#6fa8ff');
  const glass=g.createLinearGradient(0,9,0,91);
  glass.addColorStop(0,'#fff');glass.addColorStop(1,'#dcebff');
  rect(36,9,80,82,29,glass);
  g.save();g.clip();
  const glow=g.createRadialGradient(77,61,6,76,51,44);
  for(const [offset,color] of [[0,'#2861e0'],[.37,'#497fe9'],[.68,'#84b4ffed'],[1,'#bcd8ff00']])glow.addColorStop(offset,color);
  g.fillStyle=glow;g.fillRect(36,9,80,82);
  g.restore();g.strokeStyle='#fffffff2';g.lineWidth=2;g.stroke();
  for(const x of [66,91]){
   g.beginPath();g.ellipse(x,44,5.5,8,0,0,Math.PI*2);g.fillStyle='#0b0d16';g.fill();
   g.beginPath();g.arc(x-1.6,40.5,1.9,0,Math.PI*2);g.fillStyle='#fff';g.fill()
  }
  return key
 }
 const key=makeKey();
 function mount(scene,looks){
 const ctx=scene.querySelector('canvas').getContext('2d');
 const pause=scene.querySelector('#pause'),shade=scene.querySelector('#shade'),timer=scene.querySelector('#elapsed,.smallTime'),motion=matchMedia('(prefers-reduced-motion: reduce)');
 const {sin,cos,PI}=Math;
 let kind=2,quiet=motion.matches,dark=false,playing=!quiet,visible=false,last=0,ms=0,frame=0,ended=false;
 ctx.scale(2,2);
 function bead(x,y,r,color){ctx.fillStyle=color;ctx.beginPath();ctx.arc(x,y,r,0,2*PI);ctx.fill()}
 function bar(x,h,w,color){ctx.fillStyle=color;ctx.beginPath();ctx.roundRect(x,20-h/2,w,h,w/2);ctx.fill()}
 function draw(){
  const p=ms*.00235,t=quiet?0:p,h=ended?0:.50+.26*sin(p*1.8)+.21*cos(p*3);
  const c=dark?'#83ccff':'#2468de',a=dark?'#ccedff':'#114ac7';
  ctx.clearRect(0,0,144,40);
  scene.style.setProperty('--x',(50+35*sin(t*.52))+'%');
  if(kind===0){
   const n=quiet?9:17;
   for(let j=0;j<n;j++){
    const u=j/(n-1),v=quiet?1:.62+.38*sin(t*2+u*19);
    bar(2+u*136,4+(6+28*h)*sin(PI*u)*v,quiet?5:3.6,a)
   }
  }else if(kind===2){
   for(const side of [-1,1])for(let i=0;i<4;i++){
    ctx.globalAlpha=1-i*.16;bar(69+side*(36+i*9),4+(22-5*i)*h*(quiet?1:.67+.33*cos(t*2-i)),5,c)
   }
   ctx.globalAlpha=1;
   ctx.save();ctx.translate(72,20);
   if(!quiet)ctx.rotate(sin(t)*h*8*PI/180);
   const scale=.38*(quiet?1:1+.08*h);
   ctx.scale(scale,scale);
   ctx.drawImage(key,-76,-50,120,100);
   ctx.restore();
  }else if(kind===3){
   for(let j=0;j<3;j++){
    const y=20+(j-1)*12,x=d=>72+59*sin(t+j*1.8-d*.055);
    ctx.fillStyle=c+'44';ctx.fillRect(6,y,132,1);
    if(!quiet)for(let i=1;i<=8;i++)bead(x(i),y,3.2-i*.31,c+'66');
    bead(quiet?72:x(0),y,2.4+3*h,j===1?a:c)
   }
  }else{
   for(let j=0;j<7;j++){
    const r=2.7+(1.5+5*h)*(quiet?.7:.56+.44*cos(t*1.6-j*1.1)),x=144*(j+.5)/7,y=20+(quiet?0:sin(t*1.7+j)*5*h);
    bead(x,y,r+1.5,c+'42');bead(x,y,r,c);if(!quiet)bead(x-.29*r,y-.34*r,.29*r,'#ffffffcd')
   }
  }
  const seconds=Math.floor(ms/1000)%3600,time=Math.floor(seconds/60)+':'+String(seconds%60).padStart(2,'0');
  if(timer.textContent!==time)timer.textContent=time
 }
 function run(now){
  if(now-last>=(quiet?80:33)){ms+=Math.min(now-last,100);last=now;draw()}
  frame=requestAnimationFrame(run)
 }
 function update(){
  cancelAnimationFrame(frame);last=performance.now();
  scene.dataset.look=kind;scene.classList.toggle('night',dark);
  if(shade)shade.setAttribute('aria-pressed',String(dark));choose(looks,[0,2,3,4].indexOf(kind));

  if(pause)pause.textContent=playing?'Пауза':ended?'Заново':'Пуск';
  draw();if(visible&&playing&&!document.hidden)frame=requestAnimationFrame(run)
 }
 looks.forEach((b,i)=>b.onclick=()=>{kind=[0,2,3,4][i];update()});
 if(shade)shade.onclick=()=>{dark=!dark;update()};
 if(pause){
  pause.onclick=()=>{if(ended)ms=0;ended=false;playing=!playing;update()};
  $('.drop').onclick=()=>{playing=false;ended=true;ms=0;update()};
  $('.keep').onclick=()=>{playing=false;ended=true;update()};
 }
 const change=()=>{quiet=motion.matches;playing=!quiet;update()};
 motion.addEventListener('change',change);
 document.addEventListener('visibilitychange',update);
 const observer=new IntersectionObserver(([entry])=>{visible=entry.isIntersecting;update()});
 observer.observe(scene);update();
 return {set(k,d){kind=k;dark=d;update()},stop(){observer.disconnect();cancelAnimationFrame(frame);document.removeEventListener('visibilitychange',update);motion.removeEventListener('change',change)}}
 }
 window.mountPill=mount;
 mount($('.lab .scene'),all('.lab .looks button'));
})();

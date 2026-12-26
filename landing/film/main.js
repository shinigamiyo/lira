import {compose} from './cut.js'
const TL=await(await fetch('timeline.json')).json()
const W=1600,H=900
const canvas=document.querySelector('#output'), bar=document.querySelector('progress')
canvas.width=W;canvas.height=H
const ctx=canvas.getContext('2d',{alpha:false})
export const mix=(a,b,q)=>a+(b-a)*q
function prog(t,a,b,curve='smooth'){
 const q=Math.max(0,Math.min(1,(t-a)/(b-a)))
 if(curve==='linear')return q
 if(curve==='io')return q<.5?4*q*q*q:1-Math.pow(-2*q+2,3)/2
 if(curve==='in')return q**3
 if(curve==='out')return 1-(1-q)**3
 return q*q*(3-2*q)
}
async function img(src){const image=new Image();image.src=src;await image.decode();return image}
const [meadow,logo,settings]=await Promise.all([
 img('meadow.png'),img('lira.svg'),img('panel-home-light.webp'),
 document.fonts.load('600 64px Inter','Lira Текст'),document.fonts.load('500 64px Inter','Lira Текст')
])
const draw=compose(W,H,ctx,TL,prog,mix,meadow,logo,settings)
const opts=new URL(location.href).searchParams
window.draw=draw;window.info={state:'ready'}
async function save(src,folder,i){
 const blob=await new Promise(r=>src.toBlob(r,'image/jpeg',.965))
 const result=await fetch('/output/'+folder+'/'+String(i).padStart(4,'0')+'.jpg',{method:'POST',body:blob})
 if(!result.ok)throw Error('capture '+result.status)
}
async function capture(folder,from,to){
 const start=performance.now()
 if(window.info.state==='rendering')return
 for(let i=from;i<to;i++){
  draw(i/TL.fps)
  await save(canvas,folder,i)
  bar.value=(i-from+1)/(to-from)
  if(i%3===2)await new Promise(r=>setTimeout(r,36))
  window.info={state:'rendering',frame:i,sec:(performance.now()-start)/1000}
 }
 window.info.state='done'
}
window.capture=capture
window.sheet=async (times=[0,1.55,3.61,4.17,4.59,5.57,6.25,7.04,8,8.52,9.28,10,10.64,11.2,12.78,13.13,13.67,14.04,14.82,15.57])=>{
 const out=document.createElement('canvas'),s=out.getContext('2d')
 out.width=1600;out.height=Math.ceil(times.length/4)*225
 for(const [i,t] of times.entries()){
  draw(t);s.drawImage(canvas,i%4*400,Math.floor(i/4)*225,400,225)
 }
 await save(out,'test',0)
 return 'ok'
}
draw(Number(opts.get('t')||0))
window.info.state='painted'
if(opts.has('render')){
 const folder=opts.get('render')
 if(!/^[a-z0-9-]{1,30}$/.test(folder))throw Error('Invalid render folder')
 capture(folder,0,Math.round(TL.length*TL.fps)).catch(error=>{document.title=String(error);window.info.state='error'})
}

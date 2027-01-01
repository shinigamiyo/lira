'use strict';
const $=q=>document.querySelector(q), all=q=>[...document.querySelectorAll(q)];
const choose=(items,n)=>items.forEach((b,i)=>b.setAttribute('aria-pressed',String(i===n)));
const menu=$('#menu'),nav=$('nav');
function showMenu(open){nav.classList.toggle('open',open);menu.setAttribute('aria-expanded',String(open))}
menu.onclick=()=>showMenu(!nav.classList.contains('open'));
document.addEventListener('click',e=>{if(!e.target.closest('#menu'))showMenu(false)});
const demo=$('.demo'),hold=$('#hold'),msg=$('#message'),note=$('.annotation span'),sec=$('#seconds');
const phrases=['Встретимся у входа в семь?','Напомни купить зёрна для кофе.','Спасибо! Посмотрю макет после обеда.'];
let active=null,phase='idle',started=0,clock,example=0,stopOnRelease=false;
for(let i=0;i<17;i++){const bar=document.createElement('i');bar.style.height=5+(i*7%13)+'px';bar.style.animationDelay=-i*.17+'s';$('.wave').append(bar)}
function tick(){
 const t=Date.now()-started;sec.textContent='00:'+String(Math.floor(t/1000)).padStart(2,'0');
 if(t>12000)end(true)
}
function end(save){
 if(phase!=='live')return;
 clearInterval(clock);active=null;phase=save?'done':'idle';
 demo.className='demo '+phase;hold.setAttribute('aria-pressed','false');
 msg.textContent=save?phrases[example++%phrases.length]:'Здесь появится текст';
 note.textContent='Нажми меня';hold.setAttribute('aria-label','Попробовать диктовку');
}
function begin(input){
 if(active!==null)return;
 active=input;stopOnRelease=phase==='live';
 if(stopOnRelease)return;
 started=Date.now();phase='live';demo.className='demo live';tick();clock=setInterval(tick,250);
 hold.setAttribute('aria-pressed','true');hold.setAttribute('aria-label','Закончить диктовку');
 msg.textContent='Отпусти или нажми ещё раз';
}
function finish(input){
 if(active!==input)return;
 active=null;
 if(stopOnRelease||Date.now()-started>=350)end(true);
 else msg.textContent='Нажми ещё раз, чтобы вставить текст';
}
hold.onpointerdown=e=>{
 if(e.button!==0||!e.isPrimary)return;
 hold.setPointerCapture(e.pointerId);begin(e.pointerId)
};
hold.onpointerup=e=>finish(e.pointerId);
hold.onpointercancel=()=>end(false);
hold.oncontextmenu=e=>e.preventDefault();
hold.onclick=e=>{if(e.detail===0&&active===null){if(phase==='live')end(true);else{begin('assist');finish('assist')}}};
const inView=()=>{const r=hold.getBoundingClientRect();return r.top>=0&&r.bottom<=innerHeight};
document.addEventListener('keydown',e=>{
 if(e.key==='Escape'){end(false);showMenu(false);return}
 if(e.ctrlKey||e.altKey||e.metaKey||e.shiftKey||$('#big').open||e.code!=='Space')return;
 if(e.target!==hold&&!(e.target===document.body&&inView()))return;
 e.preventDefault();if(!e.repeat)begin(e.code)
});
document.addEventListener('keyup',e=>{if(e.code==='Space'&&active===e.code){e.preventDefault();finish(e.code)}});
window.addEventListener('blur',()=>end(false));
const modes=all('.modes button');
modes.forEach((b,i)=>b.onclick=()=>{
 choose(modes,i);$('#method').textContent=i?'Нажми один раз, чтобы начать диктовку. Когда закончишь, нажми ещё раз.':'Держи клавишу, пока говоришь. Отпусти, чтобы вставить всю фразу разом.';
 if(!matchMedia('(prefers-reduced-motion: reduce)').matches){
 const down={transform:'translateY(4px)',boxShadow:'0 0 0 transparent'},up={transform:'translateY(0)'};
 $('#f5').animate(i?[up,down,up,up,up,up,down,up]:[up,down,down,down,down,down,up],{duration:1400})
 }
});
const select=$('.catalog select'),models=all('.catalog li');
function recommend(){
 const index=Number(select.value);
 models.forEach((m,i)=>m.classList.toggle('choice',index===i));
 $('#advice').textContent='Попробуй '+models[index].querySelector('span').textContent+'. В списке указан размер загрузки.';
}
select.onchange=recommend;recommend();
function legacy(){const target={settings:'local',privacy:'faq','model-info':'models',download:'install',mac:'install',questions:'faq'}[location.hash.slice(1)];if(typeof target==='string')document.getElementById(target).scrollIntoView()}
window.addEventListener('hashchange',legacy);legacy();
const gaze=$('#gaze'),reduced=matchMedia('(prefers-reduced-motion:reduce)');
let smiles;
function smile(ms=760){
 clearTimeout(smiles);hold.classList.add('happy');
 smiles=setTimeout(()=>hold.classList.remove('happy'),ms);
}
hold.addEventListener('pointerenter',e=>{if(e.pointerType!=='touch')smile(780)});
hold.addEventListener('pointerdown',()=>smile(960));
hold.addEventListener('focusin',()=>smile());
hold.addEventListener('keyup',()=>smile());
new MutationObserver(()=>{if(demo.classList.contains('done'))smile(1200)}).observe(demo,{attributes:true,attributeFilter:['class']});
function look(x=0,y=0){gaze.style.transform='translate('+x+'px,'+y+'px)'}
let cursorFrame;
document.addEventListener('pointermove',e=>{
 if(e.pointerType==='touch'||reduced.matches||cursorFrame)return;
 cursorFrame=requestAnimationFrame(()=>{
  cursorFrame=0;
  const r=hold.getBoundingClientRect();
  if(r.bottom<0||r.top>innerHeight)return;
  const dx=e.clientX-r.left-r.width*.62,dy=e.clientY-r.top-r.height*.42;
  const len=Math.max(105,Math.hypot(dx,dy));look(5.1*dx/len,4.1*dy/len);
 });
},{passive:true});
document.documentElement.addEventListener('pointerleave',()=>look());
window.addEventListener('blur',()=>look());
const up=$('#up');function floatUp(){up.hidden=scrollY<innerHeight*.72}
addEventListener('scroll',floatUp,{passive:true});floatUp();

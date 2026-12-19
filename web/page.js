import EmblaCarousel from 'embla-carousel'
import {animate} from 'motion/mini'
(() => {
  'use strict';
  const $ = (sel, scope=document) => scope.querySelector(sel);
  const all = (sel, scope=document) => Array.from(scope.querySelectorAll(sel));
  const html = document.documentElement;
  const hero = $('.hero');
  const character = $('.character');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const narrow = matchMedia('(max-width: 735px)');
  const setIcon = (el, href, label) => {
    $('use',el).setAttribute('href','#'+href);
    el.setAttribute('aria-label',label);
    el.title=label;
  };
  const select = (buttons, current) => buttons.forEach(b => b.setAttribute('aria-pressed',String(b===current)));
  all('.levels').forEach(levels => {
    const n = Number(levels.dataset.bars);
    const sizes = [22,34,72,48,22,44,77,66,33,21,48,80,100,72,28,44,22,50,82,61,24,44,60,31,15];
    for(let i=0;i<n;i++) {
      const bar = document.createElement('i');
      bar.style.setProperty('--height',sizes[i+(25-n)/2]+'%');
      bar.style.setProperty('--speed',(.42+(i%6)*.038)+'s');
      bar.style.setProperty('--delay',(-.18*i)+'s');
      levels.append(bar);
    }
  });
  const menu=$('.menu'), nav=$('nav');
  function openMenu(open) {
    menu.setAttribute('aria-expanded',String(open));
    nav.classList.toggle('open',open);
  }
  menu.addEventListener('click',()=>openMenu(!nav.classList.contains('open')));
  document.addEventListener('click',e=>{ if(!menu.contains(e.target)) openMenu(false) });
  document.addEventListener('keydown',e=>{ if(e.key==='Escape' && nav.classList.contains('open')) {openMenu(false);menu.focus()} });
  document.addEventListener('focusin',e=>{ if(!e.target.closest('.mast'))openMenu(false) });

  // One switch links the sky and settings preview. The preview can also be adjusted independently.
  const desktop=$('.desktop');
  function shade(value) {
    $('#shade').setAttribute('aria-checked',String(value));
    desktop.classList.toggle('night',value);
    $('.clock').textContent=value ? '22:40' : '10:24';
  }
  const themeSwitches=all('.theme');
  const isDark=()=>html.dataset.theme==='dark';
  function paintTheme(dark) {
    html.dataset.theme=dark?'dark':'light';
    themeSwitches.forEach(button=>setIcon(button,dark?'sun':'moon',dark?'Светлая тема':'Тёмная тема'));
    $('meta[name=theme-color]').content=dark?'#030609':'#ffffff';
    shade(dark);
  }
  paintTheme(isDark());
  themeSwitches.forEach(button=>button.addEventListener('click',()=>{
    paintTheme(!isDark());
    try { localStorage.setItem('lira.theme',html.dataset.theme) } catch { /* Page-only mode. */ }
    if(still) drawAir(0);
  }));
  $('#shade').addEventListener('click',()=>shade(!desktop.classList.contains('night')));
  $('#timer').addEventListener('click',()=>{
    const timer=$('.mini-pill time');
    timer.hidden=!timer.hidden;
    $('#timer').setAttribute('aria-checked',String(!timer.hidden));
  });
  const placements=all('[data-placement]');
  placements.forEach(button => button.addEventListener('click',()=>{
    select(placements,button);
    desktop.dataset.pos=button.dataset.placement;
  }));
  function showAnswer() {
    const node=document.getElementById(location.hash.slice(1));
    if(node?.tagName==='DETAILS') node.open=true;
  }
  addEventListener('hashchange',showAnswer);
  $('a[href="#mac"]').addEventListener('click',()=>{$('#mac').open=true});
  $('.model').addEventListener('click',()=>{$('#model-info').open=true});
  showAnswer();

  // Sample phrases only. The site never opens an audio device.
  const samples = {
    chat:['Сообщения','Встретимся у маяка вечером?', 'Давай в семь у пирса. Я захвачу плед и термос с чаем.'],
    email:['Новое письмо','Тема   ·   Фотографии для выставки','Привет, Аня! Я выбрал три снимка. Предлагаю начать с того, где маяк в тумане.'],
    notes:['Заметки','Идея для поездки','Уехать на выходные к морю. Взять камеру, найти старый причал и снять рассвет.']
  };
  const mock=$('.mock'), phrase=$('#phrase'), play=$('.play'), player=$('.player');
  const controls=all('[data-example]');
  let still=reduced.matches;
  const deck=$('.deck')
  const tapes=all('.tape')
  const reel=EmblaCarousel(deck,{loop:true,align:'center',duration:28,watchFocus:false})
  const dots=tapes.map((button,i)=>{
    const dot=document.createElement('button')
    dot.type='button'
    dot.setAttribute('aria-label',button.dataset.name)
    $('.dots').append(dot)
    dot.onclick=button.onclick=()=>reel.scrollTo(i,still)
    return dot
  })
  function updateReel(initial=false) {
    const index=reel.selectedScrollSnap()
    const {name,size,note}=tapes[index].dataset
    for(const [i,tape] of tapes.entries()) {
      tape.setAttribute('aria-pressed',String(i===index))
      tape.tabIndex=i===index?0:-1
      tape.parentElement.classList.toggle('selected',i===index)
    }
    select(dots,dots[index])
    $('#now').textContent=name+' · '+size
    $('#reason').textContent=note
    if(!initial&&!still) animate(narrow.matches ? Array.from(document.querySelectorAll('.track-label > *')) : $('.track-label'),{opacity:[.28,1],transform:['translateY(7px)','translateY(0px)']},{duration:.3,ease:'easeOut'})
  }
  $('.prev').onclick=()=>reel.scrollPrev(still)
  $('.next').onclick=()=>reel.scrollNext(still)
  $('.library').addEventListener('keydown',e=>{
    if(!['ArrowLeft','ArrowRight','Home','End'].includes(e.key))return
    e.preventDefault()
    if(e.key==='Home'||e.key==='End')reel.scrollTo(e.key==='Home'?0:tapes.length-1,still)
    else if(e.key==='ArrowRight')reel.scrollNext(still)
    else reel.scrollPrev(still)
    if(e.target.closest('.deck')) deck.focus({preventScroll:true})
    if(e.target.closest('.dots')) dots[reel.selectedScrollSnap()].focus({preventScroll:true})
  })
  reel.on('select',()=>updateReel()).on('reInit',()=>updateReel(true))
  updateReel(true)
  let cue=[], time=0, duration=0, lastMark=0, sampleFrame=0, active=false, visited=false;
  function paint() {
    const current=cue.filter(item=>item.t<=time).map(item=>item.word).join(' ');
    if(phrase.textContent!==current)phrase.textContent=current;
    const label='0:'+String(Math.floor(time/1000)).padStart(2,'0');
    if($('#elapsed').textContent!==label)$('#elapsed').textContent=label;
  }
  function stop() {
    cancelAnimationFrame(sampleFrame);active=false;
    player.classList.remove('playing');$('.keyset').classList.remove('playing');
    setIcon(play,'play',time>=duration?'Повторить пример':time?'Продолжить пример':'Воспроизвести пример');
  }
  function finish() {
    time=duration;paint();stop();$('#result').textContent=phrase.textContent;
  }
  function step(now) {
    if(!active)return;
    time+=Math.min(150,now-lastMark);
    lastMark=now;
    if(time>=duration){finish();return}
    paint();
    sampleFrame=requestAnimationFrame(step);
  }
  function start(reset=true) {
    stop();visited=true;
    if(still){finish();return}
    if(reset||time>=duration)time=0;
    $('#result').textContent='';paint();
    player.classList.add('playing');$('.keyset').classList.add('playing');
    setIcon(play,'pause','Приостановить пример');
    active=true;lastMark=performance.now();sampleFrame=requestAnimationFrame(step);
  }
  function scenario(name) {
    const [title,prompt,speech]=samples[name];
    mock.dataset.scene=name;
    $('#windowTitle').textContent=title;
    $('#prompt').textContent=prompt;
    let marker=330;
    cue=speech.split(' ').map(word=>{
      const t=marker;
      marker+=180+word.length*43+(/[!.,]$/.test(word)?165:0);
      return {word,t};
    });
    duration=marker;time=0;stop();paint();
  }
  scenario('chat');
  controls.forEach(button=>button.addEventListener('click',()=>{
    select(controls,button);scenario(button.dataset.example);start();
    if(!still)animate($('.desk'),{opacity:[.15,1],transform:['translateY(8px)','translateY(0px)']},{duration:.26,ease:'easeOut'});
  }));
  play.addEventListener('click',()=>active?stop():start(false));
  $('.replay').addEventListener('click',()=>start());
  let pendingDemo=false;
  const watchPlayer=new IntersectionObserver(entries=>{
    const visible=entries[0].intersectionRatio;
    if(visible>=.47&&(pendingDemo||!visited)){pendingDemo=false;start()}
    if(!visible&&active)stop();
  },{threshold:[0,.47]});
  watchPlayer.observe(mock);
  all('[data-demo]').forEach(a=>a.addEventListener('click',e=>{
    e.preventDefault();
    const target=$('.demo-stage');
    target.scrollIntoView({block:'center',behavior:still?'instant':'smooth'});
    if(location.protocol!=='file:' && location.hash!=='#demo')history.pushState(null,'','#demo');
    controls.find(b=>b.getAttribute('aria-pressed')==='true').focus({preventScroll:true});
    const bounds=mock.getBoundingClientRect();
    if(bounds.top<innerHeight*.65&&bounds.bottom>innerHeight*.35){pendingDemo=false;start()}
    else pendingDemo=true;
  }));

  // Pixel accents are independent from the landscape and react to the visitor.
  let response=0, greeting;
  character.addEventListener('click',()=>{
    clearTimeout(greeting);
    $('.hello').textContent=['Я Лира!','Привет!','Слушаю!','Я тут!'][response++%4];
    character.classList.add('delight');
    greeting=setTimeout(()=>character.classList.remove('delight'),1950);
  });
  hero.addEventListener('pointermove',e=>{
    if(still||e.pointerType!=='mouse')return;
    const r=character.getBoundingClientRect();
    const x=(e.clientX-r.left-r.width/2)/r.width;
    const y=(e.clientY-r.top-r.height/2)/r.height;
    character.style.setProperty('--x', Math.tanh(x)*3.2+'%');
    character.style.setProperty('--y', Math.tanh(y)*3+'%');
  });
  for(let i=0;i<64;i++){
    const star=document.createElement('i');
    star.style.left=(i*43.124%100)+'%';
    star.style.top=(i*12.189%65)+'%';
    star.style.animationDelay=(-i*0.17)+'s';
    if(Math.abs(i*43.124%100-50)>26)$('.stars').append(star);
  }
  const canvas=$('#air'),ctx=canvas.getContext('2d');
  let w,h,anim=0,lastPaint=0,onScreen=true;
  const particles=Array.from({length:44},(_,i)=>({x:(i*17.571%100)/100,y:(i*19.761%100)/100,r:1+i%3,s:i%2?1:-1}));
  function resize(){
    w=hero.clientWidth;h=hero.clientHeight;
    lift();const scale=Math.min(2,devicePixelRatio||1);
    canvas.width=w*scale;canvas.height=h*scale;
    ctx.setTransform(scale,0,0,scale,0,0);drawAir(0);
  }
  function drawAir(t) {
    ctx.clearRect(0,0,w,h);
    const night=isDark();
    const unit=Math.max(2,Math.round(w/560));
    // Reflections on the water.
    particles.forEach(({x,y,r,s},i)=>{
      const px=Math.trunc(w*x+Math.sin(t*.61+i)*12*s);
      const py=Math.trunc(h*(.79+y*.205)+Math.cos(i+t*.45)*3);
      ctx.fillStyle=night?'#bceaff':i%3?'#ffffff':'#c3eeff';
      ctx.globalAlpha=.57+Math.sin(3*i+t*1.6)*.38;
      ctx.fillRect(px,py,r+1,r+1);
      if(night||i%7===0){
        ctx.globalAlpha*=.25;
        ctx.fillRect(px-r,py,r*3+1,r+1);ctx.fillRect(px,py-r,r+1,r*3+1);
      }
    });
    // Small birds with independent flapping wings.
    if(!night){
      ctx.fillStyle='#235482';ctx.globalAlpha=.78;
      for(let i=0;i<3;i++){
        const x=Math.trunc(w*(narrow.matches ? .085 : .57)+w*.03*Math.sin(t*.12)+i*unit*9);
        const y=Math.trunc(h*(narrow.matches ? .605 : .195)+Math.cos(t*1.2+i)*3+(i===1?-6:i*1.35)*unit);
        const flap=Math.sin(t*3+i*1.22)>.05?-1:0;
        ctx.fillRect(x,y,unit,unit);
        for(let side of [-1,1]){
          ctx.fillRect(x+side*unit,y-unit,unit,unit);
          ctx.fillRect(x+(side<0?-3:2)*unit,y-unit+flap*unit,2*unit,unit);
        }
      }
    }
    ctx.globalAlpha=1;
  }
  function frame(now){
    if(still||!onScreen||document.hidden){anim=0;return}
    if(now-lastPaint>40){drawAir(now/1000);lastPaint=now}
    anim=requestAnimationFrame(frame);
  }
  function runSky(){
    if(!anim&&onScreen&&!still&&!document.hidden)anim=requestAnimationFrame(frame);
  }
  function lift(){
    const offset=still?0:Math.min(hero.offsetHeight,Math.max(0,scrollY))*.105;
    hero.style.setProperty('--lift',offset+'px');
  }
  function motion(value) {
    if(still!==value||value)reel.reInit({duration:value?0:28});
    still=value;html.classList.toggle('still',value);
    html.classList.toggle('animate',!value);
    if(still){
      if(active||!visited)finish();
      drawAir(0);character.style.removeProperty('--x');character.style.removeProperty('--y');
    }else runSky();
    lift();
  }
  new IntersectionObserver(entries=>{onScreen=entries[0].isIntersecting;if(onScreen)lift();runSky()}).observe(hero);
  addEventListener('resize',resize);
  addEventListener('scroll',()=>{if(onScreen&&!still)lift()},{passive:true});
  document.addEventListener('visibilitychange',runSky);
  reduced.addEventListener('change',e=>motion(e.matches));
  const observeBands=new IntersectionObserver(entries=>{
    for(const entry of entries) if(entry.isIntersecting){
      if(!still)animate(entry.target,{opacity:[.36,1],transform:['translateY(19px)','translateY(0px)']},{duration:.52,ease:[.22,.7,.21,1]});
      observeBands.unobserve(entry.target);
    }
  },{rootMargin:'0px 0px -3% 0px'});
  all('.copy,.demo-stage,.console,.quiet-copy,.intro,.faq').forEach(section=>{
    if(section.getBoundingClientRect().top>innerHeight*.95) {
      observeBands.observe(section);
    }
  });
  resize();motion(reduced.matches);
  if(!still)animate($('.hero-copy'),{opacity:[.46,1],transform:['translateY(16px)','translateY(0px)']},{duration:.64,ease:[.2,.72,.24,1]});

})();

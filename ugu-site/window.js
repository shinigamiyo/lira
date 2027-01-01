'use strict';
(()=>{
 const mac=$('#mac'),inside=$('#inside'),pages=all('.macPages button'),themes=all('.macThemes button'),system=matchMedia('(prefers-color-scheme:dark)');
 const models=[['Parakeet v3','670 МБ','Несколько языков'],['TinyASR','35 МБ','Telegram · Диктовка на русском'],['Whisper Turbo','1,31 ГБ','Большая модель для русского'],['Whisper Tiny','104 МБ','Короткие фразы на русском'],['Whisper Base','161 МБ','Для коротких заметок'],['Whisper Small','375 МБ','Повседневная диктовка'],['Whisper Medium','946 МБ','Для более мощных Mac']];
 const initialPage=new URLSearchParams(location.search).get('panel')==='capsule'?1:0;
 const state={page:initialPage,theme:1,f5:true,key:'D',live:false,model:0,look:1,top:1,clock:true,glass:0,mic:true,access:true,input:true};
 const dark=()=>state.theme===2||state.theme===0&&system.matches;
 const icon=id=>'<svg aria-hidden="true" class="icon"><use href="#'+id+'"/></svg>';
 const mascot='<img class="macBuddy" src="logo.svg" alt="">';
 const row=(title,desc,action,symbol='mic')=>'<div class="setting">'+icon(symbol)+'<div><b>'+title+'</b><small>'+desc+'</small></div>'+action+'</div>';
 const toggle=(key,name)=>'<button role="switch" aria-label="'+name+'" aria-checked="'+state[key]+'" data-switch="'+key+'"></button>';
 const segments=(key,list)=>'<div class="segments">'+list.map((name,i)=>'<button data-group="'+key+'" data-value="'+i+'" aria-pressed="'+(state[key]===i)+'">'+name+'</button>').join('')+'</div>';
 const permissions=[['mic','Микрофон','Записывать голос во время диктовки'],['access','Управление Mac','Находить поле ввода и назначать клавишу'],['input','Ввод текста','Вставлять фразу в выбранное поле']];
 const count=()=>permissions.filter(([k])=>state[k]).length;
 const keyName=()=>state.f5?'F5':'⌃ ⌥ '+state.key;
 function home(){
  return '<div class="ribbon"><div><strong>'+(count()<3?'Настройте доступ':state.f5?'Зажмите F5 и говорите':'Удерживайте сочетание клавиш')+'</strong><p>'+(count()<3?'Откройте раздел «Разрешения».':state.live?'Текст появится прямо во время диктовки.':'Отпустите клавишу, и Угу вставит фразу в выбранное поле.')+'</p></div>'+mascot+'<button id="macKey" aria-label="Попробовать ввод">'+icon('mic')+keyName()+'</button></div>'+
  row('Клавиша микрофона на F5','Для клавиатуры Apple',toggle('f5','Клавиша микрофона на F5'))+
  row('Сочетание клавиш','Работает независимо от F5','<select id="chord" aria-label="Сочетание клавиш">'+['D','Пробел','R'].map(v=>'<option value="'+v+'" '+(state.key===v?'selected':'')+'>⌃ ⌥ '+v+'</option>').join('')+'</select>','windows')+
  row('Живая печать',state.live?'Слова появляются в поле по ходу речи':'Угу вставляет всю фразу после остановки',toggle('live','Живая печать'),'arrow')+
  row('Модель распознавания','Речь обрабатывается на этом Mac','<button data-go="3">'+models[state.model][0]+' ›</button>','search')+
  '<p class="macStatus" id="tryText" aria-live="polite">'+(count()<3?'Нужен доступ':'Нажмите '+keyName()+' в этом окне, чтобы увидеть пример')+'</p>'
 }
 function bubble(){
  return '<div class="ribbon pillBox"><div class="miniPill"></div></div>'+
  row('Капсула','Отклик на голос',segments('look',['Линза','Угу','Орбита','Капли']))+
  row('Положение','На экране Mac',segments('top',['Сверху','Снизу']),'windows')+
  row('Таймер','Показывать время записи',toggle('clock','Показывать таймер'),'check')+
  row('Тема капсулы','Авто повторяет тему окна',segments('glass',['Авто','Светлая','Графит']),'sun')
 }
 function access(){
  return '<div class="ribbon"><div><strong>'+(count()===3?'Всё настроено':'Разрешите доступ')+'</strong><p>Доступ меняется только в этом примере.</p></div>'+mascot+'<strong>'+count()+'/3</strong></div>'+permissions.map(([k,t,d],i)=>row(t,d,toggle(k,t),['mic','windows','arrow'][i])).join('')
 }
 function picker(){
  return '<p class="macStatus" aria-live="polite">В примере выбрана '+models[state.model][0]+'. Модели на устройство не скачиваются.</p><div class="modelGrid">'+models.map(([name,size,desc],i)=>'<button data-model="'+i+'" aria-pressed="'+(i===state.model)+'"><b>'+name+'</b><span>'+size+'</span><small>'+desc+'</small><em>'+(i===state.model?'✓ Выбрана':'Выбрать')+'</em></button>').join('')+'</div>'
 }
 let pill,typing;
 function sync(){
  mac.classList.toggle('dark',dark());choose(themes,state.theme);
  if(pill){
   const el=$('.miniPill');el.style.transform='translateY('+(state.top?20:-20)+'px)';
   $('.smallTime').hidden=!state.clock;
   pill.set([0,2,3,4][state.look],state.glass===2||!state.glass&&dark());
  }
 }
 function render(){
  clearInterval(typing);pill?.stop();pill=null;
  choose(pages,state.page);inside.innerHTML=[home,bubble,access,picker][state.page]();
  if(state.page===1){
   const copy=$('.lab .pearl').cloneNode(true);
   copy.querySelector('#elapsed').removeAttribute('id');copy.querySelector('span').className='smallTime';
   copy.querySelectorAll('button').forEach(b=>{b.disabled=true;b.removeAttribute('title')});
   copy.setAttribute('aria-hidden','true');$('.miniPill').append(copy);
   pill=window.mountPill($('.miniPill'),[]);
  }
  sync()
 }
 mac.addEventListener('click',e=>{
  const button=e.target.closest('button');if(!button)return;
  const d=button.dataset;
  if(themes.includes(button)){state.theme=themes.indexOf(button);sync();return}
  if(d.group){state[d.group]=+d.value;choose([...button.parentElement.children],+d.value);sync();return}
  if(button.id==='macKey'){
   if(count()<3){state.page=2;render();return}
   const words='Встретимся завтра в десять утра?'.split(' '),out=$('#tryText');let n=0;
   clearInterval(typing);out.textContent='Слушаю…';
   typing=setInterval(()=>{n++;if(state.live||n===words.length)out.textContent=words.slice(0,n).join(' ');if(n===words.length)clearInterval(typing)},245);
   return
  }
  if(d.go!=null)state.page=+d.go;
  else if(d.switch)state[d.switch]=!state[d.switch];
  else if(d.model!=null)state.model=+d.model;
  else return;
  render();
  if(d.switch||d.model!=null)inside.querySelector(d.switch?'[data-switch="'+d.switch+'"]':'[data-model="'+d.model+'"]').focus({preventScroll:true});
  if(d.go!=null&&!pages.includes(button))pages[state.page].focus({preventScroll:true});
 });
 inside.onchange=e=>{if(e.target.id==='chord'){state.key=e.target.value;render();$('#chord').focus({preventScroll:true})}};
 system.addEventListener('change',sync);
 $('#toPill').onclick=()=>{state.page=1;render()};
 $('#real').onclick=()=>{
  const img=$('#big img');img.src='media/panel-'+['home','pill','access','models'][state.page]+'-'+(dark()?'dark':'light')+'.webp';
  img.alt='Угу · '+pages[state.page].textContent;$('#big').showModal()
 };
 $('#big').onclick=()=>$('#big').close();
 render();
})();

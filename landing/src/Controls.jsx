import React,{useEffect,useRef,useState} from "react"
import {ArrowsOutSimpleIcon,MicrophoneIcon,SunIcon,MoonIcon,CheckIcon} from "@phosphor-icons/react"

// Mirror the app's two gestures. Only the onscreen key handles input.
const threshold=350
const strands=Array.from({length:18},(_,i)=>{
 const offset=i/17-.5
 const points=Array.from({length:201},(_,j)=>{
  const u=j/200
  const side=Math.sin(Math.PI*u*2)
  const dip=Math.abs(side)**1.35
  const y=100+dip*(42*Math.sin(6*Math.PI*u+offset*2.7)+17*Math.cos(14*Math.PI*u-offset*2.2)+offset*43)
  return [j*4,y.toFixed(2)]
 })
 return "M"+points.join(" ")
})

function Ripple(){
 return <svg viewBox="0 0 800 200" className="key-sound" aria-hidden="true" fill="none">
  <defs>
   <linearGradient id="timbre">
    <stop stopColor="#fdf9f9"/><stop offset=".18" stopColor="#9064e2"/>
    <stop offset=".5" stopColor="#248aff"/><stop offset=".82" stopColor="#155ed5"/>
    <stop offset="1" stopColor="#fff"/>
   </linearGradient>
  </defs>
  <g stroke="url(#timbre)" strokeWidth="1.7">{strands.map((d,i)=>
   <path key={i} d={d} style={{'--phase':-i*.068+'s'}}/>
  )}</g>
 </svg>
}

function MicKey(){
 const [state,set]=useState('idle')
 const pressed=useRef(null)
 const active=state==='holding'||state==='latched'
 const feedback={
  idle:'Нажмите клавишу на экране',
  holding:'Удерживайте, пока говорите',
  latched:'Нажмите ещё раз, чтобы закончить',
  done:'В Lira текст появится в поле'
 }
 function cancel(){
  pressed.current=null
  set(s=>s==='idle'||s==='done'?s:'idle')
 }
 useEffect(()=>{
  window.addEventListener('blur',cancel)
  document.addEventListener('visibilitychange',cancel)
  return ()=>{
   window.removeEventListener('blur',cancel)
   document.removeEventListener('visibilitychange',cancel)
  }
 },[])
 function start(id){
  if(pressed.current)return
  const stopping=state==='latched'
  pressed.current={id,time:performance.now(),stopping}
  set(stopping?'done':'holding')
 }
 function release(id){
  const down=pressed.current
  if(!down||id!==down.id)return
  pressed.current=null
  set(down.stopping||performance.now()-down.time>=threshold?'done':'latched')
 }
 function pointerStart(e){
  if(e.button!==0||!e.isPrimary||pressed.current)return
  e.currentTarget.setPointerCapture(e.pointerId)
  start(e.pointerId)
 }
 function keyboardStart(e){
  if(e.key==='Escape'){cancel();return}
  if(e.key===' '){
   e.preventDefault()
   if(!e.repeat)start(e.key)
  }
 }
 function keyboardEnd(e){
  if(e.key===' '){
   e.preventDefault()
   release(e.key)
  }
 }
 return <div className={'key-stage '+state}>
  <Ripple/>
  <button type="button" className="mic-key" aria-label="Клавиша микрофона F5" aria-pressed={active}
   aria-describedby="gesture-hint key-privacy"
   onPointerDown={pointerStart} onPointerUp={e=>release(e.pointerId)}
   onPointerCancel={cancel} onLostPointerCapture={e=>{if(pressed.current?.id===e.pointerId)cancel()}}
   onKeyDown={keyboardStart} onKeyUp={keyboardEnd} onBlur={cancel}
   onContextMenu={e=>e.preventDefault()}
   onClick={e=>{if(e.detail===0&&!pressed.current)set(active?'done':'latched')}}>
   <span className="key-face" aria-hidden="true"><MicrophoneIcon weight="regular"/><span>F5</span></span>
  </button>
  <div className="key-feedback" role="status">
   {state==='done'&&<CheckIcon weight="bold" aria-hidden="true"/>}
   {feedback[state]}
  </div>
  <div id="key-privacy">Демо без доступа к микрофону</div>
 </div>
}

export function Demo(){
 return <section id="key" className="demo" aria-labelledby="demo-title">
  <div className="demo-copy">
   <h2 id="demo-title">Достаточно одной клавиши</h2>
   <p id="gesture-hint">Поставьте курсор в поле, зажмите клавишу микрофона и говорите. Отпустите, и Lira вставит фразу целиком. Отправляете её вы.</p>
  </div>
  <MicKey/>
  <div className="demo-copy">
   <p>На MacBook и Magic Keyboard со значком микрофона на F5 включите эту клавишу в <a href="#local">настройках Lira</a>. Чтобы диктовать без удержания, нажмите один раз в начале и ещё раз в конце.</p>
   <div className="shortcut">
    <span>На любой клавиатуре</span>
    <div><kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>D</kbd></div>
   </div>
  </div>
 </section>
}

const panes=[
 ['home','Диктовка','Назначьте клавишу микрофона или выберите сочетание клавиш.'],
 ['pill','Капсула','Настройте положение, цвет и таймер капсулы.'],
 ['access','Разрешения','Проверьте доступ к микрофону и вводу текста.'],
 ['models','Модели','Посмотрите, какая модель включена и сколько места займёт другая.']
]
const themes=[['light','Светлая',SunIcon],['dark','Тёмная',MoonIcon]]
export function Tour(){
 const [page,showPage]=useState(0)
 const [tone,showTheme]=useState(0)
 const [id,title,description]=panes[page]
 const [color,name]=themes[tone]
 const image='/media/panel-'+id+'-'+color+'.webp'
 return <section className={'tour center '+color} id="local" aria-labelledby="tour-title">
  <div className="eyebrow">Приложение</div>
  <h2 id="tour-title">Настройте Lira под себя</h2>
  <div className="tour-panel">
   <div className="tour-toolbar">
    <div className="tour-tabs" role="group" aria-label="Раздел настроек">
     {panes.map(([key,label],i)=><button type="button" key={key} aria-pressed={page===i}
      onClick={()=>showPage(i)}>{label}</button>)}
    </div>
    <div className="tour-theme" role="group" aria-label="Тема окна">
     {themes.map(([key,label,Icon],i)=><button type="button" key={key}
       aria-pressed={tone===i} onClick={()=>showTheme(i)}>
       <Icon weight={tone===i?'fill':'regular'} aria-hidden="true"/>{label}
     </button>)}
    </div>
   </div>
   <p className="window-hint">Переключайте разделы и тему в верхней части окна.</p>
   <figure>
    <div className="tour-shot">
     <img width="840" height="584" alt={'Lira. '+title+'. '+name+' тема.'} src={image} loading="lazy"/>
     <div className="native-controls">
      <div className="native-tabs" role="group" aria-label="Раздел настроек">
       {panes.map(([key,label],i)=><button type="button" key={key} aria-label={label} aria-pressed={page===i}
         onClick={()=>showPage(i)}/>)}
      </div>
      <div className="native-theme" role="group" aria-label="Тема окна">
       <button type="button" aria-label="Как в системе" title="Показать текущую системную тему"
         onClick={()=>showTheme(matchMedia('(prefers-color-scheme: dark)').matches?1:0)}/>
       {themes.map(([key,label],i)=><button type="button" key={key} aria-label={label} aria-pressed={tone===i}
         onClick={()=>showTheme(i)}/>)}
      </div>
      <a className="native-help" href="#faq" aria-label="Вопросы и ответы"/>
      {page===0&&<button type="button" className="native-models" aria-label="Перейти к моделям" onClick={()=>showPage(3)}/>}
     </div>
    </div>
    <figcaption>
     <span aria-live="polite">{description}</span>
     <a href={image} target="_blank" rel="noopener"><ArrowsOutSimpleIcon aria-hidden="true"/>Увеличить</a>
    </figcaption>
   </figure>
  </div>
 </section>
}

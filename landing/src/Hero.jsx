import React,{useEffect,useRef,useState} from "react"
import {ListIcon,XIcon,CircleIcon,CopySimpleIcon,CheckIcon,ArrowUpRightIcon} from "@phosphor-icons/react"

const pages = [["demo","Диктовка"],["local","Приложение"],["models","Модели"],["install","Установка"],["faq","Вопросы"]]
export const repo = "https://github.com/shinigamiyo/lira"
export const release = repo+"/releases/tag/v0.8.4-beta.1"
export const download = repo+"/releases/download/v0.8.4-beta.1/Lira-0.8.4-beta.1-arm64.dmg"
export const covers = [["sky","Небо"],["meadow","Пейзаж"],["folder","Папка"]]
const variant = new URLSearchParams(location.search).get("v")
export const cover = covers.find(([key])=>key===variant)?.[0] || "meadow"

export function Links({onClick}){
 return pages.map(([url,label])=><a key={url} onClick={onClick} href={"#"+url}>{label}</a>)
}

function Header(){
 const [open,toggle]=useState(false), [copied,setCopy]=useState(false)
 const trigger=useRef(),box=useRef()
 const folder=cover==="folder"
 useEffect(()=>{
  if(!open)return
  box.current.querySelector('nav a[href="#demo"]')?.focus({preventScroll:true})
  const close=e=>{ if(e.key==='Escape'){toggle(false);trigger.current.focus()} }
  const away=e=>{if(!box.current.contains(e.target))toggle(false)}
  window.addEventListener("keydown",close)
  window.addEventListener("pointerdown",away)
  return ()=>{window.removeEventListener("keydown",close);window.removeEventListener("pointerdown",away)}
 },[open])
 async function copy(){
  try{
   await navigator.clipboard.writeText(location.href.split('#')[0])
   setCopy(true);setTimeout(()=>setCopy(false),1700)
  }catch{window.prompt("Скопируйте ссылку",location.href.split('#')[0])}
 }
 return <header ref={box} onBlur={e=>{if(e.relatedTarget&&!e.currentTarget.contains(e.relatedTarget))toggle(false)}}>
  {folder?<a href="#install" className="folder-status"><CircleIcon weight="fill" color="#13855c"/>Lira для Mac</a>:<a className="wordmark" href="#top">Lira</a>}
  <nav className={open?"shown":""} id="mainnav" aria-label="Разделы">
   {folder&&<a href="#top" aria-label="Lira" className="mark"><img width="28" height="28" alt="" src="/media/lira.svg"/></a>}
   <Links onClick={()=>toggle(false)}/>
   {folder&&<a href={repo}>GitHub</a>}
  </nav>
  <div className="menu-end">
   {folder?<button className="share" onClick={copy}>{copied?<CheckIcon/>:<CopySimpleIcon/>}{copied?"Скопировано":"Скопировать ссылку"}</button>:<a className="pill top-cta" href="#install">Скачать для Mac</a>}
   <button ref={trigger} aria-label={open?"Закрыть меню":"Открыть меню"} aria-expanded={open} aria-controls="mainnav" className="burger" onClick={()=>toggle(!open)}>{open?<XIcon/>:<ListIcon/>}</button>
  </div>
 </header>
}

// A single still of the real capsule, framed by a curved audio scale.
function VoiceMark(){
 return <figure className="voice-mark">
  <svg aria-hidden="true" viewBox="0 0 1440 270" preserveAspectRatio="none">
   <defs>
    <linearGradient id="signal"><stop stopColor="#88cafa" stopOpacity="0"/>
     <stop offset=".18" stopColor="#84baf1"/><stop offset=".36" stopColor="#779ded"/>
     <stop offset=".52" stopColor="#c397df"/><stop offset=".70" stopColor="#9b9fea"/>
     <stop offset=".86" stopColor="#89c4ef"/><stop offset="1" stopColor="#a9d8fa" stopOpacity="0"/>
    </linearGradient>
   </defs>
   <path d={trace} stroke="url(#signal)" strokeWidth="3" strokeLinecap="round" fill="none"/>
  </svg>
  <img src="/media/voice.webp" width="776" height="212" alt="Капсула Lira во время диктовки с волной голоса и таймером"/>
 </figure>
}
const trace=Array.from({length:201},(_,i)=>{
 const t=(i-100)/100
 const wave=(c,w)=>Math.exp(-((t-c)**2)/w)
 const volume=wave(-.61,.012)*96+wave(-.42,.006)*43+wave(-.77,.002)*41+
              wave(.43,.007)*76+wave(.61,.0035)*112+wave(.73,.014)*60
 const h=7+volume*(.27+.73*Math.sin(i*.68)**2)*(.72+.28*Math.sin(i*1.78))
 const mid=87+132*t*t
 return 'M'+(7.2*i).toFixed(1)+' '+(mid-h/2).toFixed(1)+'l'+(-t*.33*h).toFixed(1)+' '+h.toFixed(1)
}).join('')

function Pocket(){
 return <a className="pocket" href="#demo" aria-label="Попробовать клавишу диктовки">
  <div className="folder-inner">
   <img className="file black-file" alt="" src="/media/panel-home-dark.webp"/>
   <img className="file white-file" alt="" src="/media/panel-models-light.webp"/>
   <div className="file memo"><span>Диктовка</span><p>Клавиша микрофона<br/>или ⌃ ⌥ D</p></div>
   <img className="paper" src="/media/pocket.webp" alt=""/>
   <span className="pocket-action">Посмотреть демо <ArrowUpRightIcon weight="bold"/></span>
  </div>
 </a>
}

export function Hero(){
 const folder=cover==="folder",meadow=cover==="meadow"
 return <section id="top" className={"hero "+cover}>
  <img fetchPriority="high" src={"/media/"+(folder?'blue':cover)+".webp"} alt="" className="backdrop"/>
  <Header/>
  <div className="hero-copy">
   {meadow?<span className="app-badge"><img src="/media/lira.svg" width="20" height="20" alt=""/>Голосовой ввод для macOS</span>:!folder&&<div className="eyebrow">Голосовой ввод для Mac</div>}
   {folder?<h1>Зачем набирать текст?<br/>Просто скажите.</h1>:<h1>Говорите как обычно.<br/><span>Lira печатает за вас.</span></h1>}
   <p>{folder?"Голосовой ввод на Mac без интернета.":<>Голос превращается в текст прямо на Mac. <br/>После загрузки модели интернет не нужен.</>}</p>
   <div className="actions">
    {folder?<a className="pill" href="#install">Скачать для Mac</a>:<a className="pill" href="#demo">{meadow?"Посмотреть демо":"Как это работает"}</a>}
    {cover==="sky"&&<a className="pill outline" href={repo}>GitHub</a>}
   </div>
  </div>
  {folder?<Pocket/>:!meadow&&<VoiceMark/>}
 </section>
}

import React,{useEffect,useRef,useState} from "react"
import {ListIcon,XIcon} from "@phosphor-icons/react"

import {repo} from "./release"

const pages = [["demo","Диктовка"],["local","Приложение"],["models","Модели"],["install","Установка"],["faq","Вопросы"]]

function Links({onClick}){
 return pages.map(([url,label])=><a key={url} onClick={onClick} href={"#"+url}>{label}</a>)
}

function Header(){
 const [open,toggle]=useState(false)
 const trigger=useRef(),box=useRef()
 useEffect(()=>{
  if(!open)return
  box.current.querySelector('nav a[href="#demo"]')?.focus({preventScroll:true})
  const close=e=>{ if(e.key==='Escape'){toggle(false);trigger.current.focus()} }
  const away=e=>{if(!box.current.contains(e.target))toggle(false)}
  window.addEventListener("keydown",close)
  window.addEventListener("pointerdown",away)
  return ()=>{window.removeEventListener("keydown",close);window.removeEventListener("pointerdown",away)}
 },[open])
 return <header ref={box} onBlur={e=>{if(e.relatedTarget&&!e.currentTarget.contains(e.relatedTarget))toggle(false)}}>
  <a className="wordmark" href="#top">Lira</a>
  <nav className={open?"shown":""} id="mainnav" aria-label="Разделы">
   <Links onClick={()=>toggle(false)}/>
  </nav>
  <div className="menu-end">
   <a className="pill top-cta" href="#install" onClick={()=>toggle(false)}>Скачать для Mac</a>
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

export function Hero(){
 return <section id="top" className="hero sky">
  <img fetchPriority="high" src="/media/sky.webp" alt="" className="backdrop"/>
  <Header/>
  <div className="hero-copy">
   <div className="eyebrow">Голосовой ввод для Mac</div>
   <h1>Говорите как обычно.<br/><span>Lira печатает за вас.</span></h1>
   <p>Голос превращается в текст прямо на Mac. <br/>После загрузки модели интернет не нужен.</p>
   <div className="actions">
    <a className="pill" href="#demo">Как это работает</a>
    <a className="pill outline" href={repo}>GitHub</a>
   </div>
  </div>
  <VoiceMark/>
 </section>
}

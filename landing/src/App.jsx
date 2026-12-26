import React,{useEffect,useState} from "react"
import {Hero,Links,covers,cover,repo,download,release} from "./Hero"
import {Motion} from './Motion'
import {Demo,Models,Tour} from "./Demo"
import {PlusIcon,MinusIcon,ArrowUpIcon,ArrowUpRightIcon,GithubLogoIcon,AppleLogoIcon} from "@phosphor-icons/react"

const faq=[
 ["Будет ли Lira работать без интернета?","Да. При первом запуске скачайте одну из моделей. Дальше распознавание работает прямо на Mac, даже в авиарежиме."],
 ["Что происходит с голосом и текстом?","Lira обрабатывает звук в оперативной памяти и не сохраняет аудиозапись. Последнюю фразу можно скопировать из меню до следующей диктовки или выхода. У приложения, куда вы вставляете текст, могут быть свои настройки синхронизации."],
 ["Можно диктовать, не удерживая клавиши?","Да. Коротко нажмите клавишу микрофона или Control + Option + D. Нажмите ещё раз, когда договорите. По умолчанию Lira вставит весь текст в выбранное поле. Отправляете его вы."],
 ["Почему F5 не запускает Lira?","Lira распознаёт сигнал клавиши диктовки на клавиатурах Apple со значком микрофона. Обычная F5 сохраняет свою функцию. Откройте настройки Lira, проверьте назначение в разделе «Диктовка» и доступ к управлению Mac в разделе «Разрешения». Можно также использовать Control + Option + D."],
 ["Что делать, если текст не вставился?","Откройте меню Lira и выберите «Скопировать последний текст». Перейдите в нужное поле и вставьте фразу. Затем проверьте доступ Lira в разделе «Универсальный доступ» в системных настройках."],
 ["Где поменять вид капсулы?","Нажмите значок Lira в строке меню Mac. В разделе «Тема капсулы» выберите «Светлая», «Графит» или «Авто». Таймер и положение можно изменить в настройках капсулы."],
 ["Почему macOS блокирует запуск?","У этой беты пока нет сертификата Developer ID и нотариальной проверки Apple. Оставьте защиту включённой. Можно дождаться проверенной версии или собрать приложение из исходников на GitHub."]
]
function FAQ(){
 const [active,set]=useState(1)
 return <section id="faq" className="faq section center">
  <div className="eyebrow">Вопросы и ответы</div>
  <h2>Перед первой диктовкой</h2>
  <div className="accordions">{faq.map(([q,a],i)=>{
    const open=active===i,Icon=open?MinusIcon:PlusIcon
    return <article key={q}>
     <h3><button aria-expanded={open} aria-controls={'answer'+i} onClick={()=>set(open?-1:i)}>{q}<Icon weight="bold"/></button></h3>
     <p id={'answer'+i} hidden={!open}>{a}</p>
    </article>
   })}</div>
 </section>
}

function Install(){
 return <div className="closing">
  <section id="install" className="install center">
   <div className="eyebrow">Lira 0.8.4-beta.1</div>
   <h2>Скачать Lira для Mac</h2>
   <p>Подойдёт Mac с чипом Apple M1 или новее и macOS 15.4 или новее. В этой бете пока прежний дизайн настроек.</p>
   <div className="warning">Бета без сертификата Developer ID и нотариальной проверки Apple. macOS может заблокировать запуск.</div>
   <div className="actions">
    <a className="pill" href={download}><AppleLogoIcon weight="fill" size="1.25em"/>Скачать для Mac</a>
    <a className="pill outline" href={repo}><GithubLogoIcon weight="fill" size="1.25em"/>GitHub</a>
   </div>
   <a className="under" href={repo+"/blob/main/SECURITY.md#как-сверить-образ"}>Как проверить файл</a>
  </section>
  <footer>
   <div className="foot-intro"><h3>Как появилась Lira</h3><a href="https://bolshakov-ai.vercel.app/cases/lira-mac" className="pill">Читать историю <ArrowUpRightIcon/></a></div>
   <div className="foot-links">
    <div><small>Приложение</small><Links/></div>
    <div><small>Разработка</small><a href={repo}>GitHub</a><a href={release}>Что нового</a><a href={repo+"#build"}>Сборка из кода</a><a href={repo+"/blob/main/LICENSE"}>Лицензия MIT</a></div>
    <div><small>Обложки</small>{covers.map(([key,title])=><a key={key} href={key==='sky'?'/':'/?v='+key} aria-current={key===cover?"page":undefined}>{title}</a>)}</div>
    <div><small>Автор</small><a href="https://bolshakov-ai.vercel.app/">Владимир Большаков <ArrowUpRightIcon/></a><a href="#top">Наверх <ArrowUpIcon/></a></div>
   </div>
   <div className="foot-logo" aria-hidden="true">Lira</div>
  </footer>
 </div>
}

export function App(){
 useEffect(()=>{
  if(location.hash) requestAnimationFrame(()=>document.getElementById(location.hash.slice(1))?.scrollIntoView({behavior:"instant"}))
  const motion=matchMedia("(prefers-reduced-motion: reduce)")
  const coverPhoto=document.querySelector('.meadow .backdrop, .folder .backdrop')
  if(!coverPhoto)return
  let frame=0
  function sync(){
   frame=0
   const reduce=motion.matches
   coverPhoto.style.transform=reduce?'none':'translateY('+Math.min(innerHeight*.065,scrollY*.09)+'px)'
  }
  function update(){if(!frame)frame=requestAnimationFrame(sync)}
  update();window.addEventListener('scroll',update,{passive:true});window.addEventListener('resize',update);motion.addEventListener('change',update)
  return ()=>{cancelAnimationFrame(frame);window.removeEventListener('scroll',update);window.removeEventListener('resize',update);motion.removeEventListener('change',update)}
 },[])
 return <><main>
  <Hero/>
  <Motion/><Demo/><Tour/><Models/><FAQ/>
 </main><Install/></>
}

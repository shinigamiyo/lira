import React,{useEffect,useState} from "react"
import {Hero} from "./Hero"
import {repo,download,release,version} from "./release"
import {Motion} from './Motion'
import {Demo,Models,Tour} from "./Demo"
import {PlusIcon,MinusIcon,ArrowUpIcon,ArrowUpRightIcon,GithubLogoIcon,AppleLogoIcon} from "@phosphor-icons/react"

const faq=[
 ["Будет ли Lira работать без интернета?","Да. При первом запуске скачайте одну из моделей. Дальше распознавание работает прямо на Mac, даже в авиарежиме."],
 ["Что происходит с голосом и текстом?","Lira обрабатывает звук в оперативной памяти и не сохраняет аудиозапись. Последнюю фразу можно скопировать из меню до замены новой фразой или выхода. В настройках «Диктовка» её можно удалить. При вставке через ⌘V текст временно попадает в системный буфер обмена. Менеджеры буфера могут сохранить копию."],
 ["Можно диктовать, не удерживая клавиши?","Да. Коротко нажмите клавишу микрофона или Control + Option + D. Нажмите ещё раз, когда договорите. По умолчанию Lira вставит весь текст в выбранное поле. Отправляете его вы."],
 ["Почему F5 не запускает Lira?","Lira распознаёт сигнал клавиши диктовки на клавиатурах Apple со значком микрофона. Обычная F5 сохраняет свою функцию. Откройте настройки Lira, проверьте назначение в разделе «Диктовка» и доступ к управлению Mac в разделе «Разрешения». Можно также использовать Control + Option + D."],
 ["Что делать, если текст не вставился?","Откройте меню Lira и выберите «Скопировать последний текст». Перейдите в нужное поле и вставьте фразу. Затем проверьте доступ Lira в разделе «Универсальный доступ» в системных настройках."],
 ["Где поменять вид капсулы?","В настройках Lira откройте «Капсула». Выберите тему, положение на экране и включите или скройте таймер."],
 ["Как установить Lira?","Откройте скачанный образ и перетащите Lira в «Программы». Запустите Lira и откройте настройки через значок в строке меню. В разделе «Модели» скачайте одну модель, затем проверьте доступ к микрофону и вводу текста в «Разрешениях»."],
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
   <div className="eyebrow">Lira {version}</div>
   <h2>Скачать Lira для Mac</h2>
   <p>Для Mac с чипом Apple Silicon и macOS 15.4 или новее. При первом запуске скачайте одну из моделей.</p>
   <div className="warning">macOS может заблокировать запуск. У этой беты пока нет подписи Developer ID и нотариальной проверки Apple.</div>
   <div className="actions">
    <a className="pill" href={download}><AppleLogoIcon weight="fill" size="1.25em"/>Скачать для Mac</a>
    <a className="pill outline" href={repo}><GithubLogoIcon weight="fill" size="1.25em"/>GitHub</a>
   </div>
   <a className="under" href={repo+"/blob/main/SECURITY.md#как-сверить-образ"}>Как проверить файл</a>
  </section>
  <footer>
   <div className="foot-links">
    <div><small>Помощь</small>
     <a href="#key">Как диктовать</a>
     <a href="#models">Выбор модели</a>
     <a href="#faq">Вопросы и ответы</a>
    </div>
    <div><small>Проект</small>
     <a href={release}>Что нового</a>
     <a href={repo}>Исходный код</a>
     <a href={repo+"/issues"}>Сообщить об ошибке</a>
    </div>
   </div>
   <div className="foot-credit">
    <a href="https://bolshakov-ai.vercel.app/">Разработал Владимир Большаков</a>
    <a href="https://bolshakov-ai.vercel.app/cases/lira-mac">Как появилась Lira <ArrowUpRightIcon aria-hidden="true"/></a>
    <a href="#top">Наверх <ArrowUpIcon aria-hidden="true"/></a>
   </div>
   <div className="foot-logo" aria-hidden="true">Lira</div>
  </footer>
 </div>
}

// Keep links from the original site and published release notes usable.
const oldAnchors = new Map([
 ['settings','local'], ['privacy','faq'], ['model-info','models'],
 ['download','install'], ['mac','install'], ['questions','faq']
])
export function App(){
 useEffect(()=>{
  let frame
  function followHash(){
   const key=location.hash.slice(1)
   if(!key)return
   cancelAnimationFrame(frame)
   frame=requestAnimationFrame(()=>document.getElementById(oldAnchors.get(key)||key)?.scrollIntoView({behavior:"instant"}))
  }
  followHash()
  const legacy=()=>{if(oldAnchors.has(location.hash.slice(1)))followHash()}
  window.addEventListener("hashchange",legacy)
  return ()=>{window.removeEventListener("hashchange",legacy);cancelAnimationFrame(frame)}
 },[])
 return <><main>
  <Hero/>
  <Motion/><Demo/><Tour/><Models/><FAQ/>
 </main><Install/></>
}

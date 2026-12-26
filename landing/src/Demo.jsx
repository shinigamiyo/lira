import React from "react"
export {Demo,Tour} from "./Controls"

const catalog=[
 ["Parakeet v3","670 МБ","Для диктовки на нескольких языках"],
 ["Whisper Turbo","1,31 ГБ","Для длинных текстов на мощном Mac"],
 ["Whisper Tiny","104 МБ","Занимает меньше всего места"],
 ["Whisper Base","161 МБ","Для коротких заметок"],
 ["Whisper Small","375 МБ","Для повседневной диктовки на русском"],
 ["Whisper Medium","946 МБ","Для сложных фраз на мощном Mac"]
]

export function Models(){
 return <section id="models" className="section center models">
  <div className="eyebrow">Модели</div>
  <h2>С какой модели начать?</h2>
  <p>Если часто переходите с русского на английский, попробуйте Parakeet v3. Если на диске мало места, начните с Whisper Tiny.</p>
  <ul className="library">
   {catalog.map(([name,size,help])=><li key={name}>
    <h3>{name}</h3>
    <span>{size}</span>
    <p>{help}</p>
   </li>)}
  </ul>
  <p className="fineprint">В Lira откройте «Модели» и нажмите «Скачать». После загрузки выбранная модель работает без интернета.</p>
 </section>
}

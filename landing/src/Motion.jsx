import React,{useEffect,useRef,useState} from 'react'
import {ArrowCounterClockwiseIcon,PauseIcon,PlayIcon} from '@phosphor-icons/react'

const source=()=>matchMedia('(max-width: 760px)').matches
 ? '/media/lira-small.mp4'
 : '/media/lira-mac.mp4'
const still='/media/mac-poster.webp'
const first='/media/keyboard-poster.webp'
const labels={
  ready:'Посмотреть диктовку на Mac',
  playing:'Приостановить анимацию',
  paused:'Продолжить анимацию',
  ended:'Посмотреть ещё раз'
}

// Only the frame follows the scroll. The film keeps its own timing, so a
// trackpad or a flick on a phone cannot skip the key press or race the cut.
export function Motion(){
 const wrap=useRef(),film=useRef(),intent=useRef('auto')
 const [state,set]=useState('ready')
 const [poster,showPoster]=useState(()=>matchMedia('(prefers-reduced-motion: reduce)').matches?still:first)
 const [failed,fail]=useState(false)
 useEffect(()=>{
  if(failed)return
  const area=wrap.current,video=film.current
  const quiet=matchMedia('(prefers-reduced-motion: reduce)')
  let tick=0,dead=false,near=false,arrival=-1
  const follow=()=>{
   tick=0
   const box=area.getBoundingClientRect()
   const visible=Math.min(innerHeight,box.bottom)-Math.max(0,box.top)
   const part=visible/Math.min(innerHeight,box.height)
   const progress=Math.max(0,Math.min(1,(innerHeight-box.top)/Math.min(innerHeight*.8,box.height)))
   const tween=quiet.matches?1:1-(1-progress)**3
   if(arrival!==tween){
    arrival=tween
    area.style.setProperty('--arrival',tween)
   }
   if(document.hidden||part<.18){
    video.pause()
    near=false
    return
   }
   if(near||part<.52||intent.current!=='auto'||quiet.matches||video.ended)return
   near=true
   if(!video.hasAttribute('src'))video.src=source()
   video.play().catch(e=>{
    if(dead||e.name==='AbortError')return
    intent.current='manual'
    showPoster(still)
    set('paused')
   })
  }
  const schedule=()=>{if(!tick)tick=requestAnimationFrame(follow)}
  const visibility=()=>{
   if(document.hidden){video.pause();near=false}
   else schedule()
  }
  const motion=()=>{
   showPoster(quiet.matches?still:first)
   if(quiet.matches){
    video.pause()
    video.removeAttribute('src')
    video.load()
    intent.current='auto'
    near=false
    set('ready')
   }
   schedule()
  }
  follow()
  window.addEventListener('scroll',schedule,{passive:true})
  window.addEventListener('resize',schedule)
  document.addEventListener('visibilitychange',visibility)
  quiet.addEventListener('change',motion)
  return ()=>{
   dead=true
   cancelAnimationFrame(tick)
   window.removeEventListener('scroll',schedule)
   window.removeEventListener('resize',schedule)
   document.removeEventListener('visibilitychange',visibility)
   quiet.removeEventListener('change',motion)
   video.pause()
  }
 },[failed])
 function toggle(){
  const v=film.current
  if(v.paused||v.ended){
   if(!v.hasAttribute('src'))v.src=source()
   if(v.ended)v.currentTime=0
   intent.current='auto'
   v.play().catch(e=>{
    if(e.name!=='AbortError'){intent.current='manual';set('paused')}
   })
  }else{
   intent.current='manual'
   v.pause()
   set('paused')
  }
 }
 const Icon=state==='ended'?ArrowCounterClockwiseIcon:state==='playing'?PauseIcon:PlayIcon
 return <section id="demo" className="motion" ref={wrap} aria-label="Как работает диктовка">
  <div className={'film-frame '+state}>
   {failed?<img src={still} alt="Раздел «Диктовка» в Lira на MacBook"/>:<>
    <video ref={film} poster={poster} width="1600" height="900" playsInline muted preload="none"
     aria-hidden="true" disablePictureInPicture
     onPlaying={()=>set('playing')} onEnded={()=>{intent.current='done';set('ended')}}
     onPause={e=>{if(!e.currentTarget.ended&&e.currentTarget.hasAttribute('src'))set('paused')}}
     onError={()=>fail(true)}/>
    <button className="film-action" type="button" aria-label={labels[state]} aria-describedby="gesture-hint" onClick={toggle}>
     <span><Icon weight={state==='ended'?'bold':'fill'} aria-hidden="true"/></span>
    </button>
   </>}
  </div>
 </section>
}

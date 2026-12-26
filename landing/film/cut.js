import {machine} from './device.js'
import {laptop} from './mac.js'
import {drawDisplay} from './desktop.js'
export function compose(W,H,x,TL,p,mix,flowers,logo,settings){
 const screen=document.createElement('canvas');screen.width=1920;screen.height=1216
 const rig=machine(W,H,logo,TL,p,mix),draw=drawDisplay(screen,TL,p,mix,flowers,settings,logo)
 const mac=laptop(W,H,TL,p,mix,screen)
 const centerX=W/2,centerY=H/2
 const defocus=document.createElement('canvas');defocus.width=W;defocus.height=H
 const lens=defocus.getContext('2d')
 function studio(pull,close,open,t){
  x.save()
  const sky=x.createLinearGradient(0,0,W*.23,H)
  sky.addColorStop(0,'#b7d6fa');sky.addColorStop(.49,'#f8fcff');sky.addColorStop(.81,'#eff6ff');sky.addColorStop(1,'#c6daed')
  x.fillStyle=sky;x.fillRect(0,0,W,H)
  x.translate(centerX+14*sin(t*.73),.887*H)
  x.scale(W*.39,H*.077)
  const shade=x.createRadialGradient(0,0,.12,0,0,1)
  shade.addColorStop(0,'#1d376648');shade.addColorStop(.46,'#4166a72b');shade.addColorStop(1,'#26457c00')
  x.globalAlpha=open;x.fillStyle=shade;x.fillRect(-1,-1,2,2)
  x.restore()
 }
 return t=>{
  const mixIn=p(t,TL.silk.enter,TL.silk.full)
  if(mixIn<1){
   const f=1.038+.013*sin(t*1.25)+.12*p(t,TL.s1.release,TL.s1.out)
   x.save();x.translate(centerX,centerY);x.scale(f,f)
   x.drawImage(flowers,-centerX-9*sin(t*1.21),-centerY-6*sin(t*.88),W,H);x.restore()
   x.drawImage(rig(t),0,0)
  }
  if(mixIn===0)return
  draw(t)
  const {image,open,close,pull}=mac(t)
  x.save();x.globalAlpha=mixIn
  if(mixIn===1)studio(pull,close,open,t)
  x.drawImage(image,0,0)
  // Focus plane tracks the mic key, the neighbouring keys fall out of focus.
  if(close>.65){
    const blur=p(close,.65,1)
    lens.save()
    lens.clearRect(0,0,W,H)
    lens.filter='blur('+(5.5*blur)+'px)';lens.drawImage(image,0,0)
    lens.filter='none'
    lens.globalCompositeOperation='destination-in'
    const coc=lens.createRadialGradient(centerX,centerY,0,centerX,centerY,H*.9)
    coc.addColorStop(0,'#0000');coc.addColorStop(.37,'#0000');coc.addColorStop(.76,'#000b');coc.addColorStop(1,'#000')
    lens.fillStyle=coc;lens.fillRect(0,0,W,H)
    lens.restore();x.drawImage(defocus,0,0)
  }
  x.restore()
 }
}
const {sin}=Math

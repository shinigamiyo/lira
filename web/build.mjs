import fs from 'node:fs'
import {build} from 'esbuild'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('.',import.meta.url)))
const read = (file)=>fs.readFileSync(file,'utf8')
const write = (file,data)=>fs.writeFileSync(file,data)
const icons={again:'rotate-ccw',moon:'moon',sun:'sun',ok:'check',down:'arrow-down',chat:'message-circle',mail:'mail',note:'sticky-note',mic:'mic',cross:'x',pause:'pause','timer-icon':'timer'}
for(const name of ['arrow-left','arrow-right','github','arrow-up-right','panel-top','panel-bottom']) icons[name]=name
const defs=Object.entries(icons).map(([id,name])=>{
    const body=read('node_modules/lucide-static/icons/'+name+'.svg').split(/<svg[^>]*>/)[1].split('</svg>')[0]
    return '<symbol id="'+id+'" viewBox="0 0 24 24">'+body.trim()+'</symbol>'
}).join('\n')
const copy={
    'Parakeet v3':['Для нескольких языков. Подойдёт, если в русской фразе часто встречаются английские слова.','#d6f1ff','#3185e5'],
    'Whisper Tiny':['Самая компактная. Для недлинных русских фраз, когда на диске мало места.','#f7fcff','#6f9cb4'],
    'Whisper Base':['Для коротких сообщений и заметок на русском. Попробуй на Mac с небольшим объёмом памяти.','#b6dafb','#285fc6'],
    'Whisper Small':['Для повседневной диктовки на русском. Средний размер среди моделей Whisper в Lira.','#e0ebf4','#2c658d'],
    'Whisper Medium':['Для русской диктовки на более мощном Mac. Проверь, комфортна ли тебе задержка.','#f5fbff','#518bdb'],
    'Whisper Turbo':['Самая большая в каталоге. Попробуй для русского текста, если есть запас памяти.','#9edfff','#17538f']
}
const models=JSON.parse(read('../Models.json')).map(m=>{
    const segment=m.id.split('-')[1]
    const name=m.id.startsWith('parakeet')?'Parakeet v3':'Whisper '+segment[0].toUpperCase()+segment.slice(1)
    const bytes=m.files.reduce((sum,f)=>sum+f.bytes,0)
    const size=bytes>=1e9?(bytes/1e9).toFixed(2).replace('.',',')+' ГБ':Math.round(bytes/1e6)+' МБ'
    return {name,size}
})
if(models.length!==6)throw Error('Проверьте каталог Lira')
function tape({name,size},index){
    const [reason,paper,dye]=copy[name]
    return '<div class="slide" role="group" aria-roledescription="модель" aria-label="'+(index+1)+' из 6">'+
      '<button class="tape" type="button" aria-label="'+name+', '+size+'" data-name="'+name+'" data-size="'+size+'" data-note="'+reason+'" style="--label:'+paper+';--stripe:'+dye+'">'+
      '<span class="fasteners" aria-hidden="true"><i></i><i></i><i></i><i></i></span>'+
      '<span class="sticker" aria-hidden="true"><span class="heading"><span class="tape-no">0'+(index+1)+'</span><b>'+name+'</b></span>'+
      '<span class="stripe"></span><span class="spools"><i></i><span class="tape-track"></span><i></i></span>'+
      '<span class="spec"><b>Lira</b><span>'+size+'</span></span></span>'+
      '<span class="housing" aria-hidden="true"><i></i><i></i><i></i><i></i></span></button></div>'
}
const sequence=[0,2,3,4,5,1]
const release=JSON.parse(read('../packaging/release.json'))
const {repository,tag,asset}=release
if(!/^v[0-9][0-9.a-z-]+$/.test(tag)||!/^Lira-[0-9.a-z-]+-arm64\.dmg$/.test(asset)||
   !/^https:\/\/github\.com\/[\w.-]+\/[\w.-]+$/.test(repository)) throw Error('Проверьте параметры выпуска')
const doc=read('page.html').replace('<!-- ICONS -->',defs)
     .replaceAll('{{REPO}}',repository)
     .replaceAll('{{DMG}}',repository+'/releases/download/'+tag+'/'+asset)
     .replaceAll('{{RELEASE}}',repository+'/releases/tag/'+tag)
     .replace('<!-- TAPES -->',sequence.map((id,i)=>tape(models[id],i)).join('\n'))
     .replaceAll('<svg><use','<svg aria-hidden="true"><use')
for (const [,id] of doc.matchAll(/href="#([^"]+)"/g)) if(!doc.includes('id="'+id+'"'))throw Error('Нет цели '+id)
write('public/index.html',doc)
const lic=['motion','motion-dom','motion-utils','framer-motion'].map(dep=>[dep,'node_modules/'+dep+'/LICENSE.md'])
lic.push(['Embla 8.6.0','licenses/embla.txt'],['Lucide','node_modules/lucide-static/LICENSE'],['tslib','node_modules/tslib/LICENSE.txt'],['Press Start 2P','node_modules/@fontsource/press-start-2p/LICENSE'])
write('public/assets/licenses.txt',lic.map(([dep,path])=>dep+'\n'+read(path).replace(/\r\n/g,'\n')).join('\n\n'))
fs.copyFileSync('node_modules/@fontsource/press-start-2p/files/press-start-2p-latin-400-normal.woff2','public/assets/pixel.woff2')
await build({entryPoints:['page.js'],bundle:true,minify:true,format:'iife',target:'safari15',outfile:'public/lira.js',legalComments:'inline'})

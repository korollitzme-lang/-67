const orderUI=document.createElement('dialog')
orderUI.id='arena37'
orderUI.setAttribute('aria-label','По порядку')
orderUI.innerHTML=`<div class="shell37"><div class="game37">
<div class="top37"><button id="exit37" aria-label="В меню" title="В меню">×</button><div class="title37"><small id="branch37"></small><b>По порядку</b></div><strong id="clock37">00:00</strong><button id="undo37" title="Отменить ход" aria-label="Отменить ход"><svg viewBox="0 0 24 24" width="23" height="23" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M9 5L3 11l6 6M4 11h10q7 0 7 8"/></svg></button></div>
<div class="hint37" id="hint37"></div>
<div id="tiles37"></div>
<div id="actions37"><button id="orderDone" hidden>✓　ГОТОВО</button><button id="again37" hidden>Ещё раз</button><button id="restart37" hidden>↻ Начать заново</button></div>
<div id="out37" hidden><div id="save37" role="status"></div><details id="corrections37"><summary>Разбор ошибок</summary><div id="mistakes37"></div></details></div></div>
<section id="topList37" aria-label="Таблица лидеров"><div class="heading37"><strong>🏆 Топ-10 · <span id="topBranch37"></span></strong><button id="refresh37" aria-label="Обновить рейтинг">↻</button></div>
<table><thead><tr><th>№</th><th>Игрок</th><th>Баллы</th><th>Время</th><th>Ошибки</th></tr></thead><tbody id="results37"></tbody></table>
<div id="rankStatus37" role="status"></div></section>
</div>`
document.body.append(orderUI)
let generation37=0,chosen37=null,history37=[],pointer37=null
const board37=$('tiles37')
function time37(){seconds=Math.floor((Date.now()-startedAt)/1000);$('clock37').textContent=fmt(seconds)}
function clearPointer37(){pointer37?.ghost?.remove();pointer37?.target?.classList.remove('target37');pointer37=null}
function choose37(i){
 if(!playing||!orderUI.open)return
 if(chosen37!==null)return swap37(chosen37,i)
 chosen37=i;board37.children[i].setAttribute('aria-pressed','true')
}
function swap37(a,b,undo=false){
 if(!playing)return
 if(chosen37!==null)board37.children[chosen37].setAttribute('aria-pressed','false')
 chosen37=null
 if(a===b)return
 if(!undo)history37.push([a,b])
 $('undo37').disabled=!history37.length
 ;[layoutOrder[a],layoutOrder[b]]=[layoutOrder[b],layoutOrder[a]]
 for(const [to,from] of [[a,b],[b,a]]){
  const dest=board37.children[to],src=board37.children[from],pic=dest.querySelector('img')
  pic.src=ranks[layoutOrder[to]].img
  if(!matchMedia('(prefers-reduced-motion: reduce)').matches&&pic.animate){
   const r=dest.getBoundingClientRect(),t=src.getBoundingClientRect()
   pic.getAnimations().forEach(x=>x.cancel())
   pic.animate([{transform:'translate('+(t.left-r.left)+'px,'+(t.top-r.top)+'px)',opacity:.65},{transform:'none',opacity:1}],{duration:135,easing:'ease-out'})
  }
 }
}
function draw37(){
 board37.replaceChildren()
 layoutOrder.forEach((v,i)=>{
  const el=document.createElement('button')
  el.setAttribute('aria-label','Позиция '+(i+1));el.setAttribute('aria-pressed','false')
  el.innerHTML='<span>'+(i+1)+'</span><img draggable="false" alt="" src="'+ranks[v].img+'">'
  el.onpointerdown=e=>{
   if(!playing||pointer37||e.button!==0)return
   el.setPointerCapture(e.pointerId)
   pointer37={id:e.pointerId,x:e.clientX,y:e.clientY,i}
  }
  el.onpointermove=e=>{
   const p=pointer37;if(!p||p.id!==e.pointerId)return
   if(!p.ghost){
    if(Math.hypot(e.clientX-p.x,e.clientY-p.y)<9)return
    p.ghost=el.querySelector('img').cloneNode();p.ghost.className='ghost37';orderUI.append(p.ghost)
   }
   p.ghost.style.left=e.clientX+'px';p.ghost.style.top=e.clientY+'px'
   p.target?.classList.remove('target37')
   p.target=document.elementFromPoint(e.clientX,e.clientY)?.closest('#tiles37 button')
   p.target?.classList.add('target37')
  }
  el.onpointerup=e=>{
   const p=pointer37;if(!p||p.id!==e.pointerId)return
   const dest=document.elementFromPoint(e.clientX,e.clientY)?.closest('#tiles37 button')
   clearPointer37()
   if(!dest)return
   if(p.ghost||dest!==el)swap37(i,Array.from(board37.children).indexOf(dest))
   else choose37(i)
  }
  el.onlostpointercapture=el.onpointercancel=e=>{if(pointer37?.id===e.pointerId)clearPointer37()}
  el.onclick=e=>{if(!e.detail)choose37(i)}
  board37.append(el)
 })
}
function timeout37(p){return Promise.race([p,new Promise((_,reject)=>setTimeout(()=>reject(Error('timeout')),8000))])}
async function orderStart(){
 if(busy||playing)return
 const token=++generation37
 busy=true;setControls();roundId=null;history37=[];chosen37=null;score=errors=seconds=0
 $('branch37').textContent=serviceBranch==='navy'?'ВМФ':'Сухопутные'
 $('clock37').textContent='00:00';$('hint37').textContent='Перемешиваем погоны…'
 $('restart37').hidden=true;$('undo37').disabled=true;$('again37').hidden=$('out37').hidden=$('orderDone').hidden=true
 $('corrections37').open=false;loadTop37(true)
 board37.replaceChildren()
 if(!orderUI.open)orderUI.showModal()
 orderUI.scrollTop=0
 try{
  const d=await timeout37(api('start',{mode:'order',branch:serviceBranch,count:ranks.length}))
  if(token!==generation37)return
  if(!d?.id||!Array.isArray(d.questions)||d.questions.length!==ranks.length||new Set(d.questions).size!==ranks.length||!d.questions.every(x=>Number.isInteger(x)&&x>=0&&x<ranks.length))throw Error()
  roundId=d.id;layoutOrder=d.questions.slice()
 }catch{
  if(token!==generation37)return
  layoutOrder=seededOrder(randomSeed())
 }
 busy=false;playing=true;locked=false;setControls()
 $('hint37').textContent=(roundId?'':'Тренировка · ')+'От младшего к старшему'
 draw37();$('orderDone').hidden=false;$('restart37').hidden=false
 startedAt=Date.now();clearInterval(timer);timer=setInterval(time37,150)
}
function orderStop(){
 generation37++;clearPointer37();clearInterval(timer);playing=false;busy=false;locked=true;roundId=null
 orderUI.close();setControls();$('openOrder').focus({preventScroll:true})
}
orderUI.oncancel=e=>{e.preventDefault();orderStop()}
$('exit37').onclick=orderStop
$('undo37').onclick=()=>{if(history37.length)swap37(...history37.pop(),true)}
$('again37').onclick=orderStart
$('restart37').onclick=()=>{if(busy||!playing)return;generation37++;clearPointer37();clearInterval(timer);playing=false;locked=true;roundId=null;orderStart()}
$('orderDone').onclick=async()=>{
 if(!playing||busy||mode!=='order')return
 const token=generation37,order=layoutOrder.slice(),branch=serviceBranch
 time37();clearPointer37();clearInterval(timer);playing=false;busy=true;setControls()
 let mistakes=[]
 order.forEach((v,i)=>{
  let el=board37.children[i];el.disabled=true;el.setAttribute('aria-pressed','false');el.className=v===i?'yes37':'no37'
  el.querySelector('span').textContent=(i+1)+(v===i?' ✓':' ×')
  el.title=ranks[v].name
  if(v!==i)mistakes.push('№ '+(i+1)+' · '+ranks[v].name+' — нужно: '+ranks[i].name)
 })
 errors=mistakes.length;score=(ranks.length-errors)*100
 $('mistakes37').replaceChildren(...mistakes.map(t=>{const p=document.createElement('p');p.textContent=t;return p}))
 $('corrections37').hidden=!errors
 $('restart37').hidden=true;$('orderDone').hidden=true;$('out37').hidden=false;$('undo37').disabled=true
 const summary=()=>{$('hint37').textContent=(errors?'Верно '+(ranks.length-errors)+' из '+ranks.length:'Идеально!')+' · '+score+' баллов';$('clock37').textContent=fmt(seconds)}
 summary()
 $('save37').textContent=roundId?'Сохраняем результат…':'Тренировка без рейтинга'

 if(roundId)try{
  const d=await timeout37(api('finish',{id:roundId,branch,mode:'order',answers:order}))
  if(token!==generation37)return
  if(![d.result.score,d.result.errors,d.result.seconds].every(Number.isFinite))throw Error()
  ;({score,errors,seconds}=d.result);summary();$('save37').textContent='Результат сохранён'
 }catch{if(token!==generation37)return;$('save37').textContent='Сервер не подтвердил результат'}
 busy=false;roundId=null;setControls();$('again37').hidden=false;showRecord()
 loadTop37()
}
const top37=$('topList37'),shell37=orderUI.querySelector('.shell37')
const viewer37=document.createElement('dialog')
viewer37.id='viewer37'
viewer37.innerHTML='<button id="close37">Закрыть</button><b>По порядку</b>'
document.body.append(viewer37)
let request37=0
$('orderTopMenu').onclick=()=>{
 if(playing||busy)return
 viewer37.append(top37);viewer37.showModal();loadTop37(true)
}
$('close37').onclick=()=>viewer37.close()
viewer37.onclose=()=>shell37.append(top37)
$('refresh37').onclick=()=>loadTop37()
setInterval(()=>{if(!document.hidden&&(orderUI.open||viewer37.open)&&!$('refresh37').disabled)loadTop37()},10000)
async function loadTop37(reset=false){
 const seq=++request37,branch=serviceBranch,body=$('results37'),status=$('rankStatus37')
 $('topBranch37').textContent=branch==='navy'?'ВМФ':'Сухопутные'
 if(reset){body.replaceChildren();status.textContent='Загружаем рейтинг…'}
 $('refresh37').disabled=true
 try{
  const {records}=await timeout37(api('leaderboard',{mode:'order',branch}))
  if(seq!==request37||branch!==serviceBranch)return
  const rows=records.filter(r=>!r.virtual).sort((a,b)=>b.score-a.score||a.seconds-b.seconds||a.errors-b.errors).slice(0,10)
  body.replaceChildren()
  for(let i=0;i<10;i++){
   const r=rows[i],tr=body.insertRow()
   if(r&&r.name===user)tr.className='mine37'
   const fields=r?[i+1,r.name,r.score,fmt(r.seconds),r.errors??'—']:[i+1,'—','—','—','—']
   fields.forEach((value,k)=>{
    const cell=tr.insertCell();cell.textContent=value
    if(r&&k===1){cell.title=r.name;cell.dataset.kkName=r.name;if(r.admin)cell.append(adminCheck())}
   })
  }
  status.textContent=rows.length?'':'Пока нет рекордов'
  window.KA35?.styleRows(body)
 }catch{if(seq===request37)status.textContent='Не удалось обновить рейтинг. Нажми ↻.'}
 finally{if(seq===request37)$('refresh37').disabled=false}
}

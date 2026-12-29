(()=>{
 const card=document.createElement('button'),d=document.createElement('dialog');
 card.id='blitz';card.className='catalog-card';
 card.innerHTML='<span class="bolt">ϟ</span><strong>БЛИЦ · 45 СЕКУНД</strong><small>Погоны армии и флота вперемешку. Собери серию и удвой очки.</small><em>НА СТАРТ →</em>';
 document.querySelector('.game-catalog').append(card);
 d.id='rush';d.setAttribute('aria-label','Блиц');document.body.append(d);
 d.innerHTML='<header><b>ϟ　БЛИЦ</b><button aria-label="Закрыть">×</button></header><main></main>';
 const root=d.querySelector('main'),all=[...armyRanks,...navyRanks],pick=id=>d.querySelector('#'+id);
 let tick,delay,deck,currentRank,miss,points,combo,bestCombo,correct,total,until,review,locked,key;
 function clear(){clearTimeout(delay);clearInterval(tick);locked=true}
 d.querySelector('button').onclick=()=>d.close();
 d.onclose=clear;
 function best(){try{return Number(localStorage.getItem(key))||0}catch{return 0}}
 card.onclick=()=>{
  key='kk36.blitz.'+user;clear();
  root.innerHTML='<div class="medal">ϟ</div><h2>Сколько званий узнаешь?</h2><p>За верный ответ +100. С пятого подряд — по 200. Ошибка сбрасывает серию.</p><p>Выбирай ответ мышью или клавишами 1–4.</p><strong>Рекорд на устройстве · '+best()+'</strong><button class="go">Начать блиц</button>';
  root.querySelector('button').onclick=()=>start(false);d.showModal()
 };
 function start(retry){
  clear();review=retry;deck=shuffle(retry?[...miss]:all);miss=new Set();
  points=combo=bestCombo=correct=total=0;until=performance.now()+45000;
  root.innerHTML='<div class="meter"><div></div></div><div class="hud"><b id="clock"></b><span id="chain"></span><b id="pts"></b></div><img id="strap" alt="Погон"><h2 id="prompt"></h2><div id="variants"></div><div id="tip" role="status"></div>';
  if(!review)tick=setInterval(clock,80);
  next()
 }
 function hud(){cadetMotion.count(pick('pts'),review?correct:points,n=>n+(review?' верно':' очков'),250);pick('chain').textContent='Серия '+combo+(combo>=5?'　×2':'')}
 function clock(){
  const left=until-performance.now();if(left<=0){end();return}
  pick('clock').textContent=Math.ceil(left/1000)+' сек';d.querySelector('.meter div').style.width=left/450+'%'
 }
 function next(){
  if(!deck.length){if(review)return end();deck=shuffle(all)}
  if(review)pick('clock').textContent='Осталось '+deck.length;
  else if(until<=performance.now())return end();else clock();
  locked=false;hud();currentRank=deck.pop();
  pick('strap').src=currentRank.img;pick('prompt').textContent=armyRanks.includes(currentRank)?'Сухопутные войска':'Военно-морской флот';
  pick('tip').textContent='';const v=pick('variants');v.replaceChildren();
  const group=armyRanks.includes(currentRank)?armyRanks:navyRanks;
  shuffle([currentRank,...shuffle(group.filter(x=>x!==currentRank)).slice(0,3)]).forEach((r,i)=>{
   const b=document.createElement('button');b.textContent=(i+1)+' · '+r.name;
   if(r===currentRank)b.dataset.right='1';
   b.onclick=()=>{
    if(locked)return;if(!review&&performance.now()>=until)return end();
    locked=true;total++;const ok=r===currentRank;
    if(ok){correct++;combo++;bestCombo=Math.max(combo,bestCombo);points+=combo>=5?200:100}
    else{combo=0;miss.add(currentRank);b.className='bad'}
    for(const c of v.children)c.disabled=true;
    v.querySelector('[data-right]').className='good';hud();
    pick('tip').textContent=ok?(review?'Верно!':combo>=5?'Отлично! +200':'Верно! +100'):'Верный ответ — '+currentRank.name;
    delay=setTimeout(next,ok?320:1150)
   };v.append(b)
  })
 }
 function end(){
  clear();const record=!review&&points>best();
  let title=review?'Разбор завершён':record?'Личный рекорд!':bestCombo>=5?'Мастер серии':'Время вышло';
  if(record)try{localStorage.setItem(key,points)}catch{title='Раунд завершён'}
  root.innerHTML='<div class="medal">'+(record?'♛':'★')+'</div><h2>'+title+'</h2><strong>'+(review?'Без таймера':points+' очков')+'</strong><p>Верно '+correct+' из '+total+' · Лучшая серия '+bestCombo+'</p><button class="go">Ещё 45 секунд</button>';
  root.querySelector('button').onclick=()=>start(false);
  if(miss.size){let b=document.createElement('button');b.textContent='Повторить ошибки без таймера · '+miss.size;b.onclick=()=>start(true);root.append(b)}
 }
 d.onkeydown=e=>{if(!locked&&!e.repeat&&/^[1-4]$/.test(e.key))pick('variants').children[+e.key-1].click()};
})();

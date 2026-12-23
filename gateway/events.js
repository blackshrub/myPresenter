// Keep pixels on this device. A smaller copy often removes blur and screen
// noise. Keep full detail available for QR codes that occupy very little space.
function readInvitationQR(source,decode,accessCode,canvas=document.createElement('canvas')) {
  const w=source.videoWidth||source.width, h=source.videoHeight||source.height;
  const longest=Math.max(w,h);
  const ctx=canvas.getContext('2d',{willReadFrequently:true});
  function read(limit){
    const scale=Math.min(1,limit/longest);
    const targetWidth=Math.max(1,Math.round(w*scale)),targetHeight=Math.max(1,Math.round(h*scale));
    if(canvas.width!==targetWidth)canvas.width=targetWidth;
    if(canvas.height!==targetHeight)canvas.height=targetHeight;
    ctx.drawImage(source,0,0,canvas.width,canvas.height);
    const {data,width,height}=ctx.getImageData(0,0,canvas.width,canvas.height);
    return decode(data,width,height)?.data;
  }
  const camera=!!source.videoWidth;
  const value=read(camera?720:640);
  // A moving camera gets another frame. Only retry the same frame when a
  // different QR code may be hiding the invitation.
  if(longest<=640 || (camera && !value) || accessCode(value||''))return value;
  return read(camera?640:1600)||value;
}

// One entry point for a typed code, a QR link and a saved event.
async function speakerDevice(code, method='POST') {
  const response=await fetch('/remote/speaker/'+code+'/device',{method,cache:'no-store'});
  if(!response.ok)throw new Error(String(response.status));
  return response.json();
}

function eventDetails(event) {
  const date=event.date?new Date(event.date+'T12:00:00').toLocaleDateString(document.documentElement.lang,{day:'numeric',month:'short',year:'numeric'}):'';
  const time=Number.isInteger(event.start)?[Math.floor(event.start/60),event.start%60].map(n=>String(n).padStart(2,'0')).join(':'):'';
  return [event.booth,date,time].filter(Boolean).join(' · ');
}

// Home and the invitation are separate pages. Preserve the single cue across
// navigation in this tab. Stale snapshots and disconnections do not rearm it.
const readyCodes = new Set();
function readyCue(code,ready) {
  if (ready == null || document.hidden) return;
  const key = 'ready.'+code;
  try {
    if (sessionStorage.getItem(key)) readyCodes.add(code);
    if (ready) sessionStorage.setItem(key,'1');
    else sessionStorage.removeItem(key);
  } catch {}
  if (ready && !readyCodes.has(code)) vibrate(110);
  if (ready) readyCodes.add(code);
  else readyCodes.delete(code);
}

function speakerEvents(root,t,previous) {
  const languages=root.querySelector('.mode');
  languages.classList.add('languages');
  languages.setAttribute('role','group');
  languages.setAttribute('aria-label',t('Bahasa','Language'));
  const panel=document.createElement('article');
  panel.id='events';
  panel.innerHTML=`
    <div id="saved" hidden>
      <div class="row"><h1>${t('Acara saya','My events')}</h1>
        <button id="addEvent" class="glyph" title="${t('Tambah acara','Add event')}" aria-label="${t('Tambah acara','Add event')}">
          <svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 4v16M4 12h16"/></svg>
        </button>
      </div>
      <div id="eventList"></div>
    </div>
    <form id="joinEvent" hidden>
      <svg class="pairing" aria-hidden="true" viewBox="0 0 114 88" fill="none" stroke-width="2" stroke-linecap="round">
        <path stroke="#596976" stroke-width="2.5" d="M49 62v10m-15 0h30"/>
        <rect x="4" y="8" width="90" height="54" rx="8" fill="#303c46" stroke="#768d98"/>
        <path fill="#446661" d="M10 51L30 33l15 12 14-13 28 20v4H13q-3 0-3-3Z"/>
        <path fill="#589987" d="M10 51l20-18 27 23H13q-3 0-3-3Z"/>
        <circle cx="43" cy="25" r="5" fill="#9ddbc9"/>
        <g transform="translate(74 23)"><g class="handset">
          <rect x="2" y="2" width="33" height="58" rx="8" fill="var(--base)" stroke="var(--base)" stroke-width="4"/>
          <rect x="3" y="3" width="31" height="56" rx="7" fill="#2a393e" stroke="var(--next)"/>
          <path stroke="var(--next)" d="M15 9h7M14 53h9"/><circle cx="18.5" cy="31" r="10" fill="var(--next)"/>
          <path stroke="var(--ink)" stroke-linejoin="round" d="M17 27l4 4-4 4"/>
        </g></g>
      </svg>
      <h1>${t('Buka Remote','Open Remote')}</h1>
      <p>${t('Ketik kode atau pindai QR dari undangan atau booth.','Enter the code or scan the QR from your invitation or booth.')}</p>
      <label>${t('Kode akses','Access code')}
        <input id="inviteCode" autocapitalize="characters" autocomplete="off" autocorrect="off" spellcheck="false" placeholder="A123" aria-describedby="codeHint eventMessage" required>
      </label>
      <div id="codeHint" role="alert" hidden></div>
      <button class="primary" id="openEvent">${t('Buka','Open')}
        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <path d="M4 12h16m-7-7 7 7-7 7"/>
        </svg>
      </button>
      <div class="qr-options">
        <button type="button" id="scanQR" aria-haspopup="dialog">
          <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M3 8V4H7M17 4H21V8M21 16V20H17M7 20H3V16M3 12H21M8 8H10M14 16H16"/></svg>
          ${t('Pindai QR','Scan QR')}
        </button>
        <button type="button" id="pickQR">
          <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 4H21V20H3ZM3 16L9 10L14 15L17 12L21 16M15 8H15.1"/></svg>
          ${t('Gambar QR','QR image')}
        </button>
        <input type="file" accept="image/*" id="qrFile" hidden>
      </div>
      <button class="quiet" type="button" id="cancelEvent">${t('Batal','Cancel')}</button>
    </form>
    <dialog id="scanDialog" aria-labelledby="scanTitle">
      <h2 id="scanTitle">${t('Pindai QR','Scan QR')}</h2>
      <p>${t('Arahkan kamera ke kode QR myPresenter.','Point your camera at the myPresenter QR code.')}</p>
      <video muted playsinline></video>
      <button type="button" id="stopScan" autofocus>${t('Batal','Cancel')}</button>
    </dialog>
    <p id="eventMessage" role="status"></p>
    <button id="reloadEvents" hidden>${t('Coba lagi','Try again')}</button>
  `;
  root.append(panel);
  const saved=id('saved'), form=id('joinEvent'), input=id('inviteCode'), list=id('eventList');
  const message=id('eventMessage'), cancel=id('cancelEvent'), add=id('addEvent'), retry=id('reloadEvents');
  const cache=slideCache();
  const unavailable=t('Tidak dapat terhubung. Periksa koneksi Anda.','Unable to connect. Check your connection.');
  let events=previous?.events || [];
  let tag='', shownDay, request, timer;
  function stop(){
    clearTimeout(timer);
    request?.abort();
    request=null;
  }
  function follow(delay=0){
    clearTimeout(timer);
    if(panel.isConnected && !document.hidden && !saved.hidden && events.length && !list.querySelector('.remove:disabled'))
      timer=setTimeout(()=>load(false,true),delay);
  }
  for(const [code,name] of [['en','English'],['id','Bahasa Indonesia']]){
    const button=languages.querySelector('[lang="'+code+'"]') || document.createElement('button');
    button.textContent=code.toUpperCase();
    button.lang=code;
    button.title=name;
    button.setAttribute('aria-label',name);
    button.setAttribute('aria-pressed',String(document.documentElement.lang===code));
    button.onclick=()=>{
      if(document.documentElement.lang===code || id('openEvent').disabled || list.querySelector('.remove:disabled'))return;
      try{localStorage.setItem(languageKey,code)}
      catch{
        message.textContent=t('Bahasa tidak dapat disimpan. Izinkan penyimpanan di browser.',
          'Unable to save the language. Allow storage in your browser.');
        return;
      }
      document.documentElement.lang=code;
      const state={events,editing:!form.hidden,value:input.value,reload:!retry.hidden || (form.hidden && saved.hidden)};
      stop();
      window.removeEventListener('pageshow',restore);
      window.removeEventListener('online',visibility);
      window.removeEventListener('pagehide',stop);
      document.removeEventListener('visibilitychange',visibility);
      panel.remove();
      speakerEvents(root,(id,en)=>code==='id'?id:en,state);
    };
    if(!button.isConnected)languages.append(button);
  }
  function accessCode(value=input.value){
    let code=value.trim().toLowerCase();
    for(const host of [location.origin,'https://presenter.gkbj.org']){
      if(code.startsWith(host+'/')){
        code=code.slice(host.length+1).replace(/\/$/,'');
        break;
      }
    }
    return /^[a-z]\d{3}$/.test(code)?code:'';
  }
  const scanner=id('scanDialog'), video=scanner.querySelector('video');
  const scan=id('scanQR'), pick=id('pickQR'), file=id('qrFile');
  const invalid=t('Pilih kode QR dari booth atau undangan myPresenter.',
    'Use the QR code from your booth or myPresenter invitation.');
  function accept(value){
    const code=accessCode(value || '');
    if(!code){
      message.textContent=invalid;
      return;
    }
    input.value=code.toUpperCase();
    input.oninput();
    form.requestSubmit();
  }
  pick.onclick=()=>file.click();
  file.onchange=async()=>{
    const image=file.files[0];
    file.value='';
    if(!image)return;
    id('openEvent').disabled=scan.disabled=pick.disabled=cancel.disabled=input.readOnly=true;
    message.textContent=t('Membaca…','Reading…');
    let result;
    try{
      const {default:decode}=await import('/remote/qr.js');
      const pixels=await createImageBitmap(image);
      try{result=readInvitationQR(pixels,decode,accessCode)}finally{pixels.close()}
    }catch{
      message.textContent=t('Gambar tidak terbaca. Pilih gambar QR yang jelas.',
        'Could not read the image. Choose a clear QR code.');
      return;
    }finally{
      id('openEvent').disabled=scan.disabled=pick.disabled=cancel.disabled=input.readOnly=false;
    }
    if(panel.isConnected && !form.hidden && !input.readOnly)accept(result);
  };
  let camera;
  function stopCamera(){
    if(!camera)return;
    clearTimeout(camera.timer);
    camera.stream?.getTracks().forEach(track=>track.stop());
    video.srcObject=null;
    camera=null;
    scanner.close();
  }
  id('stopScan').onclick=stopCamera;
  scanner.onclose=()=>{if(!scanner.open)stopCamera()};
  scan.onclick=async()=>{
    const session=camera={};
    message.textContent='';
    scanner.querySelector('p').textContent=t('Arahkan kamera ke kode QR myPresenter.','Point your camera at the myPresenter QR code.');
    scanner.showModal();
    function hidden(){if(document.hidden)stopCamera()}
    document.addEventListener('visibilitychange',hidden);
    window.addEventListener('pagehide',stopCamera);
    scanner.addEventListener('close',()=>{
      document.removeEventListener('visibilitychange',hidden);
      window.removeEventListener('pagehide',stopCamera);
    },{once:true});
    try{
      const stream=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'}},audio:false});
      if(camera!==session || !scanner.open){stream.getTracks().forEach(track=>track.stop());return}
      video.srcObject=session.stream=stream;
      const [{default:decode}]=await Promise.all([import('/remote/qr.js'),video.play()]);
      const canvas=document.createElement('canvas');
      function frame(){
        if(camera!==session || !scanner.open)return;
        const value=video.readyState>=2 && readInvitationQR(video,decode,accessCode,canvas);
        if(value && accessCode(value)){stopCamera();accept(value)}
        else {
          if(value)scanner.querySelector('p').textContent=invalid;
          session.timer=setTimeout(frame,180);
        }
      }
      frame();
    }catch{
      if(camera!==session)return;
      stopCamera();
      message.textContent=t('Kamera tidak tersedia. Izinkan kamera atau pilih gambar QR.',
        'Camera unavailable. Allow camera access or choose a QR image.');
    }
  };
  input.oninput=()=>{
    form.classList.toggle('complete',!!accessCode());
    input.removeAttribute('aria-invalid');
    id('codeHint').hidden=true;
    message.textContent='';
  };
  function join(editing) {
    if(cancel.disabled)return;
    message.textContent='';
    cancel.hidden=!events.length;
    form.hidden=!editing;
    saved.hidden=editing;
    panel.classList.remove('translated');
    if(editing){stop();input.focus()}
    else{add.focus();follow()}
  }
  add.onclick=()=>join(true);
  cancel.onclick=()=>join(false);
  root.onkeydown=e=>{
    if(e.key==='Escape' && !scanner.open && !form.hidden && !cancel.hidden)join(false);
  };
  form.onsubmit=async e=>{
    e.preventDefault();
    if(id('openEvent').disabled)return;
    const code=accessCode();
    if(!code){
      input.setAttribute('aria-invalid','true');
      id('codeHint').hidden=false;
      id('codeHint').textContent=t('Gunakan satu huruf dan tiga angka, misalnya A123.','Use one letter and three digits, for example A123.');
      input.focus();
      return;
    }
    id('openEvent').disabled=scan.disabled=pick.disabled=cancel.disabled=input.readOnly=true;
    message.textContent=t('Memeriksa kode…','Checking code…');
    try{
      await speakerDevice(code);
      location.replace('/'+code);
    }catch(error){
      id('openEvent').disabled=scan.disabled=pick.disabled=cancel.disabled=input.readOnly=false;
      if(['404','409'].includes(error.message))input.setAttribute('aria-invalid','true');
      message.textContent=error.message==='429'?t('Terlalu banyak percobaan. Coba lagi nanti.','Too many attempts. Try again later.'):
        ['404','409'].includes(error.message)?t('Kode tidak aktif. Periksa kode atau hubungi penyelenggara.','This code is inactive. Check it or contact the organiser.'):unavailable;
      input.focus();
    }
  };
  function show() {
    const focused=document.activeElement;
    const code=focused?.closest('.entry')?.dataset.code;
    const expanded=new Set([...list.querySelectorAll('.more[aria-expanded=true]')].map(b=>b.parentNode.dataset.code));
    list.replaceChildren();
    const now=new Date();
    shownDay=now.toDateString();
    const today=[now.getFullYear(),String(now.getMonth()+1).padStart(2,'0'),String(now.getDate()).padStart(2,'0')].join('-');
    const kind=event=>event.locked?0:event.finished || (event.date && event.date<today)?2:1;
    const ordered=[...events].sort((a,b)=>kind(a)-kind(b) || (a.date.localeCompare(b.date) || a.start-b.start)*(kind(a)===2?-1:1));
    let group;
    for(const event of ordered){
      if(kind(event)!==group){
        group=kind(event);
        const heading=document.createElement('h2');
        heading.textContent=[t('Sedang berlangsung','Live now'),t('Mendatang','Upcoming'),t('Sebelumnya','Past')][group];
        list.append(heading);
      }
      const entry=document.createElement('div');
      entry.className='entry';
      entry.dataset.code=event.code;
      entry.innerHTML=`<button class="open"><strong></strong><span></span><span></span></button>
        <button class="more quiet" aria-expanded="false">•••</button>
        <button class="remove" hidden>${t('Hapus dari perangkat','Remove from device')}</button>`;
      const [open,more,remove]=entry.querySelectorAll('button');
      const title=event.name||t('Acara','Event');
      open.firstChild.textContent=title;
      open.children[1].textContent=eventDetails(event);
      open.lastChild.textContent=[event.locked && event.getReady && t('Bersiaplah','Get ready'),
        ...event.segments.filter(s=>s.mine).map(s=>s.name)].filter(Boolean).join(' · ');
      open.onclick=()=>location.assign('/'+event.code);
      more.title=t('Opsi untuk ','Options for ')+title;
      more.setAttribute('aria-label',more.title);
      more.onclick=()=>{
        remove.hidden=!remove.hidden;
        more.setAttribute('aria-expanded',String(!remove.hidden));
      };
      entry.onkeydown=e=>{
        if(e.key==='Escape' && !remove.hidden){more.click();more.focus()}
      };
      remove.onclick=async()=>{
        stop();
        remove.disabled=true;
        try{
          await speakerDevice(event.code,'DELETE');
          void cache.clear(event.code);
          events=events.filter(item=>item!==event);
          show();
          join(!events.length);
          message.textContent=t('Acara dihapus dari perangkat ini.','Event removed from this device.');
        }catch{remove.disabled=false;message.textContent=unavailable;follow()}
      };
      list.append(entry);
      if(expanded.has(event.code))more.click();
      if(code===event.code){
        const target=focused.matches('.more')?more:focused.matches('.remove')?remove:open;
        target.focus({preventScroll:true});
      }
    }
    form.hidden=!!events.length;
    saved.hidden=cancel.hidden=!events.length;
    message.textContent='';
  }
  async function load(auto,quiet=false) {
    stop();
    const controller=request=new AbortController();
    const timeout=setTimeout(()=>controller.abort(),12000);
    const loading=quiet?null:setTimeout(()=>{message.textContent=t('Memuat acara…','Loading events…')},300);
    let delay=0;
    try{
      const response=await fetch('/remote/speaker/events',{cache:'no-store',signal:controller.signal,
        headers:quiet && tag?{'If-None-Match':tag}:{}});
      if(request!==controller)return;
      if(response.status===304){
        if(shownDay!==new Date().toDateString())show();
        return;
      }
      if(!response.ok)throw Error();
      const items=await response.json();
      if(request!==controller || !panel.isConnected)return;
      tag=response.headers.get('ETag');
      if(!tag)delay=2500;
      const changed=JSON.stringify(items)!==JSON.stringify(events);
      events=items;
      if(!quiet || changed)void cache.prune(events);
      for(const item of items) readyCue(item.code,item.locked && item.getReady);
      if(auto && events.filter(e=>e.locked).length===1 && !location.search)
        return location.replace('/'+events.find(e=>e.locked).code);
      if(!quiet || changed || !retry.hidden || shownDay!==new Date().toDateString())show();
      retry.hidden=true;
    }catch{
      if(request!==controller)return;
      tag='';
      delay=3000;
      if(events.some(e=>e.locked)){
        events=events.map(e=>({...e,locked:false}));
        show();
      }
      message.textContent=unavailable;
      retry.hidden=false;
    }finally{
      clearTimeout(timeout);
      clearTimeout(loading);
      if(request===controller){request=null;follow(delay)}
    }
  }
  retry.onclick=()=>load(false);
  function restore(event){if(event.persisted && form.hidden)load(false)}
  function visibility(){
    if(document.hidden)stop();
    else if(form.hidden)load(false,true);
  }
  window.addEventListener('pageshow',restore);
  window.addEventListener('online',visibility);
  window.addEventListener('pagehide',stop);
  document.addEventListener('visibilitychange',visibility);
  if(!previous || previous.reload)load(!previous);
  else{
    panel.classList.add('translated');
    show();
    if(previous.editing){saved.hidden=true;form.hidden=false;cancel.hidden=!events.length}
    input.value=previous.value;
    form.classList.toggle('complete',!!accessCode());
    follow();
  }
  if(previous)languages.querySelector('[aria-pressed=true]').focus();
}

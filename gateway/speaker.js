// Loaded on the public origin only. Rehearsal never sends a slide command.
function speakerPortal(code, english) {
  const t = (id, en) => english ? en : id;
  const root = document.createElement('div');
  root.id = 'guest';
  const brand = document.getElementById('brand').cloneNode(true);
  brand.removeAttribute('id');
  const path = '/remote/speaker/'+code;
  const label = {
    title:t('Kirim slide ke tim multimedia','Send slides to the media team'),
    attach:t('Pilih file','Choose files'),
    link:t('Kirim tautan','Send link'),
    practice:t('Latihan','Practise'),
    back:t('Kembali','Back'),
    replace:t('Ganti materi','Change slides'),
    help:t('Saat acara dimulai, materi terkunci. Tombol slide muncul saat giliran Anda.','Slides lock when the event starts. Controls appear when it’s your turn.'),
    unavailable:t('Tautan tidak aktif. Hubungi PIC ibadah.','This link is inactive. Contact the organiser.'),
    retry:t('Coba lagi','Try again'),
    prepare:t('Menyiapkan slide…','Preparing slides…'),
    failed:t('Berkas belum terkirim. Periksa koneksi lalu coba lagi.','Could not send. Check your connection and try again.'),
  };
  const icon = {
    upload:'M12 16V3m-5 5 5-5 5 5M4 15v4a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-4',
    link:'M10 13a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-2 2M14 11a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l2-2',
    prev:'m15 5-7 7 7 7',next:'m9 5 7 7-7 7',check:'m4 12 5 5L20 6', time:'M12 8v5l3 2M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0',
    film:'M3 4h18v16H3zM7 4v16m10-16v16M3 9h4m10 0h4M3 15h4m10 0h4',
    play:'m7 4 13 8-13 8z', close:'m6 6 12 12M6 18 18 6',
  };
  const svg = name => '<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"><path d="'+icon[name]+'"/></svg>';
  // Template contains only local constants. File names and server text go through textContent.

  root.innerHTML = `
    <style>
      #guest{position:fixed;inset:0;container-type:inline-size;background:var(--base);display:grid;grid-template-rows:auto minmax(0,1fr);
        row-gap:clamp(6px,2vh,20px);padding:max(env(safe-area-inset-top),16px) max(env(safe-area-inset-right),20px) max(env(safe-area-inset-bottom),18px) max(env(safe-area-inset-left),20px);overflow:hidden}
      #guest *{min-width:0}
      #guest .top{width:min(100%,64rem);margin:auto;display:flex;align-items:center;justify-content:space-between;gap:12px}
      #guest:not(:has(#gp:not([hidden]),#gliveclip:not([hidden]))) .top{max-width:26rem}
      #guest .top>div{width:clamp(108px,33vw,144px)}
      #guest .mode{color:var(--muted);font-weight:600;font-size:.82rem;letter-spacing:.02em;text-align:end;overflow-wrap:anywhere}
      #guest .languages{--cell:max(46px,2.25rem);position:relative;display:flex;flex:none;background:var(--panel);border-radius:14px}
      #guest .languages:before{content:"";position:absolute;inset:3px auto 3px 3px;box-sizing:border-box;width:calc(var(--cell) - 6px);
        background:#314f4a;border:1px solid #538578;border-radius:11px;pointer-events:none}
      html[lang=id] #guest .languages:before{transform:translateX(var(--cell))}
      #guest .languages button{position:relative;flex:none;width:var(--cell);min-height:44px;border:0;border-radius:12px;background:none;
        padding:0 .26em;white-space:nowrap;font-size:.88rem;font-weight:700;color:var(--muted)}
      #guest .languages button[aria-pressed=true]{color:#a3efd8}
      @media(forced-colors:active){#guest .languages button[aria-pressed=true]{border:2px solid Highlight}}
      #guest article{display:grid;align-content:safe center;align-items:center;gap:16px;margin:auto;
        width:min(100%,26rem);max-height:100%;overflow:auto;overscroll-behavior:contain;touch-action:pan-y pinch-zoom;scrollbar-width:thin;padding:5px}
      #guest h1{font-size:clamp(1.7rem,7vw,2.05rem);line-height:1.14;letter-spacing:-.038em;margin:0}
      #guest p{margin:0;font-size:.97rem;color:var(--muted);line-height:1.45;text-wrap:pretty}
      #guest .intro{display:grid;gap:10px;margin-bottom:8px}
      #guest #gdone .intro{gap:6px;margin-bottom:0}
      #guest #gsummary #gduration,#guest #gname{line-height:1.18;letter-spacing:-.025em}
      #guest #gname{font-size:1.25rem}
      #guest #greceipt{display:flex;align-items:center;gap:12px;padding:11px 13px;background:var(--panel);border-radius:12px}
      #guest #greceipt>div{display:grid;gap:3px}
      #guest #greceipt strong{font-size:.93rem;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
      #guest #greceipt svg{color:var(--next)}
      #guest #greceipt.problem :is(svg,p){color:var(--alert)}
      #guest #grequests{white-space:pre-line;overflow-wrap:anywhere}
      #guest .mode.reconnecting{color:var(--time)}
      #guest #gdetail{overflow-wrap:anywhere}
      #guest #gstageTime{color:var(--time);font-variant-numeric:tabular-nums;font-weight:600;margin:0}
      #guest #ghold{gap:14px;overflow-wrap:anywhere}
      #guest #ghold:has(#gliveclip:not([hidden])){text-align:center}
      #guest #ghold:has(#gliveclip:not([hidden]))>:not(#gliveclip){display:none}
      #guest .top .home{width:auto;flex:none;min-height:44px;background:none;border:none;font-size:.95rem;padding:0;color:var(--text)}
      #guest .top .home svg{width:1.1rem}
      #guest .home:focus-visible,#guest button:focus-visible{outline:2px solid white}
      #guest #saved,#guest #joinEvent{display:grid;gap:1rem}
      #guest #saved>.row{gap:6px}
      #guest #saved button.glyph{width:44px;min-height:44px}
      #guest #eventList h2{font-size:.94rem;color:var(--muted);margin:1.5rem 0 .5rem}
      #guest #eventList h2:first-child{margin-top:0}
      #guest .entry{display:grid;grid-template-columns:1fr auto;background:var(--panel);border:1px solid var(--line);border-radius:16px;margin-bottom:.6rem}
      #guest .entry button{background:none;border:none}
      #guest .entry .more{align-self:start;min-width:44px;padding-inline:10px}
      #guest .entry .open{display:grid;gap:4px;justify-content:start;text-align:start;font-weight:400;font-size:.92rem;color:var(--muted);padding:1rem;overflow-wrap:anywhere}
      #guest .entry strong{color:var(--text);font-size:1.13rem}
      #guest .entry .open span:last-child{color:var(--next)}
      #guest .entry .remove{grid-column:1/-1;color:var(--alert);border-top:1px solid var(--line);border-radius:0 0 14px 14px}
      #guest #joinEvent .pairing{width:114px;justify-self:center}
      #guest #joinEvent.complete .handset{transform:translateY(-5px)}
      #guest #joinEvent :is(h1,p){text-align:center;text-wrap:balance}
      #guest #joinEvent h1{font-size:2rem}
      #guest .qr-options{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,9rem),1fr));gap:.5rem}
      #guest .qr-options button{padding-inline:.55rem}
      #guest #scanDialog{padding:1.25rem;max-width:min(95vw,28rem);max-height:94dvh;height:fit-content;overflow:auto;touch-action:pan-y pinch-zoom;
        grid-template-rows:none;align-content:safe center;gap:1rem;border:1px solid var(--line);border-radius:1.5rem;text-align:center}
      #guest #scanDialog:not([open]){display:none}
      #guest #scanDialog[open]{display:grid}
      #guest #scanDialog video{position:relative;height:auto;width:min(100%,49dvh);justify-self:center;aspect-ratio:1;object-fit:cover;
        background:var(--panel);border:2px solid var(--next);border-radius:1.2rem}
      #guest #joinEvent label{margin-top:.65rem}
      #guest #openEvent{min-height:54px}
      #guest #joinEvent.complete input{border-color:var(--next)}
      #guest #joinEvent input[aria-invalid]{border-color:var(--alert)}
      @media(max-height:649px){#guest #joinEvent .pairing{display:none}}
      @container (max-width:18em){
        #guest #joinEvent .pairing{display:none}
        #guest #joinEvent{gap:16px}
        #guest #joinEvent h1{font-size:1.45rem}
      }
      #guest #inviteCode::placeholder{color:var(--muted)}
      #guest #inviteCode{text-align:center;letter-spacing:.24em;text-indent:.24em;font-size:1.65rem;font-weight:650;text-transform:uppercase}
      #guest #eventMessage:empty{display:none}
      #guest #events{margin-block:0}
      #guest #events:has(#saved:not([hidden])),#guest #ghold:has(#gsegments:not([hidden])){margin-block:0;align-content:start}
      #guest #gstandbyNote{font-weight:600;font-size:1.08rem;color:var(--text)}
      #guest #ghold:has(#gsegments:not([hidden])){grid-template-rows:auto auto minmax(10rem,max-content) auto}
      #guest #gsegments{grid-row:3;margin:0;padding:0;list-style:none;max-height:100%;overflow:auto;scrollbar-width:thin;touch-action:pan-y pinch-zoom}
      #guest #gsegments:focus-visible{outline:2px solid white;outline-offset:1px}
      #guest #gsegments li{position:relative;padding:.78rem 0 .78rem 1.75rem;text-align:start;color:#c6cbd3}
      #guest #gsegments li::before{content:"";position:absolute;left:4px;top:1.12rem;width:9px;aspect-ratio:1;border:2px solid var(--muted);border-radius:50%;background:var(--base);z-index:1}
      #guest #gsegments li:not(:last-child)::after{content:"";position:absolute;left:10px;top:1.2rem;height:100%;width:1px;background:var(--line)}
      #guest #gsegments li[aria-current]{color:var(--text);padding-block:1rem}
      #guest #gsegments li[aria-current]::before{top:1.38rem;background:var(--live);border-color:var(--alert)}
      #guest #gsegments .mine::before{border-color:var(--next)}
      #guest #gsegments b{display:flex;align-items:baseline;justify-content:space-between;gap:.35rem .65rem;flex-wrap:wrap;font-size:1.06rem}
      #guest #gsegments small{color:var(--muted);font-size:.84rem;font-weight:500}
      #guest #gsegments .segment-time{display:inline-flex;align-items:baseline;gap:.6rem}
      #guest #gsegments .air{font-weight:700;color:var(--alert);text-transform:uppercase;letter-spacing:.045em}
      #guest #gsegments .mine b,#guest #gsegments .mine small{color:var(--next)}
      #guest #gsegments p{color:#d3d7de;margin-top:.35rem}
      #guest #gsegments .last-card{display:flex;flex-wrap:wrap;justify-content:space-between;gap:.4rem}
      #guest #gsegments .last-card span{color:var(--next)}
      #guest #gsegments .live-track{margin-top:.6rem}
      #guest #gwhere{color:var(--muted);font-size:.98rem}
      #guest #gstandbyTitle{font-size:1.85rem}
      #guest #gstandbyTitle.soon{color:var(--next)}
      #guest #gstandbyTitle+div:not(:has(p:not([hidden]))){display:none}
      @container (max-width:12em){
        #guest:has(.home) .top .mode:not(.reconnecting){display:none}
        #guest .top .mode.reconnecting{overflow-wrap:anywhere}
        #guest #gsegments li{padding-inline-start:24px}
        #guest #gsegments b{font-size:1rem}
      }
      #guest #gstart,#guest #gdone{margin-block:0;align-content:start;padding-top:clamp(6px,8vh - 1rem,56px)}
      #guest #gstart h1{font-size:1.18rem;letter-spacing:-.015em}
      #guest .summary{overflow-wrap:anywhere;border-bottom:1px solid var(--line);padding-bottom:1.15rem}
      #guest .summary summary{display:grid;gap:.4rem;cursor:pointer;list-style:none;min-height:48px}
      #guest .summary summary::-webkit-details-marker{display:none}
      #guest .summary summary:focus-visible{outline:2px solid white;outline-offset:2px;border-radius:4px}
      #guest .summary summary strong{display:flex;justify-content:space-between;align-items:center;gap:10px;min-height:44px;
        color:var(--text);font-size:1.78rem;letter-spacing:-.035em;line-height:1.16}
      #guest .summary summary strong:after{content:"";flex:none;width:10px;height:10px;margin:0 6px 4px;
        border:solid var(--muted);border-width:0 2px 2px 0;transform:rotate(45deg)}
      #guest .summary[open] summary strong:after{transform:rotate(225deg) translate(-2px,-2px)}
      #guest .summary summary small{font-weight:700;letter-spacing:.04em;color:var(--next)}
      #guest .summary summary span{font-size:.9rem;color:var(--muted)}
      #guest .summary ol{margin:.6rem 0 0;list-style:none;padding:0;color:var(--muted)}
      #guest .summary li{position:relative;padding:.65rem 0 .65rem 1.7rem;font-weight:600}
      #guest .summary li:before{content:"";position:absolute;top:1rem;left:2px;width:9px;height:9px;border-radius:50%;
        border:2px solid;background:var(--base);z-index:1}
      #guest .summary li:not(:last-child):after{content:"";position:absolute;left:8px;top:1rem;height:100%;width:1px;background:var(--line)}
      #guest .summary li small{font-weight:500}
      #guest .summary .mine{color:var(--next)}
      #guest #gliveclip,#guest #gliveclip>div{width:100%;display:grid;gap:12px}
      #guest #gliveclip>div:has(#gcontinuation[hidden]){display:none}
      #guest #gliveclip #gposition{font-size:1.65rem;color:var(--next);margin:0}
      #guest .offer{display:grid;gap:10px}
      #guest .offers{display:grid;gap:12px}
      #guest button{min-height:52px;width:100%;background:var(--raised);border-color:var(--line)}
      #guest .primary{background:var(--next);border-color:#95dbc7 transparent #529e89;color:var(--ink);font-weight:700}
      #guest button:disabled{opacity:.58}
      #guest .quiet{min-height:44px;color:var(--muted);border:none;background:none}
      #guest .types{font-size:.86rem;text-align:center;margin:0 0 .55rem}
      #guest .hint{display:flex;align-items:center;gap:12px;border-top:1px solid var(--line);padding-top:18px;margin-top:6px;font-size:.9rem}
      #guest svg{width:1.25rem;flex:none}
      #guest .top svg{width:100%}
      #guest label{display:grid;gap:8px;font-weight:600}
      #guest :is(input,textarea){font:inherit;font-weight:400;width:100%;border-radius:.72rem;background:var(--panel);
        padding:.9rem;border:1px solid #828e9c;user-select:text;-webkit-user-select:text;color:var(--text)}
      #guest textarea{resize:none}
      #guest :is(input,textarea):focus-visible{outline:2px solid var(--next);outline-offset:1px}
      #guest .file{overflow:hidden;overflow-wrap:anywhere;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;font-weight:650}
      #guest .success{color:var(--next);display:flex;align-items:center;gap:8px;font-size:.93rem;font-weight:600}
      #guest .alert{color:var(--alert);overflow-wrap:anywhere}
      #guest progress{width:100%;height:.5rem;accent-color:var(--next)}
      #guest .card{aspect-ratio:16/9;height:auto;width:100%;border-radius:.75rem;overflow:hidden;display:grid;place-items:center;
        background:var(--base);position:relative}
      #guest img{height:100%;width:100%;object-fit:contain;position:absolute;inset:0}
      #guest .pair{display:flex;align-items:center;gap:10px}
      #guest .pair button{font-size:.95rem}
      #guest #gdiscard{font-size:.88rem}
      #guest #gdone:has(#gdiscard:not([hidden])) .hint{display:none}
      #guest .pair>span{flex-shrink:0}
      #guest .glyph{width:3rem;height:3rem;padding:.7rem;flex:none;background:var(--panel)}
      #guest .pair .glyph{min-height:44px}
      #guest .pair .glyph:first-child{margin-right:auto}
      #guest .pair .glyph:last-child{margin-left:auto}
      #guest #gp{width:min(100%,60rem);height:100%;grid-template-rows:auto minmax(0,1fr) auto auto;align-content:center}
      #guest #gp .card{max-height:100%;min-height:80px}
      @media (orientation:portrait) {#guest #gp{grid-template-rows:auto minmax(80px,max-content) auto auto;height:auto}}
      #guest video{position:absolute;inset:0;width:100%;height:100%;background:var(--base)}
      #guest .elapsed{font-variant-numeric:tabular-nums;font-weight:650;color:var(--next);font-size:clamp(1.15rem,4.6vw,1.7rem);margin-left:auto}
      #guest .elapsed.late{color:var(--alert)}
      #guest .pair.navline>span{flex-shrink:1;text-align:center;overflow-wrap:anywhere}
      #guest .upcoming{display:flex;flex-wrap:wrap;justify-content:center;gap:6px 10px;align-items:center;text-wrap:balance}
      #guest #gnextlabel{white-space:pre-line}
      #guest .upcoming img{width:clamp(64px,19vw,126px);height:auto;flex:none;position:static;aspect-ratio:16/9;border-radius:6px;background:var(--base)}
      #guest .note{display:grid;gap:8px}
      #guest #gnotes{display:grid;grid-template-columns:minmax(0,1fr) auto;align-items:center;gap:4px;font-size:.91rem}
      #guest #gnotes textarea{grid-column:1/-1}
      #guest #gnotes button{padding:6px 10px;color:var(--next)}
      #guest #gnotes label{display:block}
      #guest #gsummary strong{font-size:2.3rem;font-variant-numeric:tabular-nums}
      #guest .small{font-size:.84rem}
      #guest .timer{display:grid;gap:8px;grid-template-columns:1fr 5.5rem;align-items:center}
      #guest .timer input{padding:.65rem}
      #guest .sample{max-height:28vh;max-width:100%;margin:auto}
      #guest .sample button{position:absolute;inset:0;background:none;min-height:0;border:none;height:100%}
      #guest .sample button:focus-visible{outline-offset:-4px}
      #guest .cliphint{position:absolute;bottom:10px;background:#15201cea;color:white;font-size:.87rem;padding:6px 10px;border-radius:8px}
      @media (max-height:610px) {#guest{row-gap:5px;padding-block:10px} #guest article{gap:9px} #guest .sample{display:none}
        #guest h1{font-size:1.5rem}#guest .hint{margin-top:0;padding-top:10px} #guest button{min-height:44px}}
      @media (orientation:landscape) and (max-height:540px){
        #guest #ghold:has(#gliveclip:not([hidden]) #gcontinuation:not([hidden])){
          width:min(100%,54rem,calc(3.15 * (100dvh - 112px)));max-width:none}
        #guest #ghold h1{font-size:clamp(1.3rem,4.3vw,2.4rem)}
        #guest #gliveclip>div{gap:5px}
        #guest #gliveclip #gposition{font-size:clamp(1.15rem,3.5vw,1.65rem)}
        #guest #gliveclip:has(#gcontinuation:not([hidden])){grid-template-columns:42% minmax(0,1fr);
          align-items:center;column-gap:6%}
        #guest #gp{grid-template-rows:auto minmax(0,1fr) auto;grid-template-columns:minmax(0,1fr) max(216px,32%);gap:10px 16px}
        #guest #gp .card{grid-area:1/1/4/2;align-self:center}
        #guest .topline{grid-area:1/2}
        #guest #gp .navline{grid-area:2/2}
        #guest #gp .note{grid-area:3/2}
        #guest #gp .glyph{height:44px;width:44px}
        #guest .upcoming img{width:min(100%,17vh)}
        #guest #gpage{font-size:.92rem}
        #guest #gelapsed{font-size:1.17rem}
        #guest #gp #gnotes textarea{padding:7px}
        #guest #gp:has(#gnotes:not([hidden])) .upcoming img{display:none}
      }
      @media (orientation:landscape) and (max-height:350px){
        #guest .navline .upcoming img{display:none}
        #guest #gp{gap:6px 12px}
        #guest #gp #gnotes textarea{height:3.1rem}
      }
      @media(prefers-reduced-motion:no-preference){
        #guest .languages:before,#guest .handset,#guest .summary strong:after{transition:transform .21s var(--settle)}
        #guest article:not([hidden],#ghold,#gwork,#events),#guest #events:not(.translated) :is(#saved,#joinEvent){
          animation:arrive .245s var(--settle)}
        #guest article.returning,#guest #saved{--from:-16px;animation-duration:.19s}
        #guest #events.translated :is(#saved,#joinEvent),#guest #gnotes,#guest .remove{animation:launch-in .14s ease-out}
        #guest .summary::details-content{interpolate-size:allow-keywords;height:0;overflow:clip;opacity:0;
          transition:height .18s var(--settle),opacity .14s,content-visibility .18s allow-discrete}
        #guest .summary[open]::details-content{height:auto;opacity:1;transition-duration:.24s}
      }
      #splash{position:absolute;inset:0;z-index:2;pointer-events:none;background:var(--base);
        display:grid;place-items:center;text-align:center;line-height:1.2}
      #guest #splash svg{width:80px;height:80px;overflow:visible;fill:var(--next)}
      #splash div{position:absolute;top:calc(50% + 56px);font-weight:700;font-size:32px;letter-spacing:-1.3px}
      #splash span{display:block;margin-top:4px;font-size:19px;letter-spacing:normal;font-weight:500;color:var(--muted)}
      @media(prefers-reduced-motion:no-preference){
        #splash{animation:launch-out 140ms linear 480ms forwards}
        #splash div{animation:launch-in 180ms linear}
        #splash path{--shift:10%;animation:launch-mark 360ms ease-in-out}
        #splash path:nth-child(2){--shift:15%;animation-delay:55ms}
        #splash path:nth-child(3){animation-delay:110ms}
      }
      @keyframes launch-mark{42%{transform:translateX(var(--shift))}}
      @keyframes launch-in{from{opacity:0}}
      @keyframes launch-out{to{opacity:0}}
    </style>
    <div id="splash" aria-hidden="true" hidden>
      <svg viewBox="0 0 36 36"><path d="M1 1L18 10H1Z"/><path d="M1 13H25L34 18L25 23H1Z"/><path d="M1 26H18L1 35Z"/></svg>
      <div>myPresenter<span>Remote</span></div>
    </div>
    <div class="top"><span class="mode"></span></div>
    <article id="ghold" hidden>
      <div id="gliveclip" hidden>
        <div><h1>${t('Video tayang','Video on air')}</h1>
        <p id="gposition" class="elapsed" aria-live="off"></p><progress id="gplayed" aria-label="Video"></progress>
        <p id="gstageTime" aria-live="off" hidden></p></div>
        <div><p class="small" id="gfollowing">${t('Slide setelah video','Slide after video')}</p>
        <div class="card" id="gcontinuation"><img alt="${t('Slide setelah video','Slide after video')}"></div></div>
      </div>
      <h1 id="gstandbyTitle" aria-live="polite">${t('Siaga','On standby')}</h1>
      <div><p id="gstandbyNote" role="status" hidden></p><p id="gwhere" hidden></p></div>
      <ol tabindex="0" id="gsegments" aria-label="${t('Urutan acara','Running order')}" hidden></ol>
      <p>${t('Tombol slide muncul saat giliran Anda.',
        'Slide controls appear when it’s your turn.')}</p>
    </article>
    <article id="gstart" hidden>
      <div class="intro"><h1>${label.title}</h1><p id="gdesc" hidden></p></div>
      <div class="offers">
        <div class="offer">
          <button id="gfile" class="primary">${svg('upload')}${label.attach}</button>
          <p class="types">PDF · PowerPoint · JPG · PNG · WebP</p>
        </div>
        <button id="glink">${svg('link')}${t('Canva atau Google Drive','Canva or Google Drive')}</button>
        <button id="gcancel" class="quiet" hidden>${label.back}</button>
      </div>
      <p class="hint">${label.help}</p>
    </article>
    <article id="gurl" hidden>
      <h1>${label.link}</h1>
      <p id="gpublic"></p>
      <form class="offer">
        <label>${t('Tautan publik','Public link')}<input id="ginput" type="url" inputmode="url" required maxlength="2048" autocomplete="off" spellcheck="false" placeholder="https://…"></label>
        <button class="primary" type="submit">${label.link}</button>
      </form>
      <button class="quiet" id="gback">${label.back}</button>
    </article>
    <article id="gwork" hidden>
      <h1 id="gprogress" role="status"></h1><progress id="gbar" aria-label="${label.prepare}"></progress>
      <p id="gdetail" aria-live="polite"></p>
      <button id="gstopUpload" class="quiet" hidden>${t('Batalkan unggahan','Cancel upload')}</button>
    </article>
    <article id="gdone" hidden>
      <div class="intro"><div class="success">${svg('check')}<span id="gstate" role="status"></span></div>
        <div class="file" id="gname"></div><p id="gdetail2" class="small"></p></div>
      <div class="card sample" id="gcover"><img alt=""><button id="gplay" aria-label="${label.practice}"></button></div>
      <div id="greceipt" role="status" hidden>${svg('film')}<div>
        <strong id="gclipname"></strong><p class="small" id="gclipstate"></p></div></div>
      <p class="small" id="glast" hidden></p>
      <button class="primary" id="gpractice">${svg('play')}${t('Latihan slide','Practise slides')}</button>
      <div class="pair"><button class="quiet" id="greplace">${label.replace}</button>
        <button class="quiet" id="gmore">${t('Video & timer','Video & timer')}</button></div>
      <p class="hint">${label.help}</p>
    </article>
    <article id="goptions" hidden>
      <h1>${t('Video dan timer','Video and timer')}</h1>
      <label class="timer">${t('Target durasi (menit)','Target time (minutes)')}<input id="gminutes" type="number" inputmode="numeric" min="1" max="240" placeholder="40"></label>
      <p class="small">${t('PIC akan menerima usulan timer panggung ini.','The organiser will see your requested Stage timer.')}</p>
      <button id="gvideo">${t('Sisipkan video','Insert a video')}</button>
      <p id="grequests" class="small" role="status" hidden></p>
      <button id="gfinish" class="primary">${t('Selesai','Done')}</button>
    </article>
    <article id="gp" hidden>
      <div class="pair topline"><strong id="gpage" aria-live="polite"></strong>
        <span id="gelapsed" class="elapsed" role="timer"></span>
        <button id="gexit" class="glyph" aria-label="${label.back}">${svg('close')}</button></div>
      <div class="card"><img alt=""><video id="gmovie" playsinline controls hidden></video><span class="cliphint" hidden></span></div>
      <div class="pair navline"><button id="gprev" class="glyph" aria-label="${t('Sebelumnya','Previous')}">${svg('prev')}</button>
        <span class="small upcoming"><img id="gupcoming" alt="" hidden><span id="gnextlabel"></span></span>
        <button id="gnext" class="glyph" aria-label="${t('Berikutnya','Next')}">${svg('next')}</button></div>
      <div class="note"><button class="primary" id="gend" hidden>${t('Selesai latihan','Finish rehearsal')}</button><button id="gaction"></button><div id="gnotes" hidden>
        <label for="gnote">${t('Catatan di perangkat ini','Notes on this device')}</label>
        <button id="gcloseNote" class="quiet">${t('Tutup','Close')}</button>
        <textarea id="gnote" rows="2" maxlength="2400"></textarea></div></div>
    </article>
    <article id="gsummary" hidden>
      <h1>${t('Latihan selesai','Rehearsal complete')}</h1>
      <strong id="gduration"></strong><p id="gremaining"></p>
      <button id="greturn" class="primary">${t('Kembali ke materi','Back to slides')}</button>
    </article>
    <article id="gerror" hidden><h1>${t('Periksa materi','Check presentation')}</h1>
      <p id="gproblem" class="alert" role="alert"></p><button id="gretry">${label.retry}</button>
      <button id="gbackToFiles" class="quiet" hidden>${t('Kembali ke materi','Back to slides')}</button></article>
    <button id="gdiscard" class="quiet" hidden>${t('Batalkan unggahan ini','Cancel this upload')}</button>
    <input hidden id="gupload" type="file" multiple accept=".pdf,.pptx,.jpg,.jpeg,.webp,.png">
    <input hidden id="gclip" type="file" accept=".mp4,video/mp4">
  `;
  root.querySelector('.top').prepend(brand);
  const main = document.querySelector('main');
  main.hidden = true;
  document.body.append(root);
  // A typed invitation and the event list navigate between pages in the same tab.
  const splash = root.querySelector('#splash');
  try {
    splash.hidden = !!sessionStorage.getItem('remote.opened');
    sessionStorage.setItem('remote.opened','1');
  } catch { splash.hidden = false; }
  if (!splash.hidden) {
    const dismiss = () => {
      splash.remove();
      window.removeEventListener('pointerdown',dismiss);
      window.removeEventListener('keydown',dismiss);
    };
    window.addEventListener('pointerdown',dismiss);
    window.addEventListener('keydown',dismiss);
    if(matchMedia('(prefers-reduced-motion: reduce)').matches)dismiss();
    else setTimeout(dismiss,620);
  }
  const el = name=>root.querySelector('#g'+name);
  const text = (name,content)=>el(name).textContent=content;
  const tap = (name,fn)=>el(name).onclick=fn;
  const mode = root.querySelector('.mode');
  let info, view, timer, transfer, busy=false, epoch=0, page=0, pages=[], insert=false, retry, replacing;
  let practiceUpdated=false, presentation;
  const cache=slideCache();
  let draft, resumeTimer, failures=0, restore=!!code;
  const changed=t('File atau materi berubah. Periksa materi sebelum mengirim lagi.',
    'The file or presentation changed. Check your slides before sending again.');
  const note = el('notes').querySelector('textarea');
  function heading(reconnecting=false) {
    mode.classList.toggle('reconnecting',reconnecting);
    mode.textContent = reconnecting ? t('Menyambung ulang…','Reconnecting…') :
      presentation ? presentation.name :
      view==='hold' ? t('Ibadah berlangsung','Service in progress') :
      view!=='p' ? '' : insert ? t('Posisi video','Video placement') : t('Latihan pribadi','Private rehearsal');
  }
  function show(name, focus) {
    if (view===name) return;
    el(name).classList.toggle('returning',!!view && ['url','options','p','summary','error'].includes(view));
    view=name;
    heading();
    root.querySelectorAll('article').forEach(a=>a.hidden=a!==el(name));
    if (focus && !root.hidden) el(focus).focus({preventScroll:true});
  }
  function interrupt() {
    stopPractice();
    practiceUpdated=false;
    epoch++;
    clearTimeout(timer);
    forget();
    busy=false;
    transfer?.abort();
    transfer=null;
    replacing=null;
    el('cancel').hidden=true;
    if(root.contains(document.activeElement))document.activeElement.blur();
  }
  if(!code)return speakerEvents(root,t);
  void cache.prune();
  const home=document.createElement('button');
  home.className='home';
  home.innerHTML=svg('prev')+t('Acara saya','My events');
  home.onclick=()=>location.replace('/remote/?list');
  brand.replaceWith(home);
  const mine=t('Giliran Anda','Your turn');
  let lastView='', segmentTick;
  function segmentClock(node,seconds){
    clearInterval(segmentTick);
    node.hidden=seconds==null;
    if(node.hidden)return;
    const start=performance.now();
    function tick(){
      const elapsed=seconds+Math.round((performance.now()-start)/1000);
      const hours=Math.floor(elapsed/3600);
      const two=n=>String(n).padStart(2,'0');
      const value=(hours?hours+':':'')+two(Math.floor(elapsed/60)%60)+':'+two(elapsed%60);
      node.textContent=value;
      node.setAttribute('aria-label',t('Durasi segmen ','Segment elapsed ')+value);
    }
    tick();
    segmentTick=setInterval(tick,1000);
  }
  function timeline(status,video) {
    const {segments,current,progress,before,after,remaining}=status;
    const list=el('segments');
    const ready=!!status.getReady && !status.stale && !video;
    if(!status.stale && segments && !video)readyCue(code,status.getReady);
    let note=status.stale?t('Menunggu kabar dari operator','Waiting for a booth update'):'';
    const heading=ready?t('Bersiaplah','Get ready'):t('Siaga','Standby');
    if(el('standbyTitle').textContent!==heading)text('standbyTitle',heading);
    el('standbyTitle').classList.toggle('soon',ready);
    if(!ready && !status.stale && before>0)note=t(before+' segmen lagi sebelum giliran Anda.',before+' segment'+(before>1?'s':'')+' before your turn.');
    const where=after?t('Setelah ','After ')+after:'';
    if(el('standbyNote').textContent!==note)text('standbyNote',note);
    el('standbyNote').hidden=!note;
    text('where',where);
    el('where').hidden=!where;
    list.hidden=!segments || !!video;
    const key=JSON.stringify([segments?.map(s=>s.name),current,!!progress]);
    if(lastView!==key) {
      lastView=key;
      list.replaceChildren();
      const previous=Number(list.dataset.current);
      list.dataset.current=current;
      segments?.forEach((s,index)=>{
        const li=document.createElement('li');
        const title=document.createElement('b');
        title.textContent=s.name||t('Segmen ','Segment ')+(index+1);
        const state=document.createElement('small');
        if(index===current){
          li.setAttribute('aria-current','step');
          const group=document.createElement('span');
          group.className='segment-time';
          state.className='air';
          state.textContent=t('Tayang','Live');
          const elapsed=document.createElement('small');
          elapsed.setAttribute('role','timer');
          group.append(state,elapsed);
          title.append(group);
        }else title.append(state);
        li.append(title);
        if(index===current){
          if(progress){
            const card=document.createElement('p');
            card.className='card-title';
            const label=document.createElement('p');
            label.className='last-card';
            const bar=document.createElement('div');
            bar.className='live-track';
            bar.setAttribute('role','progressbar');
            bar.setAttribute('aria-label',title.firstChild.textContent);
            li.append(card,label,bar);
          }
          const time=document.createElement('p');
          time.className='video-remaining';
          time.setAttribute('role','timer');
          li.append(time);
        }
        list.append(li);
      });
      if(segments && previous!==current)requestAnimationFrame(()=>{
        const active=list.querySelector('[aria-current]');
        if(!active || list.hidden)return;
        const box=active.getBoundingClientRect(), viewport=list.getBoundingClientRect();
        if(box.top<viewport.top || box.bottom>viewport.bottom)
          list.scrollTop+=box.top-viewport.top-(viewport.height-box.height)/2;
      });
    }
    segments?.forEach((segment,index)=>{
      if(index===current)return;
      const li=list.children[index];
      li.classList.toggle('mine',segment.mine && !segment.done && !segment.skipped);
      li.querySelector('small').textContent=segment.skipped?t('Dilewati','Skipped'):
        segment.done?t('Selesai','Done'):segment.mine?mine:'';
    });
    const elapsed=list.querySelector('.segment-time [role=timer]');
    if(elapsed)segmentClock(elapsed,status.segmentElapsed);
    // Preserve the track and its animation when the booth changes cards in this segment.
    const bar=list.querySelector('[role=progressbar]');
    if(bar && progress){
      const {kind,number,total}=progress;
      const card=list.querySelector('.card-title');
      card.hidden=!progress.title;
      card.textContent=progress.title||'';
      const label=list.querySelector('.last-card');
      const place=(kind==='song'?t('Lagu ','Song '):t('Kartu ','Card '))+number+t(' dari ',' of ')+total;
      label.textContent=place;
      if(number===total){
        const last=document.createElement('span');
        last.textContent=t('Kartu terakhir','Last card');
        label.append(last);
      }
      bar.setAttribute('aria-valuenow',number);
      bar.setAttribute('aria-valuemax',total);
      bar.setAttribute('aria-valuetext',place);
      fillTrack(bar,number,total);
    }
    const time=list.querySelector('.video-remaining');
    if(time){
      time.hidden=!remaining;
      time.textContent=remaining?t('Sisa video ','Video remaining ')+clock(remaining):'';
    }
  }
  function standby(locked,video,status={}) {
    clearInterval(segmentTick);
    if(locked===false){
      readyCue(code,false);
      if(presentation){
        presentation=null;
        main.hidden=true;root.hidden=false;
        view=null;
        start();
        return;
      }
    }
    if(presentation || locked===true){
      if(presentation && !status.segments && presentation.segments.length)
        status={...status,segments:presentation.segments};
      timeline(status,video);
      el('liveclip').hidden=!video;
      if(video){
        const bar=el('played');
        if(video.duration && video.elapsed!=null){
          bar.max=video.duration; bar.value=video.elapsed;
          text('position',clock(video.elapsed)+' / '+clock(video.duration));
        }else{bar.removeAttribute('value');text('position','')}
        el('stageTime').hidden=!video.timer;
        if(video.timer)text('stageTime',t('Panggung ','Stage ')+(video.timer[0]<0?'+':'')+
          clock(Math.abs(video.timer[0]))+(video.timer[1]?'':t(' · Jeda',' · Paused')));
        el('following').hidden=el('continuation').hidden=!video.next;
        picture(el('continuation').querySelector('img'),video.next);
      }
      if(!root.hidden && view==='hold')return;
      interrupt();
      main.hidden=true;root.hidden=false;
      show('hold');
    } else if(root.hidden || view==='hold'){
      main.hidden=true;root.hidden=false;
      view=null;
      refresh();
    }
  }
  function fail(message,again) {
    if(view==='hold' || root.hidden)return;
    retry = again;
    el('backToFiles').hidden=!again || !info;
    text('problem',message);
    text('retry',again ? label.retry : label.back);
    show('error','retry');
  }
  async function request(route='', body, previous) {
    const r = await fetch(path+route,{method:body?'POST':'GET',cache:'no-store',
      headers:body?{'Content-Type':'application/json',...(previous ? {'If-Match':'"'+previous+'"'}:{})}:{},body:body?JSON.stringify(body):undefined});
    if (!r.ok) throw Object.assign(new Error(fault(r.status,await r.text())),{status:r.status});
    return r.json();
  }
  function fault(status,reason) {
    if (status===409 && reason.includes('service is live')) standby(true);
    if (status===404 || status===401 || status===403) return label.unavailable;
    if (status===413) return t('File terlalu besar. Maksimum 64 MB untuk slide, 24 MB untuk gambar dan 512 MB untuk video.','File too large. Slides up to 64 MB, images 24 MB, video 512 MB.');
    if (status===429) return t('Tunggu sebentar, lalu coba lagi.','Please wait a moment and retry.');
    if (/Canva/i.test(reason)) return t('Di Canva, pilih Bagikan lalu Tautan tampilan publik. Salin tautan itu atau kirim PDF.','In Canva, select Share, then Public view link. Copy that link or send a PDF.');
    if (/drive|anyone/i.test(reason)) return t('Di Drive, pilih Siapa saja yang memiliki link dan Pelihat. Izinkan download.','In Drive, share with anyone with the link as a viewer. Allow downloads.');
    if (status===415) return t('Gunakan PDF, PPTX, JPG, PNG atau MP4.','Use PDF, PPTX, JPG, PNG or MP4.');
    return label.failed;
  }
  function picture(img,slide) {
    const src = slide && path+'/'+slide.version+'/'+slide.n+(slide.build || slide.step>1 ? '?step='+slide.step : '');
    if (img.dataset.src === src) return;
    img.removeAttribute('src');
    img.dataset.src=src || '';
    if (!src) return;
    // The same-origin request carries the paired cookie. Let the browser
    // cancel a replaced image and decode it without a base64 copy.
    img.onerror=()=>{
      if(img.dataset.src!==src)return;
      img.dataset.src='';
      img.alt=t('Pratinjau tidak tersedia','Preview unavailable');
      if(view==='p')refresh();
    };
    img.alt='';
    img.src=src;
  }
  function slides() {
    const docs=info.files.filter(f=>f.kind!=='video');
    if(info.canva) return [{...info.canva, version:info.canva.id}];
    return docs;
  }
  function sourcePages(docs) {
    return docs.flatMap(f=>Array.from({length:f.check.pages||0},(_,i)=>({version:f.version,n:i+1})));
  }
  // An in-place PowerPoint edit keeps the same target but retires the old image URLs.
  function practiceKey(data) {
    return JSON.stringify([data.target,data.canva?.id,data.files.map(f=>[f.version,f.after,f.reference]),data.order]);
  }
  function clipStatus(f) {
    if(f.reference)return t('Hanya referensi','Reference only');
    if(f.check.state==='error')return t('Video tidak bisa diputar. Hubungi PIC.','Video unavailable. Contact the organiser.');
    if(f.placed)return t('Sudah masuk urutan tayang','Added to the playback order');
    if(!f.after)return t('Video diterima. PIC akan memilih posisi.','Video received. The organiser will choose a position.');
    return t('Video diterima · usulan setelah slide ','Video received · requested after slide ')+f.after;
  }
  function render() {
    const docs=slides();
    el('link').hidden=!info.driveAvailable && !info.canvaAvailable;
    text('link',info.driveAvailable && info.canvaAvailable ? t('Canva atau Google Drive','Canva or Google Drive') :
      info.driveAvailable ? 'Google Drive' : 'Canva');
    el('link').insertAdjacentHTML('afterbegin',svg('link'));
    text('public',[info.canvaAvailable?t('Canva · Bagikan → Tautan tampilan publik.','Canva · Share → Public view link.'):null,
      info.driveAvailable?t('Drive · Siapa saja yang memiliki link → Pelihat.','Drive · Anyone with the link → Viewer.'):null].filter(Boolean).join(' '));
    if (info.preparing) {
      progress(label.prepare,info.preparing.completed||0,info.preparing.total,t('Anda boleh menutup halaman ini.','You can close this page.'));
      return;
    }
    const pending=info.upload;
    const discard=el('discard');
    discard.hidden=!pending;
    const container=el(docs.length ? 'done' : 'start');
    if(discard.parentElement!==container)container.insertBefore(discard,container.querySelector('.hint'));
    text('replace',pending ? t('Pilih ulang file','Reselect files') : label.replace);
    if(pending && pending.received.length===pending.total && !pending.failed){
      const done=pending.checked||0;
      const status=pending.total>1 ? t('Sudah diperiksa ','Checked ')+done+' / '+pending.total+' · ' : '';
      progress(label.prepare,done,pending.total>1?pending.total:0,status+t('Anda boleh menutup halaman ini.','You can close this page.'));
      return;
    }
    const resume=pending?.failed?t('Pilih ulang file yang dapat dibuka.','Choose a working file.') :
      pending ? t('Pilih kembali kumpulan gambar yang sama untuk melanjutkan.','Reselect the same images to resume.')+
        ' ('+pending.received.length+'/'+pending.total+')' : '';
    el('desc').hidden=!resume;
    text('desc',resume);
    if (!docs.length) { show('start'); return; }
    const checking=docs.some(f=>f.check.state==='checking');
    const broken=docs.some(f=>f.check.state==='error');
    const pages=sourcePages(docs);
    text('state',info.assigned?t('Presentasi dipilih','Presentation selected'):
      broken || info.files.some(f=>f.check.state==='error') ? t('Periksa materi bersama PIC.','Check slides with your organiser.') :
      info.files.length && info.files.every(f=>f.arrived)?t('Siap di booth','Ready at booth'):t('Tersimpan · Menunggu booth','Saved · Awaiting booth'));
    text('name',docs.length===1?docs[0].name:docs.length+t(' gambar',' images'));
    const timing=info.timer ? t('Timer panggung ','Stage timer ')+clock(info.timer) :
      info.minutes ? t('Usulan ','Requested ')+info.minutes+t(' menit',' min') : '';
    const delta=docs.find(f=>f.check.changes)?.check.changes;
    const revised=delta?.added ? delta.added+t(' slide baru',' new slides') :
      delta?.changed ? delta.changed+t(' slide berubah',' changed slides') : '';
    const detail=pages.length ? [docs.length===1?pages.length+' slide'+(english&&pages.length>1?'s':''):'',
      revised || (info.order?.length?t('Urutan tayang','Playback order'):t('Pratinjau kiriman','Submitted slides')),timing].filter(Boolean).join(' · '):
      t('Tim multimedia akan memeriksa tampilan.','The media team will verify playback.');
    const affected=docs.find(f=>f.check.mediaPages?.length)?.check.mediaPages;
    const mediaNote=affected ? t('Periksa media bersama PIC di slide ','Check the media with your organiser on slide ')+
      affected[0]+(affected.length>1?t(' dan '+(affected.length-1)+' lainnya.',' and '+(affected.length-1)+' more.'):'.') : '';
    text('detail2',resume || (broken?t('Periksa file bersama PIC.','Check the file with your organiser.'):checking?label.prepare:mediaNote||detail));
    try {
      const last=localStorage.getItem('mp-practice-'+code+'-'+info.target);
      el('last').hidden=!last;
      if(last)text('last',t('Latihan terakhir','Last rehearsal')+' · '+last);
    }catch{}
    if(info.orderPending)text('detail2',t('Menunggu urutan slide dari operator.','Waiting for the slide order from the operator.'));
    const ok=!info.orderPending && docs.some(f=>f.check.pages>(f.check.hidden?.length||0)) && !checking && !broken;
    el('cover').hidden=el('practice').hidden=el('video').hidden=!ok;
    const first=info.order?.find(p=>!p.video) || pages.find(p=>!docs.find(f=>f.version===p.version)?.check.hidden?.includes(p.n));
    picture(el('cover').querySelector('img'),ok?first:null);
    if(document.activeElement!==el('minutes')) el('minutes').value=info.minutes||'';
    const clips=info.files.filter(f=>f.kind==='video');
    const latest=clips.at(-1);
    el('receipt').hidden=el('requests').hidden=!latest;
    if(latest){
      text('clipname',latest.name);
      text('clipstate',clipStatus(latest));
      el('receipt').classList.toggle('problem',!latest.reference&&latest.check.state==='error');
      text('requests',clips.map(f=>f.name+' · '+clipStatus(f)).join('\n'));
    }
    show('done');
    if(practiceUpdated && !checking){
      practiceUpdated=false;
      text('state',t('Materi diperbarui','Slides updated'));
      el(ok?'practice':'replace').focus();
    }
  }
  async function refresh() {
    if (root.hidden || busy || draft) return;
    const point=++epoch;
    clearTimeout(timer);
    try {
      const result=await request();
      if (point!==epoch || root.hidden) return;
      if(result.locked){standby(true);return}
      if(mode.classList.contains('reconnecting'))heading();
      if (view==='p' && practiceKey(info)!==practiceKey(result)) {
        stopPractice();view=null;practiceUpdated=true;
      }
      info=result;
      if(restore){
        restore=false;
        try{
          const vault=await cache.open(code,info.uploadScope);
          const saved=await vault?.restore();
          if(point!==epoch || root.hidden)return;
          if(saved){draft=saved;void sendSlides(true);return}
        }catch{await cache.clear(code)}
        if(point!==epoch || root.hidden)return;
      }
      if(info.problem) { fail(fault(400,'Canva'));return; }
      if (!view || ['work','done'].includes(view) || view==='start'&&!replacing) render();
    } catch (e) {
      if(point!==epoch || root.hidden)return;
      if(e.message===label.unavailable){
        forget();
        stopPractice();
        fail(label.unavailable,refresh);
      }else{
        // A failed status read says nothing about the upload. Preserve the active rehearsal.
        if(!view)progress(t('Memeriksa status…','Checking status…'));
        heading(true);
      }
    } finally {
      if(point===epoch && !root.hidden && view!=='error' && view!=='hold') timer=setTimeout(refresh,
        mode.classList.contains('reconnecting') ? 3000 :
        info?.preparing || info?.upload || info?.files.some(f=>f.check.state==='checking') || info?.canva?.check.state==='checking'?1400:10000);
    }
  }
  function progress(title,n,total,detail) {
    text('progress',title);text('detail',detail||'');
    if(total){el('bar').max=total;el('bar').value=n;}
    else el('bar').removeAttribute('value');
    show('work');
  }
  function upload(file,index,total,after,batch,digest) {
    return new Promise((resolve,reject)=>{
      if (!busy || view==='hold' || root.hidden) return reject(new Error());
      const x=transfer=new XMLHttpRequest();
      x.onabort=()=>reject(new Error());
      x.onloadend=()=>{if(transfer===x) transfer=null};
      const prev=!after && draft?.previous;
      x.open('POST',path+'/file'+(prev?'/'+prev:''));
      x.setRequestHeader('X-File-Name',encodeURIComponent(file.name));
      if(after) x.setRequestHeader('X-After-Slide',String(after));
      else {
        x.setRequestHeader('X-Slide-Batch',batch);
        x.setRequestHeader('X-Slide-Index',String(index));
        x.setRequestHeader('X-Slide-Count',String(total));
        x.setRequestHeader('X-Slide-Digest',digest);
        if(draft.scope)x.setRequestHeader('X-Slide-Scope',draft.scope);
        if(!index && draft.before)x.setRequestHeader('X-Slide-Before',draft.before);
      }
      if(prev) x.setRequestHeader('If-Match','"'+prev+'"');
      const detail=(total>1?(index+1)+' / '+total+' · ':'')+file.name;
      progress(t('Mengirim…','Sending…'),0,file.size,detail);
      x.upload.onprogress=e=>{
        if(transfer===x && e.lengthComputable) progress(e.loaded===e.total?t('Memeriksa file…','Checking file…'):
          t('Mengirim ','Sending ')+Math.floor(100*e.loaded/e.total)+'%',e.loaded,e.total,detail);
      };
      x.onload=()=>x.status>=200 && x.status<300?resolve():
        reject(Object.assign(new Error(fault(x.status,x.responseText)),{status:x.status}));
      x.onerror=x.ontimeout=()=>reject(new Error(index && total>1 ?
        t(index+' dari '+total+' gambar sudah diterima. Lanjutkan dari gambar '+(index+1)+'.',
          index+' of '+total+' images received. Resume at image '+(index+1)+'.') : label.failed));
      x.timeout=900000;
      x.send(file);
    });
  }
  async function send(action,again) {
    if (busy || root.hidden || view==='hold') return;
    busy=true;const point=++epoch;clearTimeout(timer);
    try {
      await action();
      if(point!==epoch)return;
      replacing=null;el('cancel').hidden=true;
      view=null;
      busy=false;
      await refresh();
    } catch(e) {
      if(point!==epoch)return;
      busy=false;
      fail(e.message===label.unavailable?e.message:e.message||label.failed,again);
    }
  }
  tap('file',()=>el('upload').click());
  for(const picker of ['upload','clip']) el(picker).onchange=event=>{
    const files=Array.from(event.target.files);
    event.target.value='';
    if(!files.length || view==='hold' || root.hidden) return;
    if(files.length>24 || files.length>1 && files.some(f=>!/\.(jpe?g|png|webp)$/i.test(f.name))){
      fail(t('Pilih satu presentasi atau maksimal 24 gambar.','Choose one presentation or up to 24 images.'));return;
    }
    if (files.length>1) files.sort((a,b)=>a.name.localeCompare(b.name,undefined,{numeric:true}));
    if(picker==='clip'){
      if(view!=='p' || !insert || !pages[page])return;
      const after=pages[page].index;
      const minutes=readMinutes();
      send(async()=>{
        if(minutes!==(info.minutes??null))await request('/options',{minutes});
        await upload(files[0],0,1,after);
      });
      return;
    }
    draft={files,scope:info.uploadScope,created:Date.now(),
      previous:typeof replacing==='string' && /\.(pdf|pptx)$/i.test(files[0].name)?replacing:undefined,
      before:info.upload && info.upload.batch+':'+info.upload.received.length};
    void sendSlides(false);
  };
  function forget(){
    clearTimeout(resumeTimer);
    void cache.clear(code,draft?.created);
    draft=null;
    failures=0;
    el('stopUpload').hidden=true;
  }
  async function sendSlides(restoring){
    if(!draft || busy || root.hidden || view==='hold')return;
    busy=true;
    clearTimeout(timer);
    clearTimeout(resumeTimer);
    const point=++epoch, current=draft;
    const {files,scope,created}=current;
    const hash=async bytes=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),
      v=>v.toString(16).padStart(2,'0')).join('');
    const failChanged=()=>{throw Object.assign(new Error(changed),{status:409})};
    el('stopUpload').hidden=false;
    try{
      if(!current.digests || restoring){
        let vault;
        if(!restoring)vault=await cache.open(code,scope).catch(()=>null);
        const digests=[];
        for(const [i,f] of files.entries()){
          if(point!==epoch)return;
          progress(t('Memeriksa file…','Checking files…'),i,files.length,f.name);
          if(f.size>(/\.(pdf|pptx)$/i.test(f.name)?64:24)*1024*1024)
            throw Object.assign(new Error(fault(413,'')),{status:413});
          const bytes=await f.arrayBuffer().catch(failChanged);
          digests.push(await hash(bytes));
          if(vault && point===epoch){
            try{await vault.write(created,i,bytes)}catch{vault=null;await cache.clear(code,created)}
          }
        }
        const batch=await hash(new TextEncoder().encode(JSON.stringify(digests)));
        if(point!==epoch)return;
        if(restoring && batch!==current.batch)failChanged();
        Object.assign(current,{digests,batch});
        if(vault){
          const meta={batch,names:files.map(f=>f.name),before:current.before,previous:current.previous};
          await vault.write(created,-1,new TextEncoder().encode(JSON.stringify(meta))).catch(()=>cache.clear(code,created));
        }
      }
      if(point!==epoch)return;
      const data=await request();
      if(point!==epoch)return;
      if(data.locked){standby(true);return}
      const {batch,digests,before}=current;
      if(!cache.valid(created) || scope!==data.uploadScope || data.preparing)failChanged();
      const pending=data.upload;
      let start=0;
      if(pending && !pending.failed && pending.batch===batch && pending.total===files.length &&
          pending.received.every((d,i)=>digests[i]===d))start=pending.received.length;
      else if(pending ? restoring || before!==pending.batch+':'+pending.received.length ||
          !pending.failed && batch===pending.batch : before)failChanged();
      for(let i=start;i<files.length;i++){
        if(point!==epoch)return;
        if(!cache.valid(created))failChanged();
        await upload(files[i],i,files.length,null,batch,digests[i]);
      }
      if(point!==epoch)return;
      forget();
      replacing=null;el('cancel').hidden=true;
      view=null;busy=false;
      await refresh();
    }catch(e){
      if(point!==epoch)return;
      busy=false;
      if((!e.status || e.status>=500) && current.batch && cache.valid(created)){
        progress(t('Unggahan akan dilanjutkan saat terhubung.','Upload will resume when connected.'),
          null,null,files.length>1?files.length+t(' gambar',' images'):files[0].name);
        resumeTimer=setTimeout(()=>sendSlides(false),Math.min(30000,1500*2**failures++));
      }else{
        forget();
        fail(e.status===409?changed:e.message||label.failed,refresh);
      }
    }finally{
      if(point!==epoch && current!==draft)void cache.clear(code,created);
    }
  }
  tap('stopUpload',()=>{
    const selected=draft;
    interrupt();
    view=null;
    send(async()=>{
      const result=await request(), pending=result.upload;
      if(pending && result.uploadScope===selected?.scope && pending.batch===selected.batch &&
          pending.received.length<pending.total)
        await request('/options',{discard:pending.batch,count:pending.received.length});
    });
  });
  window.addEventListener('online',()=>{if(draft && !busy)void sendSlides(false)});
  tap('link',()=>show('url','input'));
  el('url').querySelector('form').onsubmit=e=>{
    e.preventDefault();
    const link=el('input').value.trim();
    if(!/^https:\/\/(canva\.link|www\.canva\.com|drive\.google\.com|docs\.google\.com)\//i.test(link)){
      fail(t('Gunakan tautan Canva atau Google Drive.','Use a Canva or Google Drive link.'),()=>show('url','input'));return;
    }
    progress(label.prepare);
    const prev=typeof replacing==='string' && !/canva\./i.test(link) ? replacing : '';
    send(()=>request('/link'+(prev?'/'+prev:''),{link},prev));
  };
  tap('back',()=>show('start','link'));
  tap('retry',()=>{if(retry) {view=null;retry()}else if(info)show('start','file');else refresh()});
  tap('backToFiles',()=>{replacing=null;el('cancel').hidden=true;view=null;refresh()});
  tap('discard',()=>{
    const pending=info?.upload;
    if(pending)send(()=>request('/options',{discard:pending.batch,count:pending.received.length}));
  });
  tap('cancel',()=>{replacing=null;render()});
  tap('replace',()=>{
    if(info.upload){el('upload').click();return}
    replacing=info.files.find(f=>f.kind==='application')?.version||true;
    el('cancel').hidden=false;show('start','file');
  });
  tap('more',()=>show('options','minutes'));
  const readMinutes=()=>el('minutes').value?Number(el('minutes').value):null;
  tap('finish',()=>{
    if(!el('minutes').reportValidity())return;
    const minutes=readMinutes();
    if (minutes===(info.minutes??null)) return render();
    send(()=>request('/options',{minutes}));
  });
  let started, interval, target, original=[], noteOpen=false;
  const clock=seconds=>Math.floor(Math.abs(seconds)/60)+':'+String(Math.abs(seconds)%60).padStart(2,'0');
  function updateTime(){
    const elapsed=Math.floor((performance.now()-started)/1000);
    const left=target?target-elapsed:elapsed;
    text('elapsed',(left<0?'+':'')+clock(left));
    el('elapsed').classList.toggle('late',left<0);
    el('elapsed').setAttribute('aria-label',left<0?t('Lewat waktu','Over time'):target?t('Sisa waktu','Remaining'):t('Durasi','Elapsed'));
    return elapsed;
  }
  function clearMovie(){
    const movie=el('movie');
    movie.onerror=null;
    if(movie.hasAttribute('src')){movie.pause();movie.removeAttribute('src');movie.load()}
    movie.hidden=true;
  }
  function stopPractice(){
    clearInterval(interval);
    clearMovie();
  }
  function draw(){
    const current=pages[page];
    if(!current)return;
    clearMovie();
    const next=pages[page+1];
    const hint=el('p').querySelector('.cliphint');
    const index=current.index??page+1;
    const clip=insert && info.files.find(f=>f.after===index && !f.reference);
    text('page',current.video?'Video':'Slide '+index+' / '+original.length+(current.step>1?' · '+current.step:''));
    text('nextlabel',insert?t('Pilih posisi','Choose position'):!next?t('Akhir materi','End of slides'):
      next.video?'Video · '+next.name+(next.seconds?' · '+clock(next.seconds):''):
      t('Berikutnya','Up next')+'\n'+(next.index===index&&!current.video?t('Langkah ','Step ')+next.step:'Slide '+next.index));
    const showNext=!insert && next && !next.video;
    el('upcoming').hidden=!showNext;
    picture(el('upcoming'),showNext?next:null);
    const image=el('p').querySelector('.card img');
    image.hidden=!!current.video;
    picture(image,current.video?null:current);
    el('prev').disabled=page===0;
    el('next').disabled=!next;
    el('end').hidden=insert||!!next;
    text('action',insert?t('Kirim video setelah slide ','Send video after slide ')+index:t('Catatan pribadi','Private notes'));
    hint.hidden=!clip;
    hint.textContent=clip?t('Video sesudah slide ini','Video follows'):'';
    if(current.movie || current.video){
      const movie=el('movie');
      const unavailable=()=>{
        movie.hidden=true;
        hint.hidden=false;
        hint.textContent=current.video ? current.name+t(' · Pratinjau tidak tersedia',' · Preview unavailable'):
          t('Pratinjau gambar','Still preview');
      };
      if(!current.version)unavailable();
      else{
        movie.hidden=false;
        movie.onerror=unavailable;
        movie.src=path+'/'+current.version+'/'+(current.video?'0':current.n+'?step='+current.step+'&movie=1');
        movie.play().catch(()=>{ /* Native controls allow playback after a user gesture. */ });
      }
    }
    el('notes').hidden=insert || current.video || !noteOpen;
    el('action').hidden=!!current.video || !el('notes').hidden;
    try {note.value=localStorage.getItem(noteKey())||''}catch{note.value=''}
  }
  const noteKey=()=> 'mp-note-'+code+'-'+pages[page].version+'-'+pages[page].n;
  note.oninput=()=>{try {localStorage.setItem(noteKey(),note.value)}catch{note.setCustomValidity(t('Penyimpanan tidak tersedia.','Storage unavailable.'));note.reportValidity()}};
  function practice(clip) {
    insert=clip;page=0;noteOpen=false;
    // Reopening video placement must use the original numbers, including hidden slides.
    original=sourcePages(slides());
    if(insert){
      pages=original.map((p,i)=>({...p,index:i+1})).filter(p=>
        !slides().find(f=>f.version===p.version)?.check.hidden?.includes(p.n));
    }else{
      const draft=original.flatMap((p,i)=>{
        if(slides().find(f=>f.version===p.version)?.check.hidden?.includes(p.n))return [];
        const builds=slides().find(f=>f.version===p.version)?.check.builds?.[p.n-1]??[false];
        const videos=info.files.filter(f=>f.after===i+1&&!f.reference).map(f=>({...f,video:true,seconds:f.check.seconds}));
        return [...builds.map((movie,k)=>({...p,step:k+1,movie})),...videos];
      });
      pages=(info.order?.length?info.order:draft).map(p=>({...p,
        index:original.findIndex(o=>o.n===p.n&&o.version===p.version)+1,
        build:!!slides().find(f=>f.version===p.version)?.check.builds}));
      target=info.timer||info.minutes*60||0;
      started=performance.now();
      updateTime();interval=setInterval(updateTime,500);
    }
    if(!pages.length){stopPractice();render();return}
    el('elapsed').hidden=insert;
    draw();show('p','exit');
  }
  tap('play',()=>practice(false));tap('practice',()=>practice(false));tap('video',()=>{if(el('minutes').reportValidity())practice(true)});
  tap('prev',()=>{if(page>0){page--;draw()}});
  tap('next',()=>{if(page+1<pages.length){page++;draw();if(el('next').disabled&&!insert)el('end').focus()}});
  tap('exit',()=>{stopPractice();if(insert)show('options','video');else{render();el('practice').focus()}});
  tap('end',()=>{
    const elapsed=updateTime();
    stopPractice();
    const summary=target?'Target '+clock(target)+' · '+(elapsed>target?t('Lebih ','Over '):t('Sisa ','Remaining '))+clock(target-elapsed)
      : t('Latihan hanya di perangkat ini.','Private to this device.');
    text('duration',clock(elapsed));
    text('remaining',summary);
    try {localStorage.setItem('mp-practice-'+code+'-'+info.target,clock(elapsed)+(target?' · '+summary:''))}catch{}
    show('summary','return');
  });
  tap('return',()=>{render();el('practice').focus()});
  tap('action',()=>{
    if(insert){el('clip').click();return}
    noteOpen=true;el('action').hidden=true;el('notes').hidden=false;note.focus();
  });
  tap('closeNote',()=>{
    noteOpen=false;el('notes').hidden=true;el('action').hidden=false;el('action').focus();
  });
  document.addEventListener('keydown',event=>{
    if(root.hidden || event.target===note && event.key!=='Escape')return;
    if(event.key==='Escape'){
      if(view==='p' && !el('notes').hidden)el('closeNote').click();
      else if(view==='p')el('exit').click();else if(view==='options')render();else if(view==='url')el('back').click();
    }
    if(view==='p' && ['ArrowLeft','ArrowRight'].includes(event.key)){
      event.preventDefault();el(event.key==='ArrowLeft'?'prev':'next').click();
    }
  });
  heading();
  setTimeout(()=>{
    if(!view && !root.hidden)progress(t('Menyambungkan…','Connecting…'));
  },300);
  async function start(connect=()=>{}) {
    try{
      const event=await speakerDevice(code);
      if(event.presentation){
        presentation=event;
        connect();
        return;
      }
      for(const section of ['start','done']){
        const details=document.createElement('details');
        details.className='summary';
        const summary=document.createElement('summary');
        const own=event.segments.filter(segment=>segment.mine).map(segment=>segment.name).join(' · ');
        if(own){
          const part=document.createElement('small');
          part.textContent=own;
          summary.append(part);
        }
        const title=document.createElement('strong');
        title.textContent=event.name || t('Urutan acara','Running order');
        const schedule=document.createElement('span');
        schedule.textContent=eventDetails(event);
        summary.append(title,schedule);
        const items=document.createElement('ol');
        for(const segment of event.segments){
          const li=document.createElement('li');
          li.textContent=segment.name;
          if(segment.mine){
            li.className='mine';
            const label=document.createElement('small');
            label.textContent=' · '+mine;
            li.append(label);
          }
          items.append(li);
        }
        details.append(summary,items);
        el(section).prepend(details);
      }
      connect();
      refresh();
    }catch(e){
      const status=Number(e.message);
      if([401,403,404,409].includes(status))forget();
      fail(status===409?label.unavailable:status?fault(status,''):t('Periksa koneksi Anda.','Check your connection.'),()=>start(connect));
    }
  }
  return {
    start,
    standby,
    closed(){
      clearInterval(segmentTick);
      interrupt();
      main.hidden=true;root.hidden=false;view=null;
      fail(label.unavailable,()=>location.reload());
    },
    disconnected(){
      if(root.hidden || view==='hold')standby(true,null,{stale:true});
    },
    live(){
      clearInterval(segmentTick);
      if(root.hidden)return;
      interrupt();
      readyCue(code,false);
      root.hidden=true;main.hidden=false;
    }
  };
}

// An interrupted slide set is private to one paired browser, invitation and
// deck. The key comes only from a fresh, authorised status, never from disk.
// Store each encrypted file separately so large sets need one buffer at a time.
function slideCache() {
  const lifetime=3600000;
  let db;
  async function run(op,write=false){
    db??=new Promise((resolve,reject)=>{
      const r=indexedDB.open('remote-uploads',1);
      r.onupgradeneeded=()=>r.result.createObjectStore('slides');
      r.onerror=()=>reject(r.error);
      r.onsuccess=()=>resolve(r.result);
    });
    const database=await db;
    return new Promise((resolve,reject)=>{
      const tx=database.transaction('slides',write?'readwrite':'readonly');
      const req=op(tx.objectStore('slides'));
      tx.oncomplete=()=>resolve(req?.result);
      tx.onabort=()=>reject(tx.error);
    });
  }
  function valid(created){
    const now=Date.now();
    return now>=created && now-created<lifetime;
  }
  async function prune(events){
    try{
      const keys=await run(store=>store.getAllKeys());
      const stale=keys.filter(([code,created])=>!valid(created) ||
        events && !events.some(e=>e.code===code && !e.locked));
      if(stale.length)await run(store=>{for(const k of stale)store.delete(k)},true);
    }catch{/* Storage may be disabled. The current selection can still be sent. */}
  }
  async function clear(code,created){
    const prefix=created?[code,created]:[code];
    try{await run(store=>store.delete(IDBKeyRange.bound(prefix,[...prefix,[]])),true)}catch{}
  }
  async function open(code,scope){
    if(!scope)return;
    const raw=Uint8Array.from(scope.match(/../g),pair=>parseInt(pair,16));
    const key=await crypto.subtle.importKey('raw',raw,'AES-GCM',false,['encrypt','decrypt']);
    const encoder=new TextEncoder();
    const params=(iv,id)=>({name:'AES-GCM',iv,additionalData:encoder.encode(JSON.stringify(id))});
    const read=async id=>{
      const {iv,bytes}=await run(store=>store.get(id));
      return crypto.subtle.decrypt(params(iv,id),key,bytes);
    };
    return {
      async write(created,i,data){
        const id=[code,created,i],iv=crypto.getRandomValues(new Uint8Array(12));
        const bytes=await crypto.subtle.encrypt(params(iv,id),key,data);
        await run(store=>store.put({iv,bytes},id),true);
      },
      async restore(){
        const id=await run(store=>store.getKey(IDBKeyRange.bound([code],[code,[]])));
        if(!id)return;
        const [,created,i]=id;
        if(i!==-1 || !valid(created)){await clear(code,created);return}
        const meta=JSON.parse(new TextDecoder().decode(await read(id)));
        const files=[];
        for(const [index,name] of meta.names.entries()){
          const bytes=await read([code,created,index]);
          files.push(new File([bytes],name));
        }
        return {...meta,created,scope,files};
      },
    };
  }
  return {open,prune,clear,valid};
}

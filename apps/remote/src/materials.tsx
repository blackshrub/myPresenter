import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { ActivityIndicator, Animated, BackHandler, Text, View } from 'react-native';
import { Image } from 'expo-image';
import { getDocumentAsync } from 'expo-document-picker';
import { useVideoPlayer, VideoView } from 'expo-video';
import { useKeepAwake } from 'expo-keep-awake';
import { forgetDraft, readDraft, stageSlides } from './drafts';
import { type Gateway, RequestError, readPrivate, writePrivate } from './api';
import { clock, decks, draftLifetime, rehearsal, uploadStart, type SlideDraft, type EventInfo, type Frame, type Presentation } from './protocol';
import { Bar, Button, colors, details, errorMessage, Field, Icon, Loading, Notice, Page, s, t } from './ui';
import { Disclosure, Scene, Tap, useSelection } from './motion';

type Props = { api: Gateway; event: EventInfo; back: () => void; outline: ReactNode; connected: boolean };

function Movie({ source }: { source: { uri: string; headers: Record<string, string> } }) {
  const player = useVideoPlayer({ ...source, contentType: 'progressive' });
  return <VideoView player={player} style={s.image} nativeControls/>;
}

function SlideNote({ storageKey }: { storageKey: string }) {
  const [open, setOpen] = useState(false);
  const [error, setError] = useState('');
  const title = t('Catatan di perangkat ini', 'Notes on this device');
  const [text, setText] = useState(() => readPrivate(storageKey));
  const dirty = useRef(false);
  const draft = useRef(text);
  function save() {
    if (!dirty.current) return;
    writePrivate(storageKey, draft.current);
    dirty.current = false;
  }
  useEffect(() => () => { try { save(); } catch { /* The view has closed. */ } }, [storageKey]);
  if (!open) return <Button label={title} quiet onPress={() => setOpen(true)}/>;
  return <Scene style={s.stack}>
    <Text style={s.small}>{title}</Text>
    <Field autoFocus value={text} accessibilityLabel={title} multiline maxLength={2400}
      style={{ minHeight: 92, textAlignVertical: 'top' }} onChangeText={value => {
        dirty.current = true;
        draft.current = value;
        setText(value);
      }}/>
    <Notice>{error}</Notice>
    <Button label={t('Simpan catatan', 'Save notes')} onPress={() => {
      try { save(); setOpen(false); setError(''); }
      catch { setError(t('Catatan tidak tersimpan.', 'Unable to save notes.')); }
    }}/>
  </Scene>;
}

function Rehearsal({ api, code, info, done, attach }: {
  api: Gateway; code: string; info: Presentation; done: (result: string) => void; attach: (index: number) => void;
}) {
  useKeepAwake();
  const [position, setPosition] = useState(0);
  const [start] = useState(Date.now);
  const [elapsed, setElapsed] = useState(0);
  useEffect(() => {
    const tick = setInterval(() => setElapsed(Math.floor((Date.now() - start) / 1000)), 1000);
    return () => clearInterval(tick);
  }, [start]);
  const pages = useMemo(() => rehearsal(info), [info]);
  const current = pages[position] ?? pages[0];
  const next = pages[position + 1];
  const target = info.timer || (info.minutes ?? 0) * 60;
  const remaining = target ? target - elapsed : elapsed;
  const files = useMemo(() => decks(info), [info]);
  function finish() {
    const summary = !target ? '' : ' · ' + (remaining < 0 ? t('Lebih ', 'Over ') : t('Sisa ', 'Remaining ')) + clock(Math.abs(remaining));
    done(clock(elapsed) + summary);
  }
  function source(step: Frame) {
    const file = files.find(f => f.version === step.version);
    return api.preview(code, file?.check.builds ? step : { ...step, step: undefined }, step.movie);
  }
  const fileIndex = files.findIndex(f => f.version === current.version);
  const index = current.n + files.slice(0, fileIndex).reduce((n, f) => n + (f.check.pages ?? 0), 0);
  return <>
    <View style={s.bar}>
      <Text style={[s.tag, { color: colors.gold }]}>{t('LATIHAN', 'PRACTICE')}</Text>
      <Button label={t('Selesai', 'Done')} onPress={finish} quiet/>
    </View>
    <Page center>
      <View style={[s.row, { justifyContent: 'space-between' }]}>
        <Text style={s.bold}>{current.video ? current.name : 'Slide ' + index}{(current.step ?? 0) > 1 && ' · ' + current.step}</Text>
        <Text style={[s.bold, { color: remaining < 0 ? colors.red : colors.mint }]}>{clock(remaining)}</Text>
      </View>
      {!current.version ? <Text style={s.body}>{t('Video operator', 'Operator video')}</Text> :
        current.movie || current.video ? <Movie key={position} source={source(current)}/> :
          <Image key={position} source={source(current)} accessibilityLabel={'Slide ' + index} cachePolicy="memory" contentFit="contain" style={s.image}/>}
      {next && <View style={s.row}>
        <Text style={[s.body, { flex: 1 }]}>{t('Berikutnya', 'Next')}{next.video && ' · ' + next.name}</Text>
        {!next.video && <View style={{ width: '44%' }}><Image source={source({ ...next, movie: false })}
          cachePolicy="memory" contentFit="contain" style={s.image} accessibilityLabel={t('Slide berikutnya', 'Next slide')}/></View>}
      </View>}
      {!current.video && <SlideNote key={current.version + '.' + current.n}
        storageKey={['notes', code, current.version, current.n].join('.')}/>}
      {!current.video && fileIndex >= 0 && <Button label={t('Sisipkan video setelah slide ini', 'Add video after this slide')}
        onPress={() => attach(index)} quiet/>}
    </Page>
    <View style={[s.row, { padding: 16 }]}>
      <Button icon="prev" label={t('Sebelumnya', 'Previous')} iconOnly disabled={!position} style={{ flex: 1 }}
        onPress={() => setPosition(position - 1)}/>
      <Button label={next ? t('Lanjut', 'Next') : t('Selesai', 'Done')} primary style={{ flex: 2.3 }}
        onPress={next ? () => setPosition(position + 1) : finish}/>
    </View>
  </>;
}

export function Materials({ api, event, back, outline, connected }: Props) {
  const practice = t('Latihan', 'Practise');
  const cancel = t('Batal', 'Cancel');
  const { code } = event;
  const [info, setInfo] = useState<Presentation>();
  const [mode, setMode] = useState<'home' | 'link' | 'change' | 'practice' | 'timer'>('home');
  const [summary, setSummary] = useState(false);
  const rotation = useSelection(summary);
  const [link, setLink] = useState('');
  const [minutes, setMinutes] = useState('');
  const [progress, setProgress] = useState('');
  const [error, setError] = useState('');
  const [sync, setSync] = useState(0);
  const [draft, setDraft] = useState(() => readDraft(code));
  const [uploading, setUploading] = useState(false);
  const retryCount = useRef(0);
  const controller = useRef<AbortController | null>(null);
  const active = useRef(true);
  const busy = !!progress;
  useEffect(() => {
    if ((mode === 'home' && !summary) || busy) return;
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      if (mode === 'home') { setSummary(false); return true; }
      setMode('home');
      setError('');
      return true;
    });
    return () => sub.remove();
  }, [mode, busy, summary]);
  useEffect(() => {
    active.current = true;
    return () => { active.current = false; controller.current?.abort(); };
  }, []);
  useEffect(() => {
    if (!draft) return;
    const timeout = setTimeout(() => {
      controller.current?.abort();
      clearDraft();
      setError(errorMessage(new RequestError(410)));
    }, Math.max(0, draft.created + draftLifetime - Date.now()));
    return () => clearTimeout(timeout);
  }, [draft]);
  useEffect(() => {
    if (!connected) { setInfo(undefined); return; }
    if (busy) return;
    const check = new AbortController();
    let cancelled = false;
    let timer: ReturnType<typeof setTimeout>;
    async function refresh() {
      let delay = 3000;
      try {
        const data = await api.status(code, check.signal);
        if (cancelled || controller.current) return;
        setInfo(old => old && JSON.stringify(old) === JSON.stringify(data) ? old : data);
        if (draft) {
          const index = uploadStart(data, draft, true);
          if (index == null || index >= draft.names.length) {
            clearDraft();
            if (index == null && !data.locked && !data.files.length && !data.upload)
              setError(errorMessage(new RequestError(410)));
          } else {
            void run(signal => send(draft, index, true, signal), true);
            return;
          }
        }
        if (data.problem) setError(t('Tautan tidak dapat disiapkan. Kirim PDF.', 'Unable to prepare link. Send a PDF.'));
        delay = data.preparing || data.upload || decks(data).some(f => f.check.state === 'checking') ? 1800 : 10000;
      } catch (e) {
        if (cancelled) return;
        if (e instanceof RequestError && [401, 403, 404].includes(e.status)) {
          clearDraft();
          setInfo(undefined);
        }
        setError(errorMessage(e));
      }
      if (!cancelled) timer = setTimeout(refresh, delay);
    }
    if (draft && retryCount.current) timer = setTimeout(refresh, Math.min(30000, 1500 * 2 ** (retryCount.current - 1)));
    else void refresh();
    return () => { cancelled = true; check.abort(); clearTimeout(timer); };
  }, [api, code, busy, sync, connected, draft]);

  function clearDraft() {
    forgetDraft(code);
    retryCount.current = 0;
    setDraft(undefined);
  }

  async function run(action: (signal: AbortSignal) => Promise<unknown>, slides = false) {
    if (controller.current || !active.current) return;
    const task = controller.current = new AbortController();
    setUploading(slides);
    setProgress(slides ? t('Memeriksa file…', 'Checking files…') : t('Mengirim…', 'Sending…'));
    setError('');
    try {
      await action(task.signal);
      if (task.signal.aborted) return;
      setMode('home');
      setLink('');
      if (slides) clearDraft();
      setInfo(undefined);
    } catch (e) {
      if (task.signal.aborted) return;
      if (slides && (!(e instanceof RequestError) || e.status >= 500) && readDraft(code)) {
        retryCount.current++;
      } else {
        if (slides) clearDraft();
        setError(errorMessage(e));
      }
    } finally {
      controller.current = null;
      if (active.current) { setUploading(false); setProgress(''); setSync(x => x + 1); }
    }
  }

  const docs = useMemo(() => info ? decks(info) : [], [info]);
  const prior = docs.length === 1 && /\.(pdf|pptx)$/i.test(docs[0].name) ? docs[0].version : undefined;
  const retry = () => { setError(''); setSync(x => x + 1); };
  function send(input: SlideDraft, start: number, restoring: boolean, signal: AbortSignal) {
    const names = input.names;
    return api.upload(code, signal, (i, percent) => setProgress(
      (names.length > 1 ? (i + 1) + '/' + names.length + ' · ' : '') + names[i] + ' · ' + percent + '%'),
      { draft: input, start, restoring });
  }
  function cancelUpload() {
    controller.current?.abort();
    clearDraft();
    setError('');
    if (!draft || !connected) return;
    void api.status(code).then(data => {
      const pending = data.upload;
      if (!data.locked && data.uploadScope === draft.scope && pending?.batch === draft.batch &&
          pending.received.length < pending.total)
        return api.options(code, { discard: pending.batch, count: pending.received.length });
    }).catch(e => setError(errorMessage(e))).finally(() => setSync(x => x + 1));
  }
  async function pick(after?: number) {
    try {
      setError('');
      const result = await getDocumentAsync({ multiple: !after, copyToCacheDirectory: true,
        type: after ? 'video/mp4' : ['application/pdf', 'application/vnd.openxmlformats-officedocument.presentationml.presentation', 'image/*'] });
      if (result.canceled || !active.current || !info) return;
      setMode('home');
      const files = result.assets;
      if (files.length > 24 || files.some(f => after ? !/\.mp4$/i.test(f.name) :
        !/\.(jpe?g|webp|png)$/i.test(f.name) && (files.length !== 1 || !/\.(pptx|pdf)$/i.test(f.name)))) {
        setError(after ? t('Pilih video MP4.', 'Choose an MP4 video.') :
          t('Pilih satu PDF, PPTX atau maksimal 24 gambar.', 'Choose one PDF, PPTX or up to 24 images.'));
        return;
      }
      files.sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
      if (after) {
        void run(signal => api.upload(code, signal,
          (_, percent) => setProgress(files[0].name + ' · ' + percent + '%'), { clip: files[0], after }));
        return;
      }
      if (files.some(f => (f.size ?? 0) > (/\.(pptx|pdf)$/i.test(f.name) ? 64 : 24) * 1024 * 1024)) {
        setError(errorMessage(new RequestError(413)));
        return;
      }
      void run(async signal => {
        const prev = /\.(pdf|pptx)$/i.test(files[0].name) ? prior : undefined;
        const selected = await stageSlides(code, files, info, signal, prev).catch(() => { throw new RequestError(410); });
        if (!selected || signal.aborted) return;
        setDraft(selected);
        const data = await api.status(code, signal);
        const start = uploadStart(data, selected, false);
        if (start == null) throw new RequestError(409);
        await send(selected, start, false, signal);
      }, true);
    } catch { setError(t('File tidak dapat dibuka.', 'Cannot open file.')); }
  }

  const stop = () => { setMode('home'); setError(''); };
  const checking = !!info?.preparing || (info?.upload && !info.upload.failed && info.upload.total === info.upload.received.length)
    || docs.some(f => f.check.state === 'checking');
  const ready = useMemo(() => !!info && !info.orderPending && !checking &&
    docs.every(f => f.check.state === 'ok') && rehearsal(info).length > 0, [info, docs, checking]);
  const lastKey = ['practice', code, ...docs.map(f => f.version)].join('.');
  const last = useMemo(() => readPrivate(lastKey), [lastKey, mode]);
  if (connected && info && !info.locked && !busy && ready && mode === 'practice') {
    return <Scene style={s.fill}><Rehearsal key={JSON.stringify([docs.map(f => f.version), info.files.map(f => f.version), info.order])} api={api} code={code} info={info}
      done={result => {
        stop();
        try { writePrivate(lastKey, result); }
        catch { setError(t('Hasil latihan tidak tersimpan.', 'Rehearsal result was not saved.')); }
      }} attach={i => void pick(i)}/></Scene>;
  }
  const pending = info?.upload;
  const links = info?.canvaAvailable && info.driveAvailable ? t('Canva atau Google Drive', 'Canva or Google Drive') :
    info?.driveAvailable ? 'Google Drive' : info?.canvaAvailable ? 'Canva' : '';
  return <>
    <Bar back={back}/>
    <Page>
      <View style={[s.stack, { marginTop: 12 }]}>
        {event.segments.some(x => x.mine) && <Text style={s.tag}>{event.segments.filter(x => x.mine).map(x => x.name).join(' · ')}</Text>}
        <Tap accessibilityState={{ expanded: summary }} accessibilityHint={t('Urutan acara', 'Running order')} onPress={() => setSummary(x => !x)}
          style={[s.row, { minHeight: 48, justifyContent: 'space-between' }]}>
          <Text style={s.title}>{event.name || t('Urutan acara', 'Running order')}</Text>
          <Animated.View style={{ transform: [{ rotate: rotation.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '180deg'] }) }] }}>
            <Icon name="down" color={colors.muted}/>
          </Animated.View>
        </Tap>
        <View>
          <Text style={s.small}>{details(event)}</Text>
          <Disclosure open={summary}>{outline}</Disclosure>
        </View>
      </View>
      <Notice>{error}</Notice>
      <Scene key={busy ? 'sending' : !connected || !info ? 'loading' : mode}
        back={mode === 'home' && !!info} style={{ gap: 16, paddingTop: 20, borderTopWidth: 1, borderColor: colors.line }}>
      {uploading || draft ? <View style={s.panel}>
        <Text style={s.body}>{progress || t('Unggahan akan dilanjutkan saat terhubung.', 'Upload will resume when connected.')}</Text>
        {!progress && !!draft && <Text style={s.small}>{draft.names.length > 1
          ? draft.names.length + t(' gambar', ' images') : draft.names[0]}</Text>}
        <Button label={t('Batalkan unggahan', 'Cancel upload')} onPress={cancelUpload}/>
      </View> : !busy && (!connected || (!info && !error)) ? <Loading>
        <View style={s.row}>
          <ActivityIndicator color={colors.mint}/>
          <Text accessibilityLiveRegion="polite" style={s.body}>{connected ? t('Memuat…', 'Loading…') :
            t('Menghubungkan ke acara…', 'Connecting to the event…')}</Text>
        </View>
      </Loading> :
        busy || info?.locked || checking ? <View style={s.panel}>
        <ActivityIndicator color={colors.mint}/>
        <Text style={s.body}>{progress || (checking ? t('Memeriksa materi…', 'Checking slides…') : t('Memuat…', 'Loading…'))}</Text>
      </View> : !info ? <Button label={t('Coba lagi', 'Retry')} onPress={retry}/> :
        mode === 'link' ? <>
          <Text style={s.bold}>{links}</Text>
          <Text style={s.body}>{t('Gunakan tautan yang bisa dilihat siapa saja.', 'Use a link that anyone can view.')}</Text>
          <Field accessibilityLabel={links} value={link} placeholder="https://" keyboardType="url" autoCapitalize="none" onChangeText={setLink}/>
          <Button primary label={t('Kirim tautan', 'Send link')} disabled={!link.trim()} onPress={() => {
            const url = link.trim();
            if (!/^https:\/\/(canva\.link|www\.canva\.com|drive\.google\.com|docs\.google\.com)\//i.test(url))
              return setError(t('Periksa tautan.', 'Check the link.'));
            void run(() => api.link(code, url, /canva\./i.test(url) ? undefined : prior));
          }}/>
          <Button label={cancel} quiet onPress={stop}/>
        </> : mode === 'timer' ? <>
          <Text style={s.bold}>{t('Durasi usulan (menit)', 'Requested time (minutes)')}</Text>
          <Field accessibilityLabel={t('Menit', 'Minutes')} keyboardType="number-pad" maxLength={3} value={minutes} onChangeText={setMinutes}/>
          <Button label={t('Simpan', 'Save')} primary onPress={() => {
            if (minutes && (!/^[1-9]\d*$/.test(minutes) || +minutes > 240))
              return setError(t('Masukkan 1–240 menit.', 'Enter 1–240 minutes.'));
            void run(() => api.options(code, { minutes: minutes ? +minutes : null }));
          }}/>
          <Button label={cancel} quiet onPress={stop}/>
        </> : <>
          {pending && mode !== 'change' && <View style={s.panel}>
            <Text style={s.body}>{pending.failed ? t('Materi perlu diganti.', 'Replace these files.') :
              pending.received.length + ' / ' + pending.total + t(' file diterima. Pilih kembali semua gambar untuk melanjutkan.', ' files received. Select the same images to resume.')}</Text>
            <Button label={t('Batalkan unggahan', 'Discard upload')} onPress={() =>
              void run(() => api.options(code, { discard: pending.batch, count: pending.received.length }))}/>
          </View>}
          {docs.length > 0 && mode !== 'change' ? <>
            <View style={s.panel}>
              <Text style={s.bold}>{docs.length > 1 ? docs.length + t(' gambar', ' images') : docs[0].name}</Text>
              <Text style={s.body}>{info.files.some(f => f.check.state === 'error') || docs.some(f => f.check.state === 'error') ? t('Periksa materi bersama PIC.', 'Check slides with your organiser.') :
                info.files.length && info.files.every(f => f.arrived) ? t('Siap di booth', 'Ready at booth') :
                  t('Tersimpan · Menunggu booth', 'Saved · Awaiting booth')}</Text>
              {info.files.filter(f => f.kind === 'video').map(f => <Text key={f.version} style={s.small}>{f.name} · {f.placed ?
                t('Masuk urutan', 'In playback order') : t('Menunggu PIC', 'Awaiting organiser')}</Text>)}
            </View>
            {!!last && <Text style={s.body}>{t('Latihan terakhir', 'Last rehearsal')} · {last}</Text>}
            {info.orderPending && <Text style={s.body}>{t('Menunggu urutan slide dari operator.', 'Waiting for the slide order from the operator.')}</Text>}
            {!!ready && <Button primary label={practice} onPress={() => setMode('practice')}/>}
            <Button label={pending ? t('Pilih ulang file', 'Reselect files') : t('Ganti materi', 'Change slides')}
              onPress={() => pending ? void pick() : setMode('change')}/>
            <Button label={t('Usulkan durasi', 'Request time') + (info.minutes ? ' · ' + info.minutes + ' min' : '')}
              quiet onPress={() => { setMinutes(info.minutes?.toString() ?? ''); setMode('timer'); }}/>
          </> : <>
            <Button primary icon="upload" label={t('Pilih file', 'Choose files')} onPress={() => void pick()}/>
            <Text style={[s.small, { textAlign: 'center' }]}>PDF · PowerPoint · JPG · PNG · WebP</Text>
            {!!links && <Button icon="link" label={links} onPress={() => setMode('link')}/>}
            {mode === 'change' && <Button label={cancel} quiet onPress={stop}/>}
          </>}
          <Text style={[s.small, { lineHeight: 21 }]}>{t('Saat acara dimulai, materi terkunci. Tombol slide muncul saat giliran Anda.',
            'Slides lock when the event starts. Controls appear when it’s your turn.')}</Text>
        </>}
      </Scene>
    </Page>
  </>;
}

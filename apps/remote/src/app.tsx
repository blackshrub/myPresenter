import { useCallback, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Alert, Animated, AppState, BackHandler, KeyboardAvoidingView, Linking, StatusBar, Text, View, useWindowDimensions } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { SafeAreaProvider, SafeAreaView, initialWindowMetrics } from 'react-native-safe-area-context';
import * as SplashScreen from 'expo-splash-screen';
import { Gateway, language, openDevice, remember, saved, selectLanguage, type Language } from './api';
import { invitation, kind, type EventInfo, type RemoteTarget } from './protocol';
import { Bar, Button, Field, Loading, Notice, Page, colors, details, errorMessage, s, t } from './ui';
import { QrOptions } from './qr';
import { Speaker } from './speaker';
import { useReadyNotifications } from './notifications';
import { readyCue, watchRoute } from './feedback';
import { Splash } from './splash';
import { MotionProvider, Scene, Tap, useSelection } from './motion';

// Keep the system mark until the first React layout, without a second fade.
SplashScreen.setOptions({ duration: 0, fade: false });
void SplashScreen.preventAutoHideAsync();

function LanguagePicker({ value, onSelect, disabled }: {
  value: Language; onSelect: (code: Language) => void; disabled: boolean;
}) {
  const { fontScale } = useWindowDimensions();
  const width = Math.max(46, Math.ceil(32 * fontScale));
  const position = useSelection(value === 'id');
  return <View style={{ flexDirection: 'row', borderRadius: 14, backgroundColor: colors.panel }}>
    <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 3, top: 3, bottom: 3, width: width - 6,
      backgroundColor: '#314f4a', borderWidth: 1, borderColor: '#538578', borderRadius: 11,
      transform: [{ translateX: Animated.multiply(position, width) }] }}/>
    {(['en', 'id'] as const).map(code => {
      const selected = code === value;
      return <Tap key={code} accessibilityLanguage={code}
        accessibilityLabel={code === 'en' ? 'English' : 'Bahasa Indonesia'}
        accessibilityState={{ selected, disabled }} disabled={disabled}
        onPress={() => { if (!selected) onSelect(code); }}
        style={{ minHeight: 44, width, justifyContent: 'center', alignItems: 'center', borderRadius: 12 }}>
        <Text style={{ color: selected ? '#a3efd8' : colors.muted, fontSize: 14, fontWeight: '700' }}>{code.toUpperCase()}</Text>
      </Tap>;
    })}
  </View>;
}

function Pairing({ complete }: { complete: boolean }) {
  const linked = useSelection(complete);
  return <View aria-hidden style={{ alignSelf: 'center', width: 114, height: 88 }}>
    <Svg width={114} height={88} viewBox="0 0 114 88">
      <Path stroke="#596976" strokeWidth={2.5} strokeLinecap="round" d="M49 62v10m-15 0h30"/>
      <Rect x={4} y={8} width={90} height={54} rx={8} fill="#303c46" stroke="#768d98" strokeWidth={2}/>
      <Path fill="#446661" d="M10 51L30 33l15 12 14-13 28 20v4H13q-3 0-3-3Z"/>
      <Path fill="#589987" d="M10 51l20-18 27 23H13q-3 0-3-3Z"/>
      <Circle cx={43} cy={25} r={5} fill="#9ddbc9"/>
    </Svg>
    <Animated.View style={{ position: 'absolute', right: 3, bottom: 3, transform: [{
      translateY: linked.interpolate({ inputRange: [0, 1], outputRange: [0, -5] }),
    }] }}>
      <Svg width={37} height={62} viewBox="0 0 37 62">
        <Rect x={2} y={2} width={33} height={58} rx={8} fill={colors.bg} stroke={colors.bg} strokeWidth={4}/>
        <Rect x={3} y={3} width={31} height={56} rx={7} fill="#2a393e" stroke={colors.mint} strokeWidth={2}/>
        <Path stroke={colors.mint} strokeWidth={2} strokeLinecap="round" d="M15 9h7M14 53h9"/>
        <Circle cx={18.5} cy={31} r={10} fill={colors.mint}/>
        <Path stroke={colors.ink} strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" fill="none" d="M17 27l4 4-4 4"/>
      </Svg>
    </Animated.View>
  </View>;
}

function localDay() {
  const now = new Date();
  return new Date(now.getTime() - now.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
}

function EventList({ events, open, remove, busy, today }: {
  today: string; events: EventInfo[]; open: (event: EventInfo) => void; remove: (event: EventInfo) => void; busy: boolean;
}) {
  const headings = [t('Sedang berlangsung', 'Live now'), t('Mendatang', 'Upcoming'), t('Sebelumnya', 'Past')];
  return headings.map((title, i) => {
    const items = events.filter(e => kind(e, today) === i).sort((a, b) =>
      (a.date.localeCompare(b.date) || (a.start ?? 0) - (b.start ?? 0)) * (i === 2 ? -1 : 1));
    if (!items.length) return null;
    return <View key={i} style={{ gap: 12 }}>
      <Text accessibilityRole="header" style={[s.tag, { color: i === 0 ? colors.red : colors.muted }]}>{title}</Text>
      {items.map(event => <View key={event.code} style={[s.panel, s.row, { padding: 0, paddingRight: 6, gap: 0 }]}>
        <Tap disabled={busy} style={{ padding: 16, flex: 1, gap: 6, borderRadius: 16 }}
          onPress={() => open(event)}>
          <Text style={s.bold}>{event.name || t('Acara', 'Event')}</Text>
          <Text style={s.small}>{details(event)}</Text>
          {event.locked && event.getReady && <Text accessibilityLiveRegion="polite" style={[s.bold, { color: colors.mint }]}>
            {t('Bersiaplah', 'Get ready')}
          </Text>}
          {event.segments.some(x => x.mine) && <Text style={[s.body, { color: colors.mint }]}>{event.segments.filter(x => x.mine).map(x => x.name).join(' · ')}</Text>}
        </Tap>
        <Button icon="more" label={t('Opsi untuk ', 'Options for ') + event.name} iconOnly quiet disabled={busy}
          onPress={() => Alert.alert(event.name, t('Materi dan perangkat lain tetap terhubung.', 'Your slides and other devices will stay connected.'), [
            { text: t('Batal', 'Cancel'), style: 'cancel' },
            { text: t('Hapus dari perangkat', 'Remove from device'), style: 'destructive', onPress: () => remove(event) },
          ], { cancelable: true })}/>
      </View>)}
    </View>;
  });
}

function Home({ api, opening, onEnter, availableHeight }: {
  api: Gateway; opening: boolean; onEnter: () => void; availableHeight: number;
}) {
  const [selectedLanguage, setSelectedLanguage] = useState<Language>(language);
  const [today, setToday] = useState(localDay);
  const [events, setEvents] = useState<EventInfo[]>([]);
  const [current, setCurrent] = useState<RemoteTarget>();
  const [adding, setAdding] = useState(false);
  const [input, setInput] = useState('');
  const [busy, setBusy] = useState(true);
  const [error, setError] = useState('');
  const [offline, setOffline] = useState(false);
  const [message, setMessage] = useState('');
  const { fontScale } = useWindowDimensions();
  // Never put a system permission sheet over active slide controls.
  useReadyNotifications(api, selectedLanguage, events.length > 0, !busy && !offline && !adding &&
    (!current || (!('kind' in current) && !current.locked)));
  const generation = useRef(0);
  const save = useCallback((items: EventInfo[]) => {
    setToday(localDay());
    setEvents(items);
    remember(items).catch(() => setMessage(t('Salinan luring tidak tersimpan.', 'Could not save the offline copy.')));
  }, []);
  const refresh = useCallback(async (auto = false, code?: string) => {
    const id = ++generation.current;
    setBusy(true);
    setError('');
    setMessage('');
    try {
      const joined = code ? await api.join(code) : undefined;
      if (id !== generation.current) return;
      if (joined && 'kind' in joined) {
        onEnter();
        setCurrent(joined);
        setInput('');
        setAdding(false);
        return;
      }
      const items = await api.events();
      if (id !== generation.current) return;
      if (!items) {
        setMessage(t('Server ini hanya mendukung remote presentasi.', 'This server supports presentation remotes only.'));
        return;
      }
      save(items);
      setOffline(false);
      const live = items.filter(e => e.locked);
      const selected = joined ? items.find(e => e.code === joined.code) : auto && live.length === 1 ? live[0] : undefined;
      if (selected) onEnter();
      setCurrent(selected);
      setInput('');
      setAdding(false);
    } catch (e) {
      if (id !== generation.current) return;
      setError(errorMessage(e));
      if (code) {
        setInput(code.toUpperCase());
        setAdding(true);
      } else {
        setOffline(true);
        setEvents(prev => prev.map(item => ({ ...item, locked: false })));
      }
    } finally {
      if (id === generation.current) setBusy(false);
    }
  }, [api, save, onEnter]);

  useEffect(() => {
    const link = (url: string) => {
      const code = url.startsWith('https://') && invitation(url);
      if (code) {
        setCurrent(undefined);
        void refresh(false, code);
      }
    };
    const subscription = Linking.addEventListener('url', ({ url }) => link(url));
    const start = generation.current;
    Promise.all([saved().catch(() => []), Linking.getInitialURL().catch(() => null)]).then(([cache, url]) => {
      if (generation.current !== start) return;
      setEvents(cache);
      void refresh(true, url?.startsWith('https://') ? invitation(url) : undefined);
    });
    return () => { subscription.remove(); generation.current++; };
  }, [refresh]);

  useEffect(() => {
    // Home follows the list only. Never call refresh(true) or enter a
    // presentation on a notification, even when there is only one Live event.
    if (current || adding || busy || !events.length) return;
    if (!offline) for (const event of events) readyCue(event.code, event.locked && event.getReady);
    const id = generation.current;
    let pending: AbortController | undefined;
    let timer: ReturnType<typeof setTimeout> | undefined;
    function stop() {
      pending?.abort();
      clearTimeout(timer);
    }
    async function watch() {
      const { signal } = pending = new AbortController();
      try {
        const items = await api.events(signal);
        if (signal.aborted || id !== generation.current) return;
        if (items === undefined) return;
        setToday(localDay());
        if (items && JSON.stringify(items) !== JSON.stringify(events)) save(items);
        if (offline) { setOffline(false); setError(''); }
        // A 304 ends a quiet long poll. Older gateways return a full list
        // immediately, so pace those requests without blocking the controls.
        timer = setTimeout(watch, items === null ? 0 : 1500);
      } catch (error) {
        if (signal.aborted || id !== generation.current) return;
        if (!offline) {
          setOffline(true);
          setError(errorMessage(error));
          setEvents(prev => prev.map(item => ({ ...item, locked: false })));
        }
        timer = setTimeout(watch, 3000);
      }
    }
    const sub = AppState.addEventListener('change', state => {
      stop();
      if (state === 'active') void watch();
    });
    if (AppState.currentState === 'active') void watch();
    const unwatch = watchRoute(online => {
      stop();
      if (online && AppState.currentState === 'active') void watch();
      else if (!online && !offline) {
        setOffline(true);
        setError(errorMessage(new Error()));
        setEvents(prev => prev.map(item => ({ ...item, locked: false, getReady: undefined })));
      }
    });
    return () => { unwatch(); sub.remove(); stop(); };
  }, [api, current, adding, busy, events, offline, save]);

  const cancel = () => { setAdding(false); setInput(''); setError(''); setMessage(''); };
  const back = () => { setCurrent(undefined); void refresh(); };
  useEffect(() => {
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      if (current) back();
      else if (adding && events.length && !busy) cancel();
      else return false;
      return true;
    });
    return () => sub.remove();
  });

  async function remove(event: EventInfo) {
    const id = ++generation.current;
    setBusy(true);
    setError('');
    try {
      await api.remove(event.code);
      if (generation.current !== id) return;
      save(events.filter(other => other.code !== event.code));
      setMessage(t('Acara dihapus dari perangkat ini.', 'Event removed from this device.'));
    } catch (e) { setError(errorMessage(e)); }
    finally { if (generation.current === id) setBusy(false); }
  }

  if (current) return <Speaker key={current.code} api={api} event={current} back={back}/>;
  if (busy && !adding && !input && !events.length) return opening ? null : <Loading><Page center><ActivityIndicator color={colors.mint}/></Page></Loading>;
  const join = !events.length || adding;
  function submit() {
    if (busy) return;
    setMessage('');
    const code = invitation(input);
    if (code) void refresh(false, code);
    else setError(t('Gunakan satu huruf dan tiga angka, misalnya A123.', 'Use one letter and three digits, for example A123.'));
  }
  return <>
    <Bar right={<LanguagePicker value={selectedLanguage} disabled={busy} onSelect={value => {
      try {
        selectLanguage(value);
        setSelectedLanguage(value);
        setError('');
        setMessage('');
      } catch { setError(t('Bahasa tidak dapat disimpan.', 'Unable to save the language.')); }
    }}/>}/>
    <Scene key={join ? 'join' : 'list'} style={s.fill} back={!join}>
    <Page center={join}>
      {join && availableHeight / fontScale >= 650 && <Pairing complete={!!invitation(input)}/>}
      <View style={[s.row, { justifyContent: 'space-between' }]}>
        <Text accessibilityRole="header" style={[s.title, join && { flex: 1, textAlign: 'center', fontSize: 32 }]}>
          {join ? t('Buka Remote', 'Open Remote') : t('Acara saya', 'My events')}
        </Text>
        {!join && <Button label={t('Tambah acara', 'Add event')} icon="plus" iconOnly disabled={busy}
          onPress={() => { setAdding(true); setError(''); setMessage(''); }}/>}
      </View>
      {join && <>
        <Text style={[s.body, { textAlign: 'center', lineHeight: 23 }]}>{t('Ketik kode atau pindai QR dari undangan atau booth.', 'Enter the code or scan the QR from your invitation or booth.')}</Text>
        <View style={[s.stack, { marginTop: 10 }]}>
          <Text style={s.bold}>{t('Kode akses', 'Access code')}</Text>
          <Field placeholder="A123" value={input} editable={!busy} autoCapitalize="characters" returnKeyType="go"
            accessibilityLabel={t('Kode akses', 'Access code')} accessibilityHint={error || undefined} onSubmitEditing={submit}
            style={[{ textAlign: 'center', fontSize: 27, letterSpacing: 6, fontWeight: '600' },
              error ? { borderColor: colors.red } : invitation(input) ? { borderColor: colors.mint } : null]}
            onChangeText={value => { setInput(value.length <= 4 ? value.toUpperCase() : value); setError(''); setMessage(''); }}/>
        </View>
      </>}
      <Notice>{error}</Notice>
      {message && <Text accessibilityLiveRegion="polite" style={s.body}>{message}</Text>}
      {join ? <>
        <Button label={busy ? t('Memeriksa…', 'Checking…') : t('Buka', 'Open')} icon={busy ? undefined : 'next'}
          primary disabled={busy} onPress={submit} style={{ minHeight: 54 }}/>
        <QrOptions disabled={busy} report={note => { setMessage(note); setError(''); }}
          join={code => { setInput(code.toUpperCase()); void refresh(false, code); }}/>
        {!!events.length && <Button label={t('Batal', 'Cancel')} quiet disabled={busy} onPress={cancel}/>}
      </> : <EventList today={today} events={events} busy={busy} open={setCurrent} remove={remove}/>}
      {offline && !join && <Button label={t('Coba lagi', 'Retry')} disabled={busy} onPress={() => void refresh()}/>}
    </Page>
    </Scene>
  </>;
}

export default function App() {
  const [availableHeight, setAvailableHeight] = useState(0);
  const [launch, setLaunch] = useState<'loading' | 'visible' | 'done'>('loading');
  const opening = launch !== 'done';
  const dismiss = useCallback(() => setLaunch('done'), []);
  function reveal() {
    SplashScreen.hide();
    setLaunch(state => state === 'loading' ? 'visible' : state);
  }
  const [api, setApi] = useState<Gateway>();
  const [failed, setFailed] = useState(false);
  function load() {
    setFailed(false);
    openDevice().then(setApi).catch(() => { dismiss(); setFailed(true); });
  }
  useEffect(load, []);
  return <MotionProvider><SafeAreaProvider initialMetrics={initialWindowMetrics}>
    <StatusBar barStyle="light-content"/>
    <KeyboardAvoidingView behavior="padding" style={[s.fill, { backgroundColor: colors.bg }]}>
    <SafeAreaView onLayout={e => { setAvailableHeight(e.nativeEvent.layout.height); reveal(); }}
      onTouchStart={opening ? dismiss : undefined} style={s.fill}>
      <View style={s.wrap}>
        {api ? <Home api={api} opening={opening} onEnter={dismiss} availableHeight={availableHeight}/> : <Page center>{failed ? <>
          <Notice>{t('Buka kunci perangkat untuk mengakses acara.', 'Unlock your device to access events.')}</Notice>
          <Button label={t('Coba lagi', 'Retry')} onPress={load}/>
        </> : !opening && <ActivityIndicator color={colors.mint}/>}</Page>}
      </View>
    </SafeAreaView>
    </KeyboardAvoidingView>
    {opening && <Splash visible={launch === 'visible'} dismiss={dismiss}/>}
  </SafeAreaProvider></MotionProvider>;
}

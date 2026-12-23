import { useEffect, useRef, useState } from 'react';
import { AppState, Image, Text, View } from 'react-native';
import { useKeepAwake } from 'expo-keep-awake';
import type { Gateway } from './api';
import { clock, command, disconnected, receive, type EventInfo, type RemoteTarget, type Session, type Standby, type Wire } from './protocol';
import { Bar, colors, Page, s, t } from './ui';
import { LiveDot, LiveProgress } from './live-status';
import { Live } from './live';
import { forgetDraft } from './drafts';
import { Materials } from './materials';
import { Scene, useReducedMotion } from './motion';
import { readyCue, slideTick, watchRoute } from './feedback';

function useSession(api: Gateway, code: string) {
  const reduced = useRef(true);
  reduced.current = useReducedMotion();
  const [session, setSession] = useState<Session>({});
  const [revoked, setRevoked] = useState(false);
  const send = useRef<(direction: 'prev' | 'next', seen: Session['position']) => void>(() => {});
  useEffect(() => {
    const open = api.connection(code);
    let ws: WebSocket | undefined;
    let retry: ReturnType<typeof setTimeout> | undefined;
    let deadline: ReturnType<typeof setTimeout> | undefined;
    let silence: ReturnType<typeof setTimeout> | undefined;
    let state: Session = {};
    let failures = 0;
    let lastTap = -Infinity;
    let stopped = false;
    let online = true;
    let background = false;
    function publish(next: Session) {
      state = next;
      setSession(next);
    }
    function clear() {
      clearTimeout(retry);
      clearTimeout(silence);
      clearTimeout(deadline);
      const socket = ws;
      ws = undefined;
      if (socket) {
        socket.onopen = socket.onmessage = socket.onclose = socket.onerror = null;
        socket.close();
      }
    }
    function disconnect(final = false) {
      clear();
      publish(final ? {} : disconnected(state));
      if (final) {
        stopped = true;
        forgetDraft(code);
        setRevoked(true);
      } else {
        retry = setTimeout(connect, Math.min(5000, 500 * ++failures));
      }
    }
    function connect() {
      if (stopped || !online || background) return;
      clear();
      let socket: WebSocket;
      try { socket = ws = open(); } catch { disconnect(); return; }
      let monitored = false, watchAll = false;
      deadline = setTimeout(() => disconnect(), 12000);
      socket.onmessage = event => {
        if (ws !== socket) return;
        try {
          const message: Wire = JSON.parse(event.data);
          const next = receive(state, message);
          // Older gateways only send changes. A pulse never completes a slide command.
          if ('pulse' in message) {
            monitored = true;
            if (message.watch) watchAll = true;
          }
          clearTimeout(silence);
          if (watchAll || (monitored && (next.position || next.wait?.progress))) {
            silence = setTimeout(() => disconnect(), 8000);
          }
          if (next === state) return;
          if (!state.position && !state.wait?.locked && (next.wait?.locked || next.position)) forgetDraft(code);
          if (next.position && !state.position) readyCue(code, false);
          if (state.pending && next.position && next.position !== state.position && !reduced.current) slideTick();
          if (next.wait && !next.wait.stale && !next.wait.video) {
            readyCue(code, next.wait.locked ? next.wait.getReady : false);
          }
          if (!next.reconnecting && !next.pending && (next.position || next.wait)) clearTimeout(deadline);
          failures = 0;
          publish(next);
        } catch { disconnect(); }
      };
      socket.onclose = event => {
        if (ws === socket) disconnect(event.code === 1008);
      };
      socket.onerror = () => { if (ws === socket) disconnect(); };
    }
    send.current = (direction, seen) => {
      const body = command(state, direction, seen);
      if (!body || ws?.readyState !== WebSocket.OPEN || Math.abs(Date.now() - lastTap) < 210) return;
      lastTap = Date.now();
      publish({ ...state, pending: true });
      deadline = setTimeout(() => disconnect(), 2400);
      try { ws.send(body); } catch { disconnect(); }
    };
    connect();
    const sub = AppState.addEventListener('change', status => {
      // A document picker can background the app mid-upload. Keep the draft
      // mounted, but never reuse a live control after a background transition.
      if (status === 'background') {
        background = true;
        clear();
        if (state.wait?.locked !== false) publish(disconnected(state));
      } else if (status === 'active') {
        background = false;
        if (!ws) connect();
      }
    });
    const unwatch = watchRoute(available => {
      if (stopped) return;
      online = available;
      clear();
      publish(disconnected(state));
      if (online) connect();
    });
    return () => { stopped = true; unwatch(); clear(); sub.remove(); };
  }, [api, code]);

  return { session, revoked, send };
}

function SegmentClock({ seconds }: { seconds: number }) {
  const [elapsed, setElapsed] = useState(seconds);
  useEffect(() => {
    const start = Date.now();
    setElapsed(seconds);
    const timer = setInterval(() => setElapsed(seconds + Math.round((Date.now() - start) / 1000)), 1000);
    return () => clearInterval(timer);
  }, [seconds]);
  return <Text accessibilityRole="timer" accessibilityLabel={t('Durasi segmen ', 'Segment elapsed ')+clock(elapsed)}
    style={[s.small, { fontVariant: ['tabular-nums'] }]}>{clock(elapsed)}</Text>;
}

export function Outline({ event, status }: { event: EventInfo; status?: Standby }) {
  const segments = status?.segments ?? event.segments;
  return <View>
    {segments.map((segment, i) => {
      const live = !status?.stale && status?.current === i;
      const progress = live ? status?.progress : undefined;
      const place = progress && (progress.kind === 'song' ? t('Lagu ', 'Song ') : t('Kartu ', 'Card ')) +
        progress.number + t(' dari ', ' of ') + progress.total;
      const color = live ? colors.red : segment.mine ? colors.mint : colors.muted;
      const label = segment.skipped ? t('Dilewati', 'Skipped') : live ? t('Tayang', 'Live') :
        segment.done ? t('Selesai', 'Done') : segment.mine ? t('Giliran Anda', 'Your turn') : '';
      return <View key={i} style={{ flexDirection: 'row', gap: 12 }}>
        <View style={{ width: 16, alignItems: 'center' }}>
          {i !== segments.length - 1 && <View style={{ width: 2, backgroundColor: colors.line, position: 'absolute', top: 22, bottom: -22 }}/>}
          <View style={{ marginTop: 16 }}>
            {live ? <LiveDot/> : <View style={{ width: 13, height: 13, borderRadius: 7, borderWidth: 2,
              borderColor: color, backgroundColor: colors.bg }}/>}
          </View>
        </View>
        <View style={[s.fill, s.stack, { paddingVertical: 11 }]}>
          <View style={[s.row, { justifyContent: 'space-between', flexWrap: 'wrap' }]}>
            <Text style={[s.bold, { color: live ? colors.text : color }]}>{segment.name || t('Segmen ', 'Segment ') + (i + 1)}</Text>
            {live ? <View style={s.row}>
              <Text style={[s.tag, { color }]}>{label.toUpperCase()}</Text>
              {status?.segmentElapsed != null && <SegmentClock seconds={status.segmentElapsed}/>}
            </View> : !!label && <Text style={[s.small, { color }]}>{label}</Text>}
          </View>
          {progress && <>
            {!!progress.title && <Text style={s.body}>{progress.title}</Text>}
            <View style={[s.row, { justifyContent: 'space-between', flexWrap: 'wrap' }]}>
              <Text style={s.small}>{place}</Text>
              {progress.total === progress.number && <Text style={[s.small, { color: colors.mint }]}>
                {t('Kartu terakhir', 'Last card')}
              </Text>}
            </View>
            <LiveProgress label={segment.name} value={progress.number} total={progress.total} text={place}/>
          </>}
          {live && !!status?.remaining && <Text style={s.body}>{t('Sisa video ', 'Video remaining ')}{clock(status.remaining)}</Text>}
        </View>
      </View>;
    })}
  </View>;
}

type Props = { api: Gateway; event: EventInfo; back: () => void };
function Waiting({ api, event, back, status }: Props & { status: Standby }) {
  useKeepAwake();
  const clip = status.video;
  const soon = !!status.getReady && !clip && !status.stale;
  const n = status.before;
  const note = status.stale ? t('Menunggu kabar dari operator', 'Waiting for a booth update') : soon ? '' :
      n ? t(n + ' segmen lagi sebelum giliran Anda.', n + ' segment' + (n > 1 ? 's' : '') + ' before your turn.') : '';
  return <>
    <Bar back={back} right={<Text style={s.small}>{event.name}</Text>}/>
    <Page>
      <View style={s.stack}>
        <Text accessibilityRole="header" accessibilityLiveRegion="polite" style={[s.title, soon && { color: colors.mint }]}>
          {clip ? t('Video tayang', 'Video playing') : soon ? t('Bersiaplah', 'Get ready') : t('Siaga', 'Standby')}
        </Text>
        {clip ? <>
          {clip.elapsed != null && !!clip.duration && <Text style={s.bold}>{clock(clip.elapsed)} / {clock(clip.duration)}</Text>}
          {!!clip.timer && <Text style={s.body}>{t('Panggung ', 'Stage ')}{clock(clip.timer[0])}{!clip.timer[1] && t(' · Dijeda', ' · Paused')}</Text>}
          {clip.next && <Image accessibilityLabel={t('Slide berikutnya', 'Next slide')} style={s.image} resizeMode="contain" source={api.preview(event.code, clip.next.step === 1 ? { ...clip.next, step: undefined } : clip.next)}/>}
        </> : <>
          {!!note && <Text style={s.bold} accessibilityLiveRegion="polite">{note}</Text>}
          {!!status.after && <Text style={s.body}>{t('Setelah ', 'After ')}{status.after}</Text>}
        </>}
      </View>
      {!clip && <Outline event={event} status={status}/>}
      {!clip && !status.stale && <Text style={s.small}>{t('Tombol slide muncul saat giliran Anda.', 'Slide controls appear when it’s your turn.')}</Text>}
    </Page>
  </>;
}

export function Speaker({ event, api, back }: { api: Gateway; event: RemoteTarget; back: () => void }) {
  const { session, revoked, send } = useSession(api, event.code);
  if (session.reconnecting && !session.position && (session.wait?.locked || 'kind' in event || event.locked)) return <>
    <Bar back={back}/>
    <Page center>
      <Text style={s.title} accessibilityLiveRegion="polite">{t('Menyambung ulang…', 'Reconnecting…')}</Text>
      <Text style={s.body}>{t('Menunggu posisi terbaru dari booth.', 'Waiting for the current position from the booth.')}</Text>
    </Page>
  </>;
  if (session.position) return <Live session={session} onStep={dir => send.current(dir, session.position)} back={back}/>;
  if ('kind' in event) return <Scene style={s.fill}>
    <Bar back={back}/>
    <Page center>
      <Text style={s.tag}>{t('REMOTE PRESENTASI', 'PRESENTATION REMOTE')} · {event.code.toUpperCase()}</Text>
      <Text style={s.title} accessibilityRole="header">{revoked ? t('Kode tidak aktif', 'Inactive code') :
        session.wait ? t('Siaga', 'Standby') : t('Menghubungkan…', 'Connecting…')}</Text>
      <Text style={s.body} accessibilityLiveRegion="polite">{revoked ?
        t('Minta kode baru dari operator.', 'Ask the operator for a new code.') :
        t('Pratinjau dan kontrol akan muncul saat operator menayangkan presentasi ini.',
          'Previews and controls appear when the operator starts this presentation.')}</Text>
    </Page>
  </Scene>;
  if (session.wait?.locked) return <Waiting api={api} event={event} back={back} status={session.wait}/>;
  if (revoked) return <>
    <Bar back={back}/>
    <Page>
      <Text style={s.body} accessibilityLiveRegion="polite">
        {t('Akses berakhir. Hubungi penyelenggara.', 'Access ended. Contact the organiser.')}
      </Text>
    </Page>
  </>;
  // Keep the same collapsed event header while the booth state is unknown.
  // Only a confirmed Live session opens the full running order automatically.
  return <Scene style={s.fill}>
    <Materials api={api} event={event} back={back} connected={!!session.wait} outline={<Outline event={event}/>}/>
  </Scene>;
}

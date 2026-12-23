import { memo, useEffect, useMemo, useState } from 'react';
import { FlatList, Modal, ScrollView, Text, View, useWindowDimensions } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { Image } from 'expo-image';
import { useKeepAwake } from 'expo-keep-awake';
import { clock, type Session } from './protocol';
import { LiveDot, LiveProgress } from './live-status';
import { origin } from './api';
import { Bar, Button, colors, s, t } from './ui';
import { Scene, Tap, useReducedMotion } from './motion';

const Preview = memo(function Preview({ album, index, label }: { album: string; index: number; label: string }) {
  const reduced = useReducedMotion();
  const url = origin + '/remote/slides/' + album + '/' + index;
  const [failed, setFailed] = useState<string>();
  const [loading, setLoading] = useState<string>();
  const [loaded, setLoaded] = useState<string>();
  useEffect(() => {
    if (loaded === url) return;
    const timeout = setTimeout(() => setLoading(url), 500);
    return () => clearTimeout(timeout);
  }, [url, loaded]);
  if (failed === url) return <View style={[s.image, { justifyContent: 'center', padding: 6 }]}>
    <Text style={[s.small, { textAlign: 'center' }]}>{t('Pratinjau tidak tersedia', 'Preview unavailable')}</Text>
  </View>;
  // Keep the decoded image until its replacement is ready. A new album resets the view.
  return <View style={s.image}>
    <Image accessible accessibilityLabel={label} source={url} cachePolicy="memory"
      transition={reduced ? 0 : { duration: 110, effect: 'cross-dissolve', skipOnCacheHit: 'memory' }}
      onLoad={() => setLoaded(url)} onError={() => setFailed(url)} contentFit="contain" style={s.fill}/>
    {loading === url && loaded !== url && <View style={[s.image, { position: 'absolute', justifyContent: 'center' }]}>
      <Text style={[s.small, { textAlign: 'center' }]}>{t('Memuat pratinjau…', 'Loading preview…')}</Text>
    </View>}
  </View>;
});

export function Live({ session, onStep, back }: {
  session: Session; onStep: (dir: 'prev' | 'next') => void; back: () => void;
}) {
  useKeepAwake();
  const zoomHint = t('Ketuk untuk memperbesar tanpa mengubah tayangan.', 'Tap to enlarge without changing the live slide.');
  const all = t('Semua slide', 'All slides');
  const next = t('Berikutnya', 'Next');
  const { width, height, fontScale } = useWindowDimensions();
  const [gallery, setGallery] = useState(false);
  const reduced = useReducedMotion();
  const [zoom, setZoom] = useState<number>();
  const [focus, setFocus] = useState(false);
  const { timer, pending, cue, reconnecting } = session;
  const warning = t('Koneksi terputus. Menyambung ulang…', 'Connection lost. Reconnecting…');
  const pos = session.position!;
  const { labels, captions, slides, counts } = useMemo(() => {
    const labels = (pos.labels ?? '').split(' ').map(l => l.split('.')[0]);
    const slides: number[] = [];
    const counts = new Map<string, number>();
    const steps = labels.map((label, i) => {
      if (label) slides.push(i);
      const n = (counts.get(label) ?? 0) + 1;
      counts.set(label, n);
      return n;
    });
    const captions = labels.map((label, i) => 'Slide ' + label +
      (counts.get(label)! > 1 ? ' · ' + steps[i] + '/' + counts.get(label) : ''));
    return { labels, captions, slides, counts };
  }, [pos.labels]);
  const step = pos.step ?? -1;
  const index = pos.next && pos.after != null ? pos.after : -1;
  const album = pos.album && /^[a-f0-9]{32}$/.test(pos.album) && labels[step] ? pos.album : '';
  const [slow, setSlow] = useState(false);
  useEffect(() => {
    if (!pending) { setSlow(false); return; }
    const delay = setTimeout(() => setSlow(true), 900);
    return () => clearTimeout(delay);
  }, [pending]);
  const ahead = useMemo(() => index < 0 ? -1 : labels.findIndex((page, i) => i > index && !!page), [index, labels]);
  useEffect(() => {
    if (!reconnecting && album && ahead >= 0) {
      void Image.prefetch(origin + '/remote/slides/' + album + '/' + ahead, 'memory').catch(() => {});
    }
  }, [album, ahead, reconnecting]);
  const active = t('Tayang', 'Live');
  const following = !!album && index >= 0 && !!labels[index];
  const compact = height < 600;
  const caption = (i: number) => captions[i] ?? '';
  const end = cue ? t('Tunggu operator memulai video.', 'Wait for the operator to start the video.') :
    (pos.handoff ?? pos.page < pos.pages) ? t('Tunggu operator melanjutkan.', 'Wait for the operator to continue.') : t('Slide terakhir', 'Last slide');
  function close() { setZoom(undefined); setGallery(false); }
  return <>
    <Bar back={back} right={album ? <View style={s.row}>
      <Button icon="grid" label={all} iconOnly={width < 380 || fontScale > 1.15} onPress={() => setGallery(true)}/>
      {following && <Button iconOnly icon={focus ? 'shrink' : 'expand'} label={focus ? t('Tampilkan slide berikutnya', 'Show next slide') :
        t('Fokus pada slide aktif', 'Focus on current slide')} onPress={() => setFocus(!focus)}/>}
    </View> : <Text style={s.small}>Remote</Text>}/>
    <ScrollView contentInsetAdjustmentBehavior="automatic" contentContainerStyle={[s.content,
      { justifyContent: 'center', paddingVertical: compact ? 4 : 16, gap: 12, paddingHorizontal: 16 }]}>
      <View style={[s.row, { justifyContent: 'space-between', flexWrap: 'wrap' }]}>
        <View style={s.row}>
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 7, paddingVertical: 5,
            paddingHorizontal: 9, backgroundColor: reconnecting ? colors.gold : colors.tally, borderRadius: 7 }}>
            {!reconnecting && <LiveDot badge/>}
            <Text accessibilityLiveRegion="polite" style={[s.tag, { color: reconnecting ? colors.bg : 'white' }]}>
              {reconnecting ? t('PUTUS', 'OFFLINE') : active.toUpperCase()}
            </Text>
          </View>
          <Text accessibilityLiveRegion="polite" style={[s.title, { fontSize: 36, fontVariant: ['tabular-nums'] }]}>
            {pos.page}<Text style={{ fontSize: 21, color: colors.muted }}> / {pos.pages}</Text>
          </Text>
        </View>
        {!reconnecting && !!timer && <View style={{ alignItems: 'flex-end' }}>
          <Text style={s.small}>{timer[0] < 0 ? t('Lewat waktu', 'Over time') : timer[1] ? t('Sisa waktu', 'Time left') : t('Dijeda', 'Paused')}</Text>
          <Text style={{ fontSize: 24, fontWeight: '600', fontVariant: ['tabular-nums'], color: timer[0] < 0 ? colors.red : colors.gold }}>{clock(timer[0])}</Text>
        </View>}
      </View>
      {!!album && (counts.get(labels[step]) ?? 0) > 1 && <Text style={s.small}>{caption(step)}</Text>}
      {!album && <Text style={s.body}>{t('Booth tidak mengirim pratinjau slide.', 'The booth is not sending slide previews.')}</Text>}
      {album && <View style={{ borderWidth: 2.5, borderRadius: 13, borderColor: reconnecting ? colors.line : colors.live,
        alignSelf: 'center', width: '100%', maxWidth: compact ? Math.max(220, (height - 220) * 16 / 9) : 650 }}>
        <Preview key={album} album={album} index={step} label={reconnecting ? caption(step) : active + ' · ' + caption(step)}/>
      </View>}
      <LiveProgress paused={reconnecting} label="Slide" value={pos.page} total={pos.pages}/>
      {following && !focus ? <View style={[s.panel, s.row, { padding: 10, paddingLeft: 16 }]}>
        <View style={[s.stack, s.fill]}>
          <Text style={s.tag}>{next}</Text><Text style={[s.bold, { fontSize: 20 }]}>{caption(index)}</Text>
        </View>
        <View style={{ width: '49%', aspectRatio: 16 / 9, alignItems: 'center', justifyContent: 'center' }}>
          <Preview key={album} album={album} index={index} label={next + ' · ' + caption(index)}/>
        </View>
      </View> : !pos.next && <Text style={s.bold}>{end}</Text>}
    </ScrollView>
    <View style={{ padding: 16, paddingTop: 0, gap: 8 }}>
      <Text style={[s.small, { textAlign: 'center' }, reconnecting && { color: colors.gold }]} accessibilityLiveRegion="polite">{reconnecting ? warning : pending && slow ? t('Menunggu booth…', 'Waiting for booth…') : ' '}</Text>
      <View style={[s.row, { alignItems: 'stretch', gap: 12 }]}>
        <Button icon="prev" iconOnly big={!compact} label={t('Sebelumnya', 'Previous')} disabled={reconnecting || !pos.prev} pending={pos.prev && pending}
          onPress={() => onStep('prev')} style={{ flex: 1 }}/>
        <Button icon="next" big={!compact} label={t('Lanjut', 'Next')} primary disabled={reconnecting || !pos.next} pending={pos.next && pending}
          onPress={() => onStep('next')} style={{ flex: 2.3 }}/>
      </View>
    </View>
    <Modal animationType={reduced ? 'none' : 'fade'} visible={gallery && !!album} onRequestClose={zoom != null ? () => setZoom(undefined) : close}>
      <SafeAreaView style={[s.fill, { backgroundColor: colors.bg }]}>
        <View style={s.bar}>
          <View style={[s.fill, { paddingVertical: 10, gap: 3 }]}>
            <Text style={s.bold}>{zoom != null ? caption(zoom) : all}</Text>
            {zoom == null && <Text style={s.small}>{zoomHint}</Text>}
          </View>
          <Button label={t('Tutup', 'Close')} icon="close" iconOnly onPress={close}/>
        </View>
        {reconnecting && <Text style={[s.small, { color: colors.gold, textAlign: 'center' }]}>{warning}</Text>}
        <Scene key={zoom ?? 'grid'} back={zoom == null} style={s.fill}>
        {zoom != null ? <ScrollView contentContainerStyle={[s.content, { justifyContent: 'center' }]}>
          <Preview key={album + zoom} album={album} index={zoom} label={caption(zoom)}/>
          <Button label={all} icon="grid" onPress={() => setZoom(undefined)}/>
        </ScrollView> : <FlatList numColumns={2} contentContainerStyle={{ padding: 12 }}
          data={slides} initialNumToRender={8} windowSize={3} maxToRenderPerBatch={6} keyExtractor={i => album + i}
          renderItem={({ item: i }) => <Tap accessibilityLabel={i === step && !reconnecting ? caption(i) + ' · ' + active : caption(i)} accessibilityHint={zoomHint} onPress={() => setZoom(i)}
            style={{ width: '50%', padding: 5, gap: 6 }}>
            <View>
              <Preview album={album} index={i} label={caption(i)}/>
              {i === step && !reconnecting && <View pointerEvents="none" style={{ position: 'absolute', inset: 0, borderColor: colors.red, borderWidth: 2, borderRadius: 10 }}/>}
            </View>
            <Text style={[s.small, { color: i === step ? colors.red : i === index ? colors.mint : colors.text }]}>
              {caption(i)}{i === step ? (reconnecting ? '' : ' · ' + active) : i === index ? ' · ' + next : ''}
            </Text>
          </Tap>}/>}
        </Scene>
      </SafeAreaView>
    </Modal>
  </>;
}

import { useEffect, useState, type ReactNode } from 'react';
import { ScrollView, StyleSheet, Text, TextInput, View, useWindowDimensions,
  type TextInputProps, type ViewStyle } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { language, RequestError } from './api';
import type { EventInfo } from './protocol';
import { Tap } from './motion';

export const t = (indonesian: string, english: string) => language === 'id' ? indonesian : english;
export const colors = { bg: '#242930', panel: '#303741', line: '#464f5b', text: '#e1e5e9', muted: '#b7c1cd',
  mint: '#6fc6ac', ink: '#102921', red: '#ff9ca4', gold: '#e8c884', live: '#de717b', tally: '#a83947' };
export const logoPaths = ['M1 1L18 10H1Z', 'M1 13H25L34 18L25 23H1Z', 'M1 26H18L1 35Z'];

export function errorMessage(e: unknown) {
  switch (e instanceof RequestError ? e.status : 0) {
    case 401: case 403: case 404: return t('Undangan tidak aktif. Periksa kode atau hubungi penyelenggara.', 'Invitation inactive. Check the code or contact the organiser.');
    case 409: return t('Sesi berubah. Periksa kembali materi Anda.', 'The session changed. Check your slides.');
    case 410: return t('Salinan file berubah atau sudah dihapus. Pilih file lagi.', 'The file changed or is no longer available. Choose it again.');
    case 413: return t('File terlalu besar. Pilih file yang lebih kecil.', 'File too large. Choose a smaller file.');
    case 400: case 415: case 422: return t('Periksa format file atau tautan.', 'Check the file format or link.');
    case 429: return t('Terlalu banyak percobaan. Coba lagi nanti.', 'Too many attempts. Try again later.');
    default: return t('Tidak dapat terhubung. Periksa koneksi Anda.', 'Unable to connect. Check your connection.');
  }
}

export function details(event: EventInfo) {
  const date = event.date && new Date(event.date + 'T12:00:00').toLocaleDateString(t('id-ID', 'en-GB'),
    { day: 'numeric', month: 'short', year: 'numeric' });
  const minutes = event.start;
  const time = minutes == null ? '' : [Math.floor(minutes / 60), minutes % 60].map(v => String(v).padStart(2, '0')).join(':');
  return [event.booth, date, time].filter(Boolean).join('  ·  ');
}

const glyphs = {
  back: 'M15 5L8 12L15 19', forward: 'M9 5L16 12L9 19',
  prev: 'M20 12H4M11 5L4 12L11 19', next: 'M4 12H20M13 5L20 12L13 19',
  plus: 'M4 12H20M12 4V20', close: 'M5 5L19 19M19 5L5 19',
  grid: 'M3 3H10V10H3ZM14 3H21V10H14ZM3 14H10V21H3ZM14 14H21V21H14Z',
  scan: 'M3 8V4H7M17 4H21V8M21 16V20H17M7 20H3V16M3 12H21M8 8H10M14 16H16',
  photo: 'M3 4H21V20H3ZM3 16L9 10L14 15L17 12L21 16M15 8H15.1',
  upload: 'M12 15V3M6 9L12 3L18 9M4 15V20H20V15',
  check: 'M4 12L10 18L20 6', down: 'M5 9L12 16L19 9',
  link: 'M10 13A5 5 0 0 0 17 13L21 9A5 5 0 0 0 14 2L12 4M14 11A5 5 0 0 0 7 11L3 15A5 5 0 0 0 10 22L12 20',
  more: 'M5 12H5.2M12 12H12.2M19 12H19.2',
  expand: 'M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15',
  shrink: 'M3 9H9V3M15 3V9H21M21 15H15V21M9 21V15H3',
};
type Glyph = keyof typeof glyphs;
export function Icon({ name, color = colors.text, size = 22 }: { name: Glyph; color?: string; size?: number }) {
  return <Svg width={size} height={size} viewBox="0 0 24 24" accessible={false}>
    <Path d={glyphs[name]} stroke={color} strokeWidth={name === 'more' ? 3.6 : 2} fill="none"
      strokeLinecap="round" strokeLinejoin="round"/>
  </Svg>;
}

export function Button({ label, onPress, icon, primary, quiet, disabled, pending, iconOnly, big, expanded, style }: {
  label: string; onPress: () => void; icon?: Glyph; primary?: boolean; quiet?: boolean; disabled?: boolean; pending?: boolean;
  iconOnly?: boolean; big?: boolean; expanded?: boolean; style?: ViewStyle;
}) {
  const color = primary ? colors.ink : colors.text;
  return <Tap accessibilityLabel={label} accessibilityState={{ disabled: !!disabled || !!pending, busy: !!pending, expanded }}
    disabled={disabled || pending} onPress={onPress}
    style={[s.button, primary && s.primary, quiet && { backgroundColor: 'transparent' },
      big && { minHeight: 84 }, iconOnly && { paddingHorizontal: 0, minWidth: 48 }, style]}>
    {icon && icon !== 'next' && <Icon name={icon} color={color} size={big ? 28 : 21}/>}
    {!iconOnly && <Text style={[s.bold, { color, textAlign: 'center', fontSize: big ? 21 : 16 }]}>{label}</Text>}
    {icon === 'next' && <Icon name="next" color={color} size={big ? 28 : 21}/>}
  </Tap>;
}

export function Bar({ back, right }: { back?: () => void; right?: ReactNode }) {
  const { width, fontScale } = useWindowDimensions();
  const compact = width / fontScale < 320;
  return <View style={s.bar}>
    {back ? <Button icon="back" iconOnly={compact} label={t('Acara saya', 'My events')} onPress={back} quiet style={{ paddingHorizontal: 0, flexShrink: 1 }}/> :
      <View style={[s.row, { flexShrink: 1 }]}>
        <Svg width={22} height={24} viewBox="0 0 36 36" accessible={false}>
          <Path fill={colors.mint} d={logoPaths.join('')}/>
        </Svg>
        <Text numberOfLines={1} adjustsFontSizeToFit style={[s.bold, { letterSpacing: -0.6 }]}>myPresenter</Text>
      </View>}
    {right ?? <Text style={s.small}>Remote</Text>}
  </View>;
}

export function Field(props: TextInputProps) {
  const [focused, setFocused] = useState(false);
  return <TextInput placeholderTextColor={colors.muted} selectionColor={colors.mint}
    autoCorrect={false} onBlur={() => setFocused(false)} onFocus={() => setFocused(true)}
    {...props} style={[s.field, focused && { borderColor: colors.mint }, props.style]}/>;
}

export function Page({ children, center = false }: { children: ReactNode; center?: boolean }) {
  return <ScrollView keyboardShouldPersistTaps="handled" contentInsetAdjustmentBehavior="automatic"
      contentContainerStyle={[s.content, center && { justifyContent: 'center', paddingBottom: 54 }]}>
      {children}
    </ScrollView>;
}

export function Notice({ children }: { children: ReactNode }) {
  return children ? <Text accessibilityLiveRegion="polite" style={[s.body, { color: colors.red }]}>{children}</Text> : null;
}

// Short network round trips should not flash a second screen between pages.
export function Loading({ children }: { children: ReactNode }) {
  const [visible, setVisible] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setVisible(true), 300);
    return () => clearTimeout(timer);
  }, []);
  return visible ? children : null;
}

export const s = StyleSheet.create({
  fill: { flex: 1 },
  wrap: { flex: 1, alignSelf: 'center', width: '100%', maxWidth: 700 },
  bar: { minHeight: 58, paddingHorizontal: 18, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 8 },
  content: { padding: 20, paddingTop: 12, paddingBottom: 32, flexGrow: 1, gap: 16 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  stack: { gap: 8 },
  panel: { backgroundColor: colors.panel, borderColor: colors.line, borderWidth: 1, borderRadius: 16, padding: 16, gap: 8 },
  title: { color: colors.text, fontWeight: '700', fontSize: 29, letterSpacing: -0.9, flexShrink: 1 },
  bold: { color: colors.text, fontWeight: '600', fontSize: 17, flexShrink: 1 },
  body: { color: colors.muted, fontSize: 16, flexShrink: 1 },
  small: { color: colors.muted, fontSize: 14, flexShrink: 1 },
  tag: { color: colors.mint, fontSize: 13, fontWeight: '700', letterSpacing: 0.6 },
  primary: { backgroundColor: colors.mint, borderWidth: 1, borderTopColor: '#95dbc7', borderBottomColor: '#529e89' },
  button: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8, borderRadius: 14,
    borderWidth: 2, borderColor: 'transparent', paddingHorizontal: 14, minHeight: 50, paddingVertical: 10, backgroundColor: colors.panel },
  field: { backgroundColor: colors.panel, borderRadius: 12, borderWidth: 1.5, borderColor: '#828e9c',
    paddingHorizontal: 16, paddingVertical: 12, color: colors.text, fontSize: 17, minHeight: 52 },
  image: { width: '100%', aspectRatio: 16 / 9, backgroundColor: colors.bg, borderRadius: 10, overflow: 'hidden' },
});

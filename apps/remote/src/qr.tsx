import { useEffect, useRef, useState } from 'react';
import { AppState, Keyboard, Modal, ScrollView, Text, View, useWindowDimensions } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { Camera, CameraView } from 'expo-camera';
import { launchImageLibraryAsync } from 'expo-image-picker';
import { invitation } from './protocol';
import { Button, colors, s, t } from './ui';
import { useReducedMotion } from './motion';

export function QrOptions({ disabled, join, report }: {
  disabled: boolean; join: (code: string) => void; report: (message: string) => void;
}) {
  const { width, height, fontScale } = useWindowDimensions();
  const reduced = useReducedMotion();
  const [mode, setMode] = useState<'camera' | 'photo' | 'permission'>();
  const scanning = useRef(false);
  const pending = useRef(false);
  const [hint, setHint] = useState('');
  const cancel = () => { pending.current = scanning.current = false; setMode(undefined); setHint(''); };
  const unavailable = t('Kamera tidak tersedia. Pilih gambar QR atau ketik kode.',
    'Camera unavailable. Choose a QR image or enter the code.');
  const invalid = t('Pilih kode QR dari booth atau undangan myPresenter.',
    'Use the QR code from your booth or myPresenter invitation.');

  useEffect(() => {
    const listener = AppState.addEventListener('change', state => {
      if (state === 'background' && scanning.current) cancel();
    });
    return () => { pending.current = scanning.current = false; listener.remove(); };
  }, []);

  async function scan() {
    if (pending.current || disabled) return;
    pending.current = true;
    Keyboard.dismiss();
    report('');
    setMode('permission');
    try {
      const permission = await Camera.requestCameraPermissionsAsync();
      if (!pending.current) return;
      if (permission.granted && AppState.currentState !== 'background') {
        scanning.current = true;
        setMode('camera');
        return;
      }
      report(t('Izinkan kamera di Pengaturan atau pilih gambar QR.',
        'Allow camera access in Settings or choose a QR image.'));
    } catch { report(unavailable); }
    cancel();
  }

  async function photo() {
    if (pending.current || disabled) return;
    pending.current = true;
    Keyboard.dismiss();
    report('');
    setMode('photo');
    try {
      const result = await launchImageLibraryAsync({ mediaTypes: ['images'], quality: 1 });
      if (result.canceled || !pending.current) return;
      const matches = await Camera.scanFromURLAsync(result.assets[0].uri, ['qr']);
      if (!pending.current) return;
      const codes = new Set(matches.map(match => invitation(match.data)).filter(Boolean));
      const [code] = codes;
      if (code && codes.size === 1) join(code);
      else report(codes.size > 1 ? t('Pilih gambar dengan satu kode QR.', 'Choose an image with one QR code.') : invalid);
    } catch {
      if (pending.current) report(t('Gambar tidak terbaca. Pilih gambar QR yang jelas.', 'Could not read the image. Choose a clear QR code.'));
    } finally { if (pending.current) cancel(); }
  }

  const scanLabel = t('Pindai QR', 'Scan QR');
  const inactive = disabled || !!mode;
  const stack = width / fontScale < 375;
  return <>
    <View style={stack ? s.stack : s.row}>
      <Button label={scanLabel} icon="scan" onPress={scan} disabled={inactive} style={stack ? {} : s.fill}/>
      <Button label={mode === 'photo' ? t('Membaca…', 'Reading…') : t('Gambar QR', 'QR image')}
        icon="photo" onPress={photo} disabled={inactive} style={stack ? {} : s.fill}/>
    </View>
    <Modal visible={mode === 'camera'} onRequestClose={cancel} animationType={reduced ? 'none' : 'fade'}>
      <SafeAreaView style={[s.fill, { backgroundColor: colors.bg }]}>
        <ScrollView contentContainerStyle={[s.content, { alignItems: 'center', justifyContent: 'center' }]}>
          <Text accessibilityRole="header" style={s.title}>{scanLabel}</Text>
          <Text accessibilityLiveRegion="polite" style={[s.body, { textAlign: 'center' }]}>{hint || t('Arahkan kamera ke kode QR myPresenter.',
            'Point your camera at the myPresenter QR code.')}</Text>
          {mode === 'camera' && <View style={{ width: Math.min(width - 48, height * .52, 450), aspectRatio: 1,
            borderRadius: 24, overflow: 'hidden', borderWidth: 2, borderColor: colors.mint }}>
            <CameraView style={s.fill} facing="back" barcodeScannerSettings={{ barcodeTypes: ['qr'] }}
              onMountError={() => { if (scanning.current) { cancel(); report(unavailable); } }}
              onBarcodeScanned={({ data }) => {
                if (!scanning.current) return;
                const code = invitation(data);
                if (!code) { setHint(invalid); return; }
                cancel();
                join(code);
              }}/>
          </View>}
          <Button icon="close" label={t('Batal', 'Cancel')} onPress={cancel}/>
        </ScrollView>
      </SafeAreaView>
    </Modal>
  </>;
}

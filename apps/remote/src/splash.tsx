import { useEffect, useRef } from 'react';
import { AccessibilityInfo, Animated, Easing, StyleSheet, Text, View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { colors, logoPaths } from './ui';

// Start with the same centred, 80-point mark as the system launch screen.
export function Splash({ visible, dismiss }: { visible: boolean; dismiss: () => void }) {
  const time = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!visible) return;
    const animation = Animated.timing(time, {
      toValue: 620, duration: 620, easing: Easing.linear, useNativeDriver: true,
    });
    let frame: number;
    let active = true;
    AccessibilityInfo.isReduceMotionEnabled().then(reduced => {
      if (!active) return;
      if (reduced) dismiss();
      // Let the system hand off its launch window before advancing the logo.
      else frame = requestAnimationFrame(() => {
        frame = requestAnimationFrame(() => {
          animation.start(({ finished }) => { if (finished) dismiss(); });
        });
      });
    }, dismiss);
    return () => { active = false; cancelAnimationFrame(frame); animation.stop(); };
  }, [dismiss, time, visible]);

  const fade = (start: number, end: number, from: number, to: number) =>
    time.interpolate({ inputRange: [start, end], outputRange: [from, to], extrapolate: 'clamp' });
  return <Animated.View pointerEvents="none" aria-hidden style={[StyleSheet.absoluteFill, {
    backgroundColor: colors.bg, alignItems: 'center', justifyContent: 'center', opacity: fade(480, 620, 1, 0),
  }]}>
    <View style={{ width: 80, height: 80 }}>
      {logoPaths.map((d, i) => {
        const shift = i === 1 ? 12 : 8;
        const translateX = time.interpolate({
          inputRange: [0, 75, 150, 255, 360].map(ms => ms + i * 55),
          outputRange: [0, shift / 2, shift, shift / 4, 0], extrapolate: 'clamp',
        });
        return <Animated.View key={d} style={[StyleSheet.absoluteFill, { transform: [{ translateX }] }]}>
          <Svg width={80} height={80} viewBox="0 0 36 36"><Path fill={colors.mint} d={d}/></Svg>
        </Animated.View>;
      })}
    </View>
    <Animated.View style={{ position: 'absolute', top: '50%', marginTop: 56, alignItems: 'center',
      gap: 4, opacity: fade(0, 180, 0, 1) }}>
      <Text allowFontScaling={false} style={{ fontSize: 32, fontWeight: '700', letterSpacing: -1.3, color: colors.text }}>myPresenter</Text>
      <Text allowFontScaling={false} style={{ fontSize: 19, fontWeight: '500', color: colors.muted }}>Remote</Text>
    </Animated.View>
  </Animated.View>;
}

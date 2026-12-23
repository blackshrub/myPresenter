import { memo, useEffect, useLayoutEffect, useState } from 'react';
import { Animated, Easing, View } from 'react-native';
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { useReducedMotion } from './motion';
import { colors } from './ui';

const breath = 2500;
const sweep = 3400;
const advance = 300;

// Run one cycle at a time. A stalled JS runtime can't keep signalling a live feed.
function useCycle(duration: number, paused = false) {
  const reduced = useReducedMotion();
  const [phase] = useState(() => new Animated.Value(0));
  useEffect(() => {
    if (reduced || paused) { phase.setValue(0); return; }
    const cycle = Animated.timing(phase, {
      toValue: 1, duration, easing: Easing.linear, useNativeDriver: true, isInteraction: false,
    });
    let active = true;
    function repeat() {
      phase.setValue(0);
      cycle.start(({ finished }) => { if (active && finished) repeat(); });
    }
    repeat();
    return () => { active = false; cycle.stop(); };
  }, [duration, phase, reduced, paused]);
  return phase;
}

export const LiveDot = memo(function LiveDot({ badge = false }: { badge?: boolean }) {
  const phase = useCycle(breath);
  const size = badge ? 7 : 13;
  const glow = badge ? '#fff1ed' : colors.live;
  const strength = phase.interpolate({ inputRange: [0, .5, 1], outputRange: [0, 1, 0], easing: Easing.inOut(Easing.sin) });
  return <View aria-hidden style={{ width: size, height: size }}>
    <Animated.View style={{ position: 'absolute', width: size, height: size, borderRadius: size,
      backgroundColor: glow, opacity: strength.interpolate({ inputRange: [0, 1], outputRange: [.12, .32] }),
      transform: [{ scale: strength.interpolate({ inputRange: [0, 1], outputRange: [1.24, 1.95] }) }] }}/>
    <View style={{ width: size, height: size, borderRadius: size, backgroundColor: glow,
      borderWidth: badge ? 0 : 2, borderColor: colors.red }}/>
  </View>;
});

// Two identical gradient periods slide behind a fixed, clipped progress value.
export const LiveProgress = memo(function LiveProgress({ label, value, total, text, paused }: {
  label: string; value: number; total: number; text?: string; paused?: boolean;
}) {
  const phase = useCycle(sweep, paused);
  const reduced = useReducedMotion();
  const target = value / total;
  const [fraction] = useState(() => new Animated.Value(target));
  useLayoutEffect(() => {
    if (reduced) { fraction.setValue(target); return; }
    const move = Animated.timing(fraction, {
      toValue: target, duration: advance, easing: Easing.bezier(.22, .8, .24, 1),
      useNativeDriver: true, isInteraction: false,
    });
    move.start();
    return () => move.stop();
  }, [fraction, target, reduced]);
  const [width, setWidth] = useState(0);
  return <View accessible accessibilityRole="progressbar" accessibilityLabel={label}
    accessibilityValue={{ min: 0, max: total, now: value, text }}
    style={{ height: 6, borderRadius: 3, backgroundColor: '#40464d', overflow: 'hidden' }}>
    <Animated.View onLayout={e => setWidth(e.nativeEvent.layout.width)}
      style={{ transformOrigin: 'left center', transform: [{ scaleX: fraction }],
        height: '100%', backgroundColor: colors.mint, overflow: 'hidden', borderRadius: 3 }}>
      <Animated.View style={{ position: 'absolute', right: 0, width: '200%', height: '100%',
        transform: [{ translateX: Animated.multiply(phase, width) }] }}>
        <Svg width="100%" height="100%" aria-hidden>
          <Defs>
            <LinearGradient id="stream" x1="0%" y1="0%" x2="100%" y2="0%">
              <Stop offset="0%" stopColor="#59beba"/>
              <Stop offset="13%" stopColor="#73d3b2"/>
              <Stop offset="23%" stopColor="#b9f8da"/>
              <Stop offset="33%" stopColor="#73d3b2"/>
              <Stop offset="50%" stopColor="#59beba"/>
              <Stop offset="63%" stopColor="#73d3b2"/>
              <Stop offset="73%" stopColor="#b9f8da"/>
              <Stop offset="83%" stopColor="#73d3b2"/>
              <Stop offset="100%" stopColor="#59beba"/>
            </LinearGradient>
          </Defs>
          <Rect width="100%" height="100%" fill="url(#stream)"/>
        </Svg>
      </Animated.View>
    </Animated.View>
  </View>;
});

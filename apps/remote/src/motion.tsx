import { createContext, useContext, useEffect, useLayoutEffect, useState, type ReactNode } from 'react';
import { AccessibilityInfo, Animated, Easing, Pressable, View, type PressableProps, type StyleProp, type ViewStyle } from 'react-native';

// Resolve the system preference once, including changes while Remote is open.
const Reduced = createContext<boolean | null>(null);
export const useReducedMotion = () => useContext(Reduced) !== false;
export function MotionProvider({ children }: { children: ReactNode }) {
  const [reduced, setReduced] = useState<boolean | null>(null);
  useEffect(() => {
    let initial = true;
    const sub = AccessibilityInfo.addEventListener('reduceMotionChanged', value => {
      initial = false;
      setReduced(value);
    });
    AccessibilityInfo.isReduceMotionEnabled().then(value => {
      if (initial) setReduced(value);
    }, () => { if (initial) setReduced(true); });
    return () => { initial = false; sub.remove(); };
  }, []);
  return <Reduced.Provider value={reduced}>{children}</Reduced.Provider>;
}

const settle = Easing.bezier(.22, .8, .24, 1);
function move(value: Animated.Value, toValue: number, duration: number) {
  const animation = Animated.timing(value, { toValue, duration, easing: settle,
    useNativeDriver: true, isInteraction: false });
  animation.start();
  return () => animation.stop();
}

export function useSelection(selected: boolean) {
  const reduced = useReducedMotion();
  const [position] = useState(() => new Animated.Value(+selected));
  useLayoutEffect(() => {
    if (reduced) position.setValue(+selected);
    else return move(position, +selected, 210);
  }, [position, reduced, selected]);
  return position;
}

// Animate only a new destination. Socket updates and timer ticks keep their
// existing view and never wait for a transition to finish.
export function Scene({ children, back, style }: { children: ReactNode; back?: boolean; style?: StyleProp<ViewStyle> }) {
  const reduced = useReducedMotion();
  const [progress] = useState(() => new Animated.Value(reduced ? 1 : 0));
  useLayoutEffect(() => {
    if (reduced) progress.setValue(1);
    else return move(progress, 1, back ? 190 : 245);
  }, [progress, reduced, back]);
  return <Animated.View style={[style, {
    opacity: progress.interpolate({ inputRange: [0, 1], outputRange: [.18, 1] }),
    transform: [{ translateX: progress.interpolate({ inputRange: [0, 1], outputRange: [back ? -16 : 20, 0] }) }],
  }]}>{children}</Animated.View>;
}

const AnimatedPressable = Animated.createAnimatedComponent(Pressable);
export function Tap({ style, ...props }: Omit<PressableProps, 'style' | 'onPressIn' | 'onPressOut'> & { style?: StyleProp<ViewStyle> }) {
  const reduced = useReducedMotion();
  const [depth] = useState(() => new Animated.Value(0));
  const [focus, setFocus] = useState(false);
  useLayoutEffect(() => {
    if (reduced || props.disabled) depth.setValue(0);
  }, [depth, reduced, props.disabled]);
  return <AnimatedPressable accessibilityRole="button" {...props}
    onFocus={e => { setFocus(true); props.onFocus?.(e); }}
    onBlur={e => { setFocus(false); props.onBlur?.(e); }}
    onPressIn={() => reduced ? depth.setValue(1) : move(depth, 1, 75)}
    onPressOut={() => reduced ? depth.setValue(0) : move(depth, 0, 140)}
    style={[style, focus && { outlineWidth: 2, outlineOffset: 1, outlineColor: '#fff' }, {
      opacity: props.disabled && !props.accessibilityState?.busy ? .5 : depth.interpolate({ inputRange: [0, 1], outputRange: [1, .76] }),
      transform: reduced ? [] : [{ scale: depth.interpolate({ inputRange: [0, 1], outputRange: [1, .97] }) }],
    }]}/>;
}

// Clip the timeline at its measured height, including wrapped and scaled text.
// Only this height uses the JS driver. Press and navigation stay native.
export function Disclosure({ open, children }: { open: boolean; children: ReactNode }) {
  const reduced = useReducedMotion();
  const [height, setHeight] = useState(0);
  const [progress] = useState(() => new Animated.Value(+open));
  useLayoutEffect(() => {
    if (reduced) { progress.setValue(+open); return; }
    const animation = Animated.timing(progress, {
      toValue: +open, duration: open ? 250 : 185, easing: settle, useNativeDriver: false,
    });
    animation.start();
    return () => animation.stop();
  }, [progress, open, reduced]);
  return <Animated.View aria-hidden={!open} importantForAccessibility={open ? 'auto' : 'no-hide-descendants'}
    pointerEvents={open ? 'auto' : 'none'} style={{ overflow: 'hidden',
      height: Animated.multiply(progress, height), opacity: progress }}>
    <View style={{ position: 'absolute', left: 0, right: 0, top: 0, paddingTop: 8 }}
      onLayout={e => setHeight(e.nativeEvent.layout.height)}>{children}</View>
  </Animated.View>;
}

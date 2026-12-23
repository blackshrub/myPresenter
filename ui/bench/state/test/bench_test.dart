// Rebuild cost of five state-management options for the operator UI, measured with the same widget
// tree: a 120-tile slide grid that depends on the slide on air, two timer readouts, a look label and an
// output label. Telemetry arrives as a new immutable object per frame at 30 per second; during a
// sermon only the timers change. Each option lets every widget subscribe to its own slice.
//
// Run: flutter test bench/state (debug-mode JIT: compare the options, not the absolute numbers).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart' as bloc;
import 'package:flutter_riverpod/flutter_riverpod.dart' as rp;
import 'package:flutter_test/flutter_test.dart';
import 'package:signals_flutter/signals_flutter.dart' as sg;
import 'package:state_beacon/state_beacon.dart' as sb;

@immutable
class Tele {
  const Tele(this.slide, this.timers, this.look, this.receivers);
  final int? slide;
  final List<double> timers;
  final String look;
  final int receivers;
}

const tiles = 120;
const ticks = 3000;
var builds = 0;

Tele tele(int i) => Tele(i ~/ 300, [1500 - i / 30, 2100 - i / 30], 'Lirik', 1);

Widget tile(int i, bool live) {
  builds++;
  return SizedBox(width: 40, height: 20, child: Text(live ? 'L$i' : '$i'));
}

Widget readout(double s) {
  builds++;
  return Text('${s ~/ 60}:${(s % 60).floor()}');
}

Widget label(String s) {
  builds++;
  return Text(s);
}

Widget shell(List<Widget> grid, List<Widget> rest) => Directionality(
  textDirection: TextDirection.ltr,
  child: Column(children: [Wrap(children: grid), ...rest]),
);

// ---- plain ValueNotifier: the controller splits telemetry into slices and notifies only on change
class Live {
  final slide = ValueNotifier<int?>(null);
  final t0 = ValueNotifier<double>(0), t1 = ValueNotifier<double>(0);
  final look = ValueNotifier<String>(''), receivers = ValueNotifier<int>(0);
  void apply(Tele t) {
    slide.value = t.slide;
    t0.value = t.timers[0];
    t1.value = t.timers[1];
    look.value = t.look;
    receivers.value = t.receivers;
  }
}

Widget vnTree(Live l) => shell(
  [
    for (var i = 0; i < tiles; i++)
      ValueListenableBuilder<int?>(valueListenable: l.slide, builder: (_, s, _) => tile(i, s == i)),
  ],
  [
    ValueListenableBuilder<double>(valueListenable: l.t0, builder: (_, v, _) => readout(v)),
    ValueListenableBuilder<double>(valueListenable: l.t1, builder: (_, v, _) => readout(v)),
    ValueListenableBuilder<String>(valueListenable: l.look, builder: (_, v, _) => label(v)),
    ValueListenableBuilder<int>(valueListenable: l.receivers, builder: (_, v, _) => label('$v')),
  ],
);

// ---- Riverpod 3: one Notifier holding the telemetry, widgets watch .select(slice)
class TeleN extends rp.Notifier<Tele> {
  @override
  Tele build() => tele(0);
  void set(Tele t) => state = t;
}

final teleP = rp.NotifierProvider<TeleN, Tele>(TeleN.new);

class RpTile extends rp.ConsumerWidget {
  const RpTile(this.i, {super.key});
  final int i;
  @override
  Widget build(BuildContext context, rp.WidgetRef ref) => tile(i, ref.watch(teleP.select((t) => t.slide == i)));
}

class RpSel<T> extends rp.ConsumerWidget {
  const RpSel(this.sel, this.view, {super.key});
  final T Function(Tele) sel;
  final Widget Function(T) view;
  @override
  Widget build(BuildContext context, rp.WidgetRef ref) => view(ref.watch(teleP.select(sel)));
}

Widget rpTree() => shell(
  [for (var i = 0; i < tiles; i++) RpTile(i)],
  [
    RpSel<double>((t) => t.timers[0], readout),
    RpSel<double>((t) => t.timers[1], readout),
    RpSel<String>((t) => t.look, label),
    RpSel<int>((t) => t.receivers, (v) => label('$v')),
  ],
);

// ---- Bloc 9: a Cubit of telemetry, BlocSelector per slice
class TeleCubit extends bloc.Cubit<Tele> {
  TeleCubit() : super(tele(0));
  void set(Tele t) => emit(t);
}

Widget blocTree(TeleCubit c) => bloc.BlocProvider.value(
  value: c,
  child: shell(
    [
      for (var i = 0; i < tiles; i++)
        bloc.BlocSelector<TeleCubit, Tele, bool>(selector: (t) => t.slide == i, builder: (_, v) => tile(i, v)),
    ],
    [
      bloc.BlocSelector<TeleCubit, Tele, double>(selector: (t) => t.timers[0], builder: (_, v) => readout(v)),
      bloc.BlocSelector<TeleCubit, Tele, double>(selector: (t) => t.timers[1], builder: (_, v) => readout(v)),
      bloc.BlocSelector<TeleCubit, Tele, String>(selector: (t) => t.look, builder: (_, v) => label(v)),
      bloc.BlocSelector<TeleCubit, Tele, int>(selector: (t) => t.receivers, builder: (_, v) => label('$v')),
    ],
  ),
);

// ---- signals 7: one signal, computed slices, Watch widgets
Widget sgTree(sg.Signal<Tele> s) {
  final t0 = sg.computed(() => s.value.timers[0]), t1 = sg.computed(() => s.value.timers[1]);
  final look = sg.computed(() => s.value.look), rec = sg.computed(() => s.value.receivers);
  return shell(
    [
      for (var i = 0; i < tiles; i++)
        (() {
          final live = sg.computed(() => s.value.slide == i);
          return sg.Watch((_) => tile(i, live.value));
        })(),
    ],
    [
      sg.Watch((_) => readout(t0.value)),
      sg.Watch((_) => readout(t1.value)),
      sg.Watch((_) => label(look.value)),
      sg.Watch((_) => label('${rec.value}')),
    ],
  );
}

// ---- state_beacon 4: one writable beacon, derived slices, watch(context)
class SbView<T> extends StatelessWidget {
  const SbView(this.b, this.view, {super.key});
  final sb.ReadableBeacon<T> b;
  final Widget Function(T) view;
  @override
  Widget build(BuildContext context) => view(b.watch(context));
}

Widget sbTree(sb.WritableBeacon<Tele> s) => shell(
  [for (var i = 0; i < tiles; i++) SbView<bool>(sb.Beacon.derived(() => s.value.slide == i), (v) => tile(i, v))],
  [
    SbView<double>(sb.Beacon.derived(() => s.value.timers[0]), readout),
    SbView<double>(sb.Beacon.derived(() => s.value.timers[1]), readout),
    SbView<String>(sb.Beacon.derived(() => s.value.look), label),
    SbView<int>(sb.Beacon.derived(() => s.value.receivers), (v) => label('$v')),
  ],
);

final results = <String>[];

Future<void> run(WidgetTester tester, String name, Widget tree, void Function(Tele) apply) async {
  await tester.pumpWidget(tree);
  apply(tele(0));
  await tester.pump();
  final us = <int>[];
  builds = 0;
  var late = 0;
  final sw = Stopwatch();
  for (var i = 1; i <= ticks; i++) {
    sw
      ..reset()
      ..start();
    apply(tele(i));
    await tester.pump();
    sw.stop();
    us.add(sw.elapsedMicroseconds);
    if (i % 10 == 0) {
      final t = tele(i).timers;
      if (find.text('${t[0] ~/ 60}:${(t[0] % 60).floor()}').evaluate().isEmpty ||
          find.text('${t[1] ~/ 60}:${(t[1] % 60).floor()}').evaluate().isEmpty) {
        late++;
      }
    }
  }
  await tester.pump();
  // every option must show the last telemetry: both readouts and the live tile
  final last = tele(ticks);
  final shown = [for (final s in last.timers) '${s ~/ 60}:${(s % 60).floor()}', 'L${last.slide}'];
  final missing = shown.where((t) => find.text(t).evaluate().isEmpty).toList();
  us.sort();
  final mean = us.reduce((a, b) => a + b) / us.length;
  final line =
      '$name: mean ${mean.toStringAsFixed(0)} us, p50 ${us[us.length ~/ 2]} us, p99 ${us[(us.length * 0.99).floor()]} us, '
      'builds per tick ${(builds / ticks).toStringAsFixed(2)}${missing.isEmpty ? '' : ', STALE: $missing'}, frames behind telemetry $late of ${ticks ~/ 10} checked';
  results.add(line);
  await tester.pumpWidget(const SizedBox());
}

void main() {
  testWidgets('state management rebuild cost', (tester) async {
    for (var round = 0; round < 2; round++) {
      // round 0 warms the JIT; round 1 is reported
      results.clear();
      final live = Live();
      await run(tester, 'ValueNotifier', vnTree(live), live.apply);
      final container = rp.ProviderContainer();
      await run(
        tester,
        'Riverpod 3.5',
        rp.UncontrolledProviderScope(container: container, child: rpTree()),
        (t) => container.read(teleP.notifier).set(t),
      );
      final cubit = TeleCubit();
      await run(tester, 'Bloc 9.1', blocTree(cubit), cubit.set);
      final s = sg.signal(tele(0));
      await run(tester, 'signals 7.1', sgTree(s), (t) => s.value = t);
      final b = sb.Beacon.writable(tele(0));
      await run(tester, 'state_beacon 4.0', sbTree(b), (t) => b.value = t);
    }
    final out = results.join('\n');
    stdout.writeln(out);
  });
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:next_ui/next_ui.dart';

const _spec = NeoSwitchSpec.fallback;
final _thumb = find.byKey(const ValueKey<String>('neo-switch-thumb'));
final _track = find.byKey(const ValueKey<String>('neo-switch-track'));

Widget _app(Widget child, {bool disableAnimations = false}) => CupertinoApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: NeoButtonTheme(
      data: const NeoButtonThemeData(enableHapticFeedback: false),
      child: Center(child: child),
    ),
  ),
);

/// A parent that accepts every request, like a real settings row.
class _Host extends StatefulWidget {
  const _Host({this.initial = false, this.onChanged});
  final bool initial;
  final ValueChanged<bool>? onChanged;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late bool _value = widget.initial;

  @override
  Widget build(BuildContext context) => NeoSwitch(
    value: _value,
    semanticsLabel: 'Sync',
    onChanged: (value) {
      widget.onChanged?.call(value);
      setState(() => _value = value);
    },
  );
}

/// A parent that starts a slow change on each request and lets the test
/// finish it, like an activation toggle waiting on the Workspace.
class _SlowHost extends StatefulWidget {
  const _SlowHost({super.key, this.requests});
  final List<bool>? requests;

  @override
  State<_SlowHost> createState() => _SlowHostState();
}

class _SlowHostState extends State<_SlowHost> {
  bool value = false;
  bool loading = false;
  bool? _pending;

  void finish({required bool succeeded}) => setState(() {
    if (succeeded) value = _pending!;
    loading = false;
    _pending = null;
  });

  void startElsewhere() => setState(() => loading = true);

  @override
  Widget build(BuildContext context) => NeoSwitch(
    value: value,
    loading: loading,
    semanticsLabel: 'Activate',
    onChanged: (requested) {
      widget.requests?.add(requested);
      setState(() {
        loading = true;
        _pending = requested;
      });
    },
  );
}

final _spinner = find.byKey(const ValueKey<String>('neo-switch-spinner'));

/// Pumps frame by frame for [total], for a switch whose spinner keeps
/// pumpAndSettle from ever settling.
Future<void> _run(WidgetTester tester, [int ms = 800]) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

double _spinnerOpacity(WidgetTester tester) =>
    _spinner.evaluate().isEmpty ? 0 : tester.widget<Opacity>(_spinner).opacity;

/// The thumb's layout box inside the track, before the press scale.
Rect _thumbRect(WidgetTester tester) {
  final box = tester.widget<Positioned>(
    find.ancestor(of: _thumb, matching: find.byType(Positioned)).first,
  );
  return Rect.fromLTWH(box.left!, box.top!, box.width!, box.height!);
}

/// Pumps one frame every 8 ms for [total] and records the thumb each frame.
Future<List<Rect>> _sample(WidgetTester tester, Duration total) async {
  final frames = <Rect>[];
  for (var t = Duration.zero; t < total; t += const Duration(milliseconds: 8)) {
    await tester.pump(const Duration(milliseconds: 8));
    frames.add(_thumbRect(tester));
  }
  return frames;
}

/// Drags the thumb by [dx] with a mouse, one pixel every 40 ms, slow enough
/// that the release is never a fling.
Future<void> _slowDrag(WidgetTester tester, double dx) async {
  final gesture = await tester.startGesture(
    tester.getCenter(_thumb),
    kind: PointerDeviceKind.mouse,
  );
  for (var i = 0; i < dx; i++) {
    await gesture.moveBy(const Offset(1, 0));
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 200));
  await gesture.up();
}

void main() {
  testWidgets('a tap requests the opposite value', (tester) async {
    final requests = <bool>[];
    await tester.pumpWidget(
      _app(NeoSwitch(value: false, onChanged: requests.add)),
    );
    await tester.tap(_track);
    expect(requests, <bool>[true]);
  });

  testWidgets('the thumb rests at either end', (tester) async {
    await tester.pumpWidget(_app(const _Host()));
    expect(_thumbRect(tester).left, _spec.thumbInset);
    expect(_thumbRect(tester).width, _spec.thumbSize);

    await tester.tap(_track);
    await tester.pumpAndSettle();
    final rect = _thumbRect(tester);
    expect(rect.left, closeTo(_spec.thumbInset + _spec.travel, 0.01));
    expect(rect.width, closeTo(_spec.thumbSize, 0.01));
  });

  testWidgets('the thumb squashes against the far wall and rebounds', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const _Host()));
    await tester.tap(_track);
    final frames = await _sample(tester, const Duration(milliseconds: 700));

    final wall = _spec.trackWidth - _spec.thumbInset;
    final narrowest = frames
        .map((r) => r.width)
        .reduce((a, b) => a < b ? a : b);
    // The overshoot shows up as a squash of more than a pixel.
    expect(narrowest, lessThan(_spec.thumbSize - 1));
    expect(narrowest, greaterThanOrEqualTo(_spec.thumbSize - _spec.maxSquash));
    // The thumb never leaves the track.
    for (final rect in frames) {
      expect(rect.right, lessThanOrEqualTo(wall + 0.01));
      expect(rect.left, greaterThanOrEqualTo(_spec.thumbInset - 0.01));
    }
    // And it rebounds: after the squash it comes off the wall for a moment.
    final squashAt = frames.indexWhere((r) => r.width == narrowest);
    expect(
      frames.skip(squashAt).any((r) => r.right < wall - 0.05),
      isTrue,
      reason: 'the thumb should swing back after the squash',
    );
    await tester.pumpAndSettle();
    expect(_thumbRect(tester).width, closeTo(_spec.thumbSize, 0.01));
  });

  testWidgets('the track color follows the thumb', (tester) async {
    await tester.pumpWidget(_app(const _Host()));
    final onTrack = find.byKey(const ValueKey<String>('neo-switch-on-track'));
    expect(onTrack, findsNothing);

    await tester.tap(_track);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final mid = tester.widget<Opacity>(onTrack).opacity;
    expect(mid, greaterThan(0));
    expect(mid, lessThan(1));

    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(onTrack).opacity, 1);
  });

  testWidgets('reduced motion slides linearly with no squash', (tester) async {
    await tester.pumpWidget(_app(const _Host(), disableAnimations: true));
    await tester.tap(_track);
    final frames = await _sample(tester, const Duration(milliseconds: 160));
    for (final rect in frames) {
      expect(rect.width, closeTo(_spec.thumbSize, 0.01));
    }
    expect(frames.last.left, closeTo(_spec.thumbInset + _spec.travel, 0.01));
  });

  testWidgets('pressing stretches the thumb toward its destination', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const _Host()));
    final gesture = await tester.startGesture(tester.getCenter(_track));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    var rect = _thumbRect(tester);
    expect(rect.left, closeTo(_spec.thumbInset, 0.01));
    expect(rect.width, closeTo(_spec.thumbSize + _spec.pressStretch, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();

    // Now on: a press reaches back toward off.
    final again = await tester.startGesture(tester.getCenter(_track));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    rect = _thumbRect(tester);
    expect(rect.right, closeTo(_spec.trackWidth - _spec.thumbInset, 0.01));
    expect(rect.width, closeTo(_spec.thumbSize + _spec.pressStretch, 0.01));
    await again.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('a parent that keeps its value leaves the switch in place', (
    tester,
  ) async {
    final requests = <bool>[];
    await tester.pumpWidget(
      _app(NeoSwitch(value: false, onChanged: requests.add)),
    );
    await tester.tap(_track);
    await tester.pumpAndSettle();
    expect(requests, <bool>[true]);
    expect(_thumbRect(tester).left, closeTo(_spec.thumbInset, 0.01));
  });

  testWidgets('dragging past halfway turns the switch on', (tester) async {
    final requests = <bool>[];
    await tester.pumpWidget(_app(_Host(onChanged: requests.add)));
    await _slowDrag(tester, 14);
    await tester.pumpAndSettle();
    expect(requests, <bool>[true]);
    expect(
      _thumbRect(tester).left,
      closeTo(_spec.thumbInset + _spec.travel, 0.01),
    );
  });

  testWidgets('a short slow drag returns the thumb home', (tester) async {
    final requests = <bool>[];
    await tester.pumpWidget(_app(_Host(onChanged: requests.add)));
    await _slowDrag(tester, 5);
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(_thumbRect(tester).left, closeTo(_spec.thumbInset, 0.01));
  });

  testWidgets('a disabled switch dims and ignores input', (tester) async {
    await tester.pumpWidget(
      _app(const NeoSwitch(value: true, onChanged: null)),
    );
    await tester.tap(_track, warnIfMissed: false);
    await tester.pumpAndSettle();
    final opacity = tester.widget<AnimatedOpacity>(
      find.ancestor(of: _track, matching: find.byType(AnimatedOpacity)),
    );
    expect(opacity.opacity, NeoButtonThemeData.fallback.disabledOpacity);
    expect(
      _thumbRect(tester).left,
      closeTo(_spec.thumbInset + _spec.travel, 0.01),
    );
  });

  testWidgets('semantics report the toggled state and label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const _Host(initial: true)));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Sync')),
      isSemantics(
        label: 'Sync',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('the keyboard toggles the switch and shows a focus ring', (
    tester,
  ) async {
    final previous = FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = previous);

    final requests = <bool>[];
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);
    await tester.pumpWidget(
      _app(
        NeoSwitch(value: false, onChanged: requests.add, focusNode: focusNode),
      ),
    );
    focusNode.requestFocus();
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('neo-switch-focus-ring')),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(requests, <bool>[true]);
  });

  group('loading', () {
    final host = GlobalKey<_SlowHostState>();
    final on = _spec.thumbInset + _spec.travel;

    testWidgets('the thumb travels to the request and the spinner waits', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_SlowHost(key: host)));
      await tester.tap(_track);
      await tester.pump();
      expect(host.currentState!.loading, isTrue);
      expect(host.currentState!.value, isFalse);

      // The thumb leaves at once, on the usual spring.
      final frames = await _sample(tester, const Duration(milliseconds: 120));
      expect(frames.last.left, greaterThan(_spec.thumbInset + 4));
      // A quick change would be over by now: no spinner yet.
      expect(_spinnerOpacity(tester), 0);

      await _run(tester);
      expect(_thumbRect(tester).left, closeTo(on, 0.01));
      expect(_spinnerOpacity(tester), 1);
      // Loading is not disabled: the switch keeps its full opacity.
      final opacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: _track, matching: find.byType(AnimatedOpacity)),
      );
      expect(opacity.opacity, 1);
    });

    testWidgets('success leaves the thumb in place and hides the spinner', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_SlowHost(key: host)));
      await tester.tap(_track);
      await _run(tester);

      host.currentState!.finish(succeeded: true);
      final frames = await _sample(tester, const Duration(milliseconds: 200));
      for (final rect in frames) {
        expect(rect.left, closeTo(on, 0.01));
      }
      expect(_spinner, findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('failure springs the thumb back', (tester) async {
      await tester.pumpWidget(_app(_SlowHost(key: host)));
      await tester.tap(_track);
      await _run(tester);

      host.currentState!.finish(succeeded: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(_thumbRect(tester).left, lessThan(on - 1));
      await tester.pumpAndSettle();
      expect(_thumbRect(tester).left, closeTo(_spec.thumbInset, 0.01));
      expect(_spinner, findsNothing);
    });

    testWidgets('input is ignored while loading', (tester) async {
      final requests = <bool>[];
      await tester.pumpWidget(_app(_SlowHost(key: host, requests: requests)));
      await tester.tap(_track);
      await _run(tester);
      await tester.tap(_track);
      await _slowDrag(tester, -14);
      await _run(tester);
      expect(requests, <bool>[true]);
      expect(_thumbRect(tester).left, closeTo(on, 0.01));
      host.currentState!.finish(succeeded: true);
      await tester.pumpAndSettle();
    });

    testWidgets('loading started elsewhere keeps the thumb still', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_SlowHost(key: host)));
      host.currentState!.startElsewhere();
      await tester.pump();
      final frames = await _sample(tester, const Duration(milliseconds: 400));
      for (final rect in frames) {
        expect(rect.left, closeTo(_spec.thumbInset, 0.01));
      }
      expect(_spinnerOpacity(tester), 1);
      host.currentState!.finish(succeeded: false);
      await tester.pumpAndSettle();
    });

    testWidgets('a turned-down request is forgotten', (tester) async {
      var loading = false;
      late StateSetter rebuild;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return NeoSwitch(
                value: false,
                loading: loading,
                onChanged: (_) {},
              );
            },
          ),
        ),
      );
      await tester.tap(_track);
      await tester.pumpAndSettle();
      rebuild(() => loading = true);
      await tester.pump();
      final frames = await _sample(tester, const Duration(milliseconds: 300));
      for (final rect in frames) {
        expect(rect.left, closeTo(_spec.thumbInset, 0.01));
      }
      rebuild(() => loading = false);
      await tester.pumpAndSettle();
    });

    testWidgets('a turned-down drag goes home', (tester) async {
      await tester.pumpWidget(_app(NeoSwitch(value: false, onChanged: (_) {})));
      await _slowDrag(tester, 14);
      await tester.pumpAndSettle();
      expect(_thumbRect(tester).left, closeTo(_spec.thumbInset, 0.01));
    });

    testWidgets('a loading switch does not dim when its host disables it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const NeoSwitch(value: true, loading: true, onChanged: null)),
      );
      await _run(tester);
      final opacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: _track, matching: find.byType(AnimatedOpacity)),
      );
      expect(opacity.opacity, 1);
      expect(_spinnerOpacity(tester), 1);
    });

    testWidgets('reduced motion shows a still spinner', (tester) async {
      await tester.pumpWidget(
        _app(_SlowHost(key: host), disableAnimations: true),
      );
      await tester.tap(_track);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_spinnerOpacity(tester), 1);
      // Nothing keeps ticking, so the frame settles while still loading.
      await tester.pumpAndSettle();
      expect(host.currentState!.loading, isTrue);
      expect(_thumbRect(tester).left, closeTo(on, 0.01));
    });
  });

  test('the default dark off track stands apart from the thumb', () {
    expect(
      _spec.offTrack.resolve(Brightness.dark),
      isNot(NeoButtonColors.card.resolve(Brightness.dark)),
    );
    expect(
      _spec.offTrack.resolve(Brightness.light),
      isNot(NeoButtonColors.card.resolve(Brightness.light)),
    );
  });

  test('the switch spec joins the theme data', () {
    const custom = NeoSwitchSpec(trackWidth: 44, trackHeight: 24);
    final theme = NeoButtonThemeData.fallback.copyWith(switchSpec: custom);
    expect(theme.switchSpec, custom);
    expect(theme, isNot(NeoButtonThemeData.fallback));
    expect(theme, NeoButtonThemeData.fallback.copyWith(switchSpec: custom));
    expect(custom.thumbSize, 20);
    expect(custom.travel, 20);
    expect(custom.copyWith(maxSquash: 2).maxSquash, 2);
    expect(custom.copyWith(), custom);
  });
}

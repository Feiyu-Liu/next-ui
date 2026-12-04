import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:next_ui/next_ui.dart';

void main() {
  testWidgets('uses the shared top fade and keeps its edge guard fixed', (
    tester,
  ) async {
    await tester.runAsync(MyTopProgressiveBlur.precache);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 400);
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    const blurKey = Key('top-blur');
    const guardKey = Key('my-ui-top-progressive-blur-edge-guard');
    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: MyTopProgressiveBlur(
            key: blurKey,
            blurExtent: 124,
            edgeGuardColor: const Color(0xFFFAFAFA),
            child: CustomScrollView(
              controller: controller,
              slivers: const [
                SliverToBoxAdapter(child: SizedBox(height: 1200)),
              ],
            ),
          ),
        ),
      ),
    );

    final guard = find.byKey(guardKey);
    final initialGuardTop = tester.getTopLeft(guard);
    expect(tester.getTopLeft(guard), tester.getTopLeft(find.byKey(blurKey)));
    expect(tester.getSize(guard).height, 1);

    controller.jumpTo(160);
    await tester.pump();

    expect(tester.getTopLeft(guard), initialGuardTop);
  });
  testWidgets(
    'child and horizontal-pass snapshots stay within the padded band',
    (tester) async {
      await tester.runAsync(MyTopProgressiveBlur.precache);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final created = <Size>[];
      final previous = ui.Image.onCreate;
      ui.Image.onCreate = (image) {
        created.add(Size(image.width.toDouble(), image.height.toDouble()));
        previous?.call(image);
      };
      addTearDown(() => ui.Image.onCreate = previous);
      for (final height in [800.0, 1600.0]) {
        tester.view.physicalSize = Size(600, height);
        created.clear();
        await tester.pumpWidget(
          CupertinoApp(
            home: MyTopProgressiveBlur(
              blurExtent: 124,
              child: const ColoredBox(color: Color(0xff2468ac)),
            ),
          ),
        );
        await tester.pump();
        // 124 logical pixels at 2x plus 3 sigma (108 physical pixels).
        final captures = created.where((size) => size.width == 600);
        expect(captures, contains(const Size(600, 356)));
        expect(captures, everyElement(const Size(600, 356)));
      }
    },
  );
}

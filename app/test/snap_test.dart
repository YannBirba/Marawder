import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marawder/ui/snap.dart';

void main() {
  testWidgets('a list comes to rest on a stop', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListView.builder(
          controller: page,
          physics: Snap(
            (p) => [for (var x = 0.0; x <= p.maxScrollExtent; x += 300) x],
          ),
          itemCount: 30,
          itemExtent: 300,
          itemBuilder: (_, i) => Text('$i'),
        ),
      ),
    );
    final list = find.byType(ListView);

    // Let go slowly: the nearest one.
    await tester.timedDrag(
      list,
      const Offset(0, -110),
      const Duration(seconds: 2),
    );
    await tester.pumpAndSettle();
    expect(page.offset, 0);

    // A small throw always leaves.
    await tester.fling(list, const Offset(0, -60), 1000);
    await tester.pumpAndSettle();
    expect(page.offset, 300);

    // A strong one goes past several.
    await tester.fling(list, const Offset(0, -200), 4000);
    await tester.pumpAndSettle();
    expect(page.offset, greaterThan(600));
    expect(page.offset % 300, 0);

    await tester.fling(list, const Offset(0, 400), 9000);
    await tester.pumpAndSettle();
    await tester.fling(list, const Offset(0, 400), 9000);
    await tester.pumpAndSettle();
    expect(page.offset, 0);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickmath_kids/widgets/top_snack_bar.dart';

void main() {
  Future<BuildContext> pumpHost(WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('App')),
        body: Builder(builder: (c) => (ctx = c, const SizedBox()).$2),
      ),
    ));
    return ctx;
  }

  testWidgets('shows below the app bar and times out', (tester) async {
    final ctx = await pumpHost(tester);
    showTopSnackBar(ctx, const SnackBar(content: Text('Hello'), duration: Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Hello')).dy,
        greaterThan(tester.getBottomLeft(find.byType(AppBar)).dy));

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsNothing);
  });

  testWidgets('swipe up dismisses; action runs and dismisses', (tester) async {
    final ctx = await pumpHost(tester);
    showTopSnackBar(ctx, const SnackBar(content: Text('Swipe me')));
    await tester.pumpAndSettle();
    await tester.fling(find.text('Swipe me'), const Offset(0, -300), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Swipe me'), findsNothing);

    var tapped = false;
    showTopSnackBar(ctx, SnackBar(
      content: const Text('With action'),
      action: SnackBarAction(label: 'Undo', onPressed: () => tapped = true),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
    expect(find.text('With action'), findsNothing);
  });

  testWidgets('a touch elsewhere dismisses, a touch on it does not',
      (tester) async {
    final ctx = await pumpHost(tester);
    showTopSnackBar(ctx, const SnackBar(content: Text('Touch test')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Touch test'));
    await tester.pumpAndSettle();
    expect(find.text('Touch test'), findsOneWidget);
    await tester.tapAt(const Offset(200, 500));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Touch test'), findsOneWidget); // slow exit still running
    await tester.pumpAndSettle();
    expect(find.text('Touch test'), findsNothing);
  });

  testWidgets('drawer covers the banner (it is part of the page)',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('App')),
        drawer: const Drawer(child: SizedBox.expand()),
        body: Builder(builder: (c) => (ctx = c, const SizedBox()).$2),
      ),
    ));
    showTopSnackBar(ctx, const SnackBar(content: Text('Under drawer')));
    await tester.pumpAndSettle();
    final scaffoldChildren = find.descendant(
        of: find.byType(Scaffold), matching: find.text('Under drawer'));
    expect(scaffoldChildren, findsOneWidget);
    // With the drawer open over the banner, a point on both hits the drawer.
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle(); // opened in code: no touch, banner stays
    expect(find.text('Under drawer'), findsOneWidget);
    final point = Offset(40, tester.getCenter(find.text('Under drawer')).dy);
    final targets = tester.hitTestOnBinding(point).path.map((e) => e.target);
    expect(targets, contains(tester.renderObject(find.byType(Drawer))));
    expect(targets,
        isNot(contains(tester.renderObject(find.text('Under drawer')))));
    await tester.pumpAndSettle();
  });

  testWidgets('a new banner replaces the current one', (tester) async {
    final ctx = await pumpHost(tester);
    showTopSnackBar(ctx, const SnackBar(content: Text('First')));
    await tester.pumpAndSettle();
    showTopSnackBar(ctx, const SnackBar(content: Text('Second')));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let its timer finish
    await tester.pumpAndSettle();
  });
}

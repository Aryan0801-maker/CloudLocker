import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digital_locker/shared/widgets/error_snackbar.dart';

void main() {
  testWidgets(
      'showTimedSnackBar dismisses a snackbar with an action on time',
      (WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: Text('home'));
          },
        ),
      ),
    );

    showTimedSnackBar(
      ctx,
      SnackBar(
        content: const Text('Watermarked file saved to Downloads'),
        duration: const Duration(seconds: 1),
        action: SnackBarAction(label: 'View', onPressed: () {}),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Watermarked file saved to Downloads'), findsOneWidget);

    // Step the clock forward: the framework's own auto-dismiss timer is
    // unreliable (it can stay pending forever), so dismissal is guaranteed
    // by the helper's backstop. Either way the bar must be gone quickly
    // and close itself must never raise.
    var visible = true;
    for (var i = 0; i < 15 && visible; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      visible = find.byType(SnackBar).evaluate().isNotEmpty;
    }
    expect(visible, isFalse);
    expect(find.text('Watermarked file saved to Downloads'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('showErrorSnackBar replaces the current bar and disappears',
      (WidgetTester tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            ctx = context;
            return const Scaffold(body: Text('home'));
          },
        ),
      ),
    );

    showTimedSnackBar(ctx, const SnackBar(content: Text('first')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    showErrorSnackBar(ctx, 'Download failed');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Download failed'), findsOneWidget);

    var visible = true;
    for (var i = 0; i < 40 && visible; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      visible = find.byType(SnackBar).evaluate().isNotEmpty;
    }
    expect(visible, isFalse);
    expect(tester.takeException(), isNull);
  });
}

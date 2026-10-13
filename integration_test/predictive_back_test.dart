import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:study_library/ui/design.dart';

/// Run alongside real adb touchscreen DOWN/MOVE/CANCEL/UP events. The test
/// deliberately does not synthesize Flutter drags for Android system Back.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Android native predictive progress, cancellation and commit', (
    tester,
  ) async {
    late ContainerRoute<void> route;
    await tester.pumpWidget(
      MaterialApp(
        theme: libraryTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(title: const Text('Native back origin')),
            body: Center(
              child: FilledButton(
                onPressed: () {
                  route = ContainerRoute<void>(
                    sourceBounds: const Rect.fromLTWH(24, 220, 300, 90),
                    builder: (context) => Scaffold(
                      backgroundColor: tint,
                      appBar: AppBar(
                        title: const Text('Native back destination'),
                      ),
                      body: const Center(child: Text('Return to the subject')),
                    ),
                  );
                  Navigator.push(context, route);
                },
                child: const Text('Open native Back test'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open native Back test'));
    await tester.pumpAndSettle();
    Future<void> until(bool Function() ready, String reason) async {
      for (var i = 0; i < 800 && !ready(); i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(ready(), isTrue, reason: reason);
    }

    debugPrint('NATIVE_BACK_READY');
    await until(
      () => route.popGestureInProgress,
      'Waiting for a real Android edge gesture.',
    );
    debugPrint('NATIVE_BACK_PROGRESS_PASSED');
    await until(
      () => !route.popGestureInProgress,
      'Waiting for native gesture cancellation.',
    );
    await tester.pumpAndSettle();
    expect(route.isCurrent, isTrue);
    expect(find.text('Native back destination'), findsOneWidget);
    debugPrint('NATIVE_BACK_CANCEL_PASSED');
    await until(
      () => !route.isCurrent,
      'Waiting for a committed native Android Back gesture.',
    );
    await tester.pumpAndSettle();
    expect(find.text('Native back destination'), findsNothing);
    expect(find.text('Native back origin'), findsOneWidget);
    expect(tester.takeException(), isNull);
    debugPrint('NATIVE_BACK_COMMIT_PASSED');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

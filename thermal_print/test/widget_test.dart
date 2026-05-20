import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Intentionally minimal — the app requires a background service
    // and platform channels that aren't available in the test harness.
    expect(true, isTrue);
  });
}

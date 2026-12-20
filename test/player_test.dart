import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tu_tien_player/main.dart';

void main() {
  testWidgets('Offline menu can launch sample via TV remote', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const channel = MethodChannel('tutien/player');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(PlayerApp(prefs));
    await tester.pumpAndSettle();
    expect(find.text('Thử tập 172'), findsOneWidget);
    await tester.tap(find.text('Thử tập 172'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'open');
    expect(calls.single.arguments['chapter'], 'tap-172');
    expect(calls.single.arguments['post'], 59);
  });
}

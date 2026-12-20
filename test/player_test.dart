import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tu_tien_player/main.dart';

void main() {
  testWidgets('Remote opens iframe then direct embed', (tester) async {
    final calls = <bool>[];
    const channel = MethodChannel('tutien/player');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'open');
      calls.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const PlayerApp());
    await tester.pumpAndSettle();
    expect(find.text('Phát riêng iframe · HHPanda'), findsOneWidget);
    for (final key in [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.select,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(calls, [false, true]);
  });
}

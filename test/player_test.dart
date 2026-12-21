import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tu_tien_player/main.dart';

void main() {
  test('Website templates substitute only the path or query', () {
    expect(validSite('https://example.org/{slug}/{episode}'), isTrue);
    expect(validSite('https://{slug}.example.org/video'), isFalse);
    expect(validSite('javascript:foo'), isFalse);
    expect(validSite('https://name:pass@example.org'), isFalse);
    expect(
      siteUrl(
        'https://example.org/{slug}/{chapter}?n={episode}',
        'tien-nghich',
        'tap-172',
      ),
      'https://example.org/tien-nghich/tap-172?n=172',
    );
  });
  test(
    'Player changes update history without overwriting default source',
    () async {
      SharedPreferences.setMockInitialValues({sourceKey: '1:tiktik'});
      final prefs = await SharedPreferences.getInstance();
      for (final sv in [1, 2]) {
        await playerRequest(
          MethodCall('remember', {'post': 59, 'chapter': 'tap-171', 'sv': sv}),
          prefs,
        );
      }
      expect(prefs.getStringList('recent')!.single, contains('"sv":2'));
      expect(prefs.getString(sourceKey), '1:tiktik');
    },
  );
  test(
    'Groups duplicate chapters and falls back only for missing episodes',
    () {
      final rows = [
        {'chapter': 'tap-10', 'sv': 1},
        {'chapter': 'tap-2', 'sv': 1},
        {'chapter': 'tap-10', 'sv': 2},
      ];
      expect(uniqueEpisodes(rows, 2), [rows[1], rows[2]]);
      expect(uniqueEpisodes(rows, 1), [rows[1], rows[0]]);
    },
  );
  testWidgets('Settings and history are accessible without the API', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(PlayerApp(await SharedPreferences.getInstance()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('Máy chủ danh mục'), findsOneWidget);
    await tester.tap(find.text('Đã mở'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có phim'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Thử tập 172'), findsOneWidget);
  });
  test('Preferred server comes first without losing fallback episodes', () {
    final rows = [
      {'sv': 1},
      {'sv': 2},
      {'sv': 3},
    ];
    expect(prioritize(rows, 2), [rows[1], rows[0], rows[2]]);
  });

  testWidgets('Save, use and clear a default source', (tester) async {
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
    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('Nguồn: Chọn mỗi lần');
    await tap('SV2 · 1080P V2');
    expect(prefs.getString(sourceKey), '2:pro');
    await tap('Thử tập 172');
    expect(calls.single.arguments['sv'], 2);
    expect(calls.single.arguments['type'], 'pro');
    await tap('Nguồn: SV2 · 1080P V2');
    await tap('Chọn mỗi lần');
    expect(prefs.containsKey(sourceKey), isFalse);
  });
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

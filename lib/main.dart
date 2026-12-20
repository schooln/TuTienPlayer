import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const PlayerApp());

class PlayerApp extends StatelessWidget {
  const PlayerApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: const Color(0xff091724),
    ),
    home: Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'TU TIÊN   /   TV',
              style: TextStyle(color: Color(0xff72e6cc), letterSpacing: 5),
            ),
            const SizedBox(height: 20),
            const Text(
              'Tiên Nghịch',
              style: TextStyle(fontSize: 46, fontWeight: FontWeight.bold),
            ),
            const Text('Tập 172   •   1080p V1'),
            const SizedBox(height: 32),
            for (final direct in [false, true])
              Padding(
                padding: const EdgeInsets.all(6),
                child: SizedBox(
                  width: 310,
                  height: 50,
                  child: FilledButton(
                    autofocus: !direct,
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.focused)
                            ? const Color(0xff72e6cc)
                            : const Color(0xff253950),
                      ),
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.focused)
                            ? Colors.black
                            : Colors.white,
                      ),
                    ),
                    onPressed: () =>
                        const MethodChannel('tutien/player')
                            .invokeMethod<void>('open', direct),
                    child: Text(
                      direct
                          ? 'Phát trực tiếp · Streamfree'
                          : 'Phát riêng iframe · HHPanda',
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            const Text('↑ ↓  Chọn     •     OK  Mở     •     Back  Quay lại'),
          ],
        ),
      ),
    ),
  );
}

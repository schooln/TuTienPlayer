import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef RowData = Map<String, dynamic>;
const sources = {
  'tiktik': '1080P V1',
  'pro': '1080P V2',
  'vip4k': '4K V1',
  'vip4kv2': '4K V2',
};
const sourceKey = 'defaultSource';

List<RowData> prioritize(List<RowData> rows, int sv) => [
  ...rows.where((r) => r['sv'] == sv),
  ...rows.where((r) => r['sv'] != sv),
];
const mint = Color(0xff72e6cc);
const navy = Color(0xff091724);
const apiDefault = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8787',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PlayerApp(await SharedPreferences.getInstance()));
}

class PlayerApp extends StatelessWidget {
  final SharedPreferences prefs;
  const PlayerApp(this.prefs, {super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: navy,
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.focused)
                ? mint
                : const Color(0xff20374a),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.focused) ? navy : Colors.white,
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    ),
    home: Browser(prefs),
  );
}

Future<List<RowData>> request(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await client.getUrl(Uri.parse(url));
    req.followRedirects = false;
    final res = await req.close().timeout(const Duration(seconds: 18));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    final body = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 10));
    return (jsonDecode(body) as List).cast<RowData>();
  } finally {
    client.close(force: true);
  }
}

Future<void> play(RowData data) =>
    const MethodChannel('tutien/player').invokeMethod<void>('open', data);

class Browser extends StatefulWidget {
  final SharedPreferences prefs;
  final RowData? movie, episode;
  const Browser(this.prefs, {this.movie, this.episode, super.key});
  @override
  State<Browser> createState() => _BrowserState();
}

class _BrowserState extends State<Browser> {
  SharedPreferences get prefs => widget.prefs;
  String get server => prefs.getString('api') ?? apiDefault;
  String get slug => widget.movie?['slug'] ?? '';
  bool get home => widget.movie == null;
  RowData? get ep => widget.episode;
  String? get preferred => prefs.getString(sourceKey);
  int get preferredSv => int.tryParse(preferred?.split(':').first ?? '') ?? 1;
  String? get preferredType => preferred?.split(':').last;
  String get sourceLabel => preferred == null
      ? 'Chọn mỗi lần'
      : 'SV$preferredSv · ${sources[preferredType] ?? preferredType}';

  Future<void> chooseDefault() async {
    final options = <String, String>{'': 'Chọn mỗi lần'};
    for (final sv in [1, 2]) {
      for (final entry in sources.entries) {
        options['$sv:${entry.key}'] = 'SV$sv · ${entry.value}';
      }
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nguồn phát mặc định'),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in options.entries)
                button(
                  '${entry.key == (preferred ?? '') ? '✓ ' : ''}${entry.value}',
                  () => Navigator.pop(ctx, entry.key),
                  focus: entry.key == (preferred ?? ''),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice.isEmpty) {
      await prefs.remove(sourceKey);
    } else {
      await prefs.setString(sourceKey, choice);
    }
    if (!mounted) return;
    setState(() => page = 0);
    if (ep != null && choice.isNotEmpty) {
      try {
        if (ep!['sv'] == preferredSv) {
          await autoPlay(await data);
        } else {
          final episodes = await request('$server/movies/$slug');
          if (!mounted) return;
          final other = episodes.firstWhere(
            (e) => e['chapter'] == ep!['chapter'] && e['sv'] == preferredSv,
          );
          Navigator.pushReplacement(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  Browser(prefs, movie: widget.movie, episode: other),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Không mở được nguồn mặc định cho tập này.'),
            ),
          );
        }
      }
    }
  }

  Future<void> autoPlay(List<RowData> rows) async {
    if (!mounted ||
        preferred == null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    for (final row in rows) {
      if (row['type'] == preferredType) {
        await select(row);
        return;
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tập này thiếu nguồn mặc định. Hãy chọn nguồn khác.'),
      ),
    );
  }

  late Future<List<RowData>> data;
  String filter = '', section = 'Trang chủ';
  int page = 0;
  List<String> get favorites => prefs.getStringList('favorites') ?? [];
  List<RowData> get recent => (prefs.getStringList('recent') ?? [])
      .map((s) => jsonDecode(s) as RowData)
      .toList();

  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    final path = home
        ? ''
        : ep == null
        ? '/$slug'
        : '/$slug/${ep!["chapter"]}/${ep!["sv"]}';
    data = request('$server/movies$path');
    if (ep != null && preferred != null) {
      data.then<void>(autoPlay, onError: (Object _) {});
    }
    page = 0;
  }

  Future<void> edit(bool config) async {
    final initial = config ? server : filter;
    var value = initial;
    final answer = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(config ? 'Địa chỉ API Rust' : 'Tìm trong danh mục'),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          onChanged: (s) => value = s,
          onFieldSubmitted: (s) => Navigator.pop(ctx, s),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, value),
            child: const Text('Áp dụng'),
          ),
        ],
      ),
    );
    if (answer == null || !mounted) return;
    if (config) {
      final uri = Uri.tryParse(answer.trim());
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nhập địa chỉ dạng http://IP:8787')),
        );
        return;
      }
      await prefs.setString(
        'api',
        answer.trim().replaceFirst(RegExp(r'/+$'), ''),
      );
      if (mounted) setState(reload);
    } else {
      setState(() {
        filter = answer.trim();
        page = 0;
      });
    }
  }

  Future<void> select(RowData item) async {
    if (home && section == 'Đã mở' && preferred != null) {
      try {
        final movies = await data;
        final movie = movies.firstWhere(
          (m) => item['slug'] != null
              ? m['slug'] == item['slug']
              : m['title'] == item['movie'],
        );
        final episodes = await request('$server/movies/${movie["slug"]}');
        final episode = prioritize(
          episodes,
          preferredSv,
        ).firstWhere((e) => e['chapter'] == item['chapter']);
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => Browser(prefs, movie: movie, episode: episode),
          ),
        );
        if (mounted) setState(() {});
        return;
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không tải được nguồn mới. Mở lại nguồn đã lưu.'),
          ),
        );
      }
    }
    if (ep != null || (home && section == 'Đã mở')) {
      final entry = ep == null
          ? item
          : {
              ...item,
              'slug': slug,
              'movie': widget.movie!['title'],
              'label': ep!['title'],
            };
      try {
        await play(entry);
        final list = recent
          ..removeWhere(
            (r) =>
                r['post'] == entry['post'] && r['chapter'] == entry['chapter'],
          );
        await prefs.setStringList(
          'recent',
          [entry, ...list].take(30).map(jsonEncode).toList(),
        );
        if (mounted) setState(() {});
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không mở được tập phim')),
          );
        }
      }
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Browser(
          prefs,
          movie: widget.movie ?? item,
          episode: home ? null : item,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget button(String title, VoidCallback action, {bool focus = false}) =>
      FilledButton(autofocus: focus, onPressed: action, child: Text(title));
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (!home)
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(
                  child: Text(
                    home
                        ? 'TU TIÊN   /   TV'
                        : '${widget.movie!["title"]}${ep == null ? "" : "  ·  ${ep!["title"]}  /  SV ${ep!["sv"]}"}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: mint,
                    ),
                  ),
                ),
                button('Nguồn: $sourceLabel', chooseDefault),
                const SizedBox(width: 8),
                if (home) ...[
                  button(
                    filter.isEmpty ? 'Tìm phim' : 'Tìm lại',
                    () => edit(false),
                  ),
                  const SizedBox(width: 8),
                  button('API', () => edit(true)),
                ],
                if (!home && ep == null)
                  button(
                    favorites.contains(slug) ? '★ Đã thích' : '☆ Yêu thích',
                    () async {
                      final list = favorites;
                      if (!list.remove(slug)) list.add(slug);
                      await prefs.setStringList('favorites', list);
                      if (mounted) setState(() {});
                    },
                  ),
              ],
            ),
            if (home)
              Wrap(
                spacing: 8,
                children: [
                  for (final name in ['Trang chủ', 'Yêu thích', 'Đã mở'])
                    button(
                      '${name == section ? "• " : ""}$name',
                      () => setState(() {
                        section = name;
                        page = 0;
                        filter = '';
                      }),
                    ),
                ],
              ),
            const SizedBox(height: 10),
            Expanded(
              child: home && section == 'Đã mở'
                  ? grid(recent)
                  : FutureBuilder<List<RowData>>(
                      future: data,
                      builder: (context, s) {
                        if (s.hasError) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Không tải được dữ liệu từ $server'),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    button(
                                      'Thử lại',
                                      () => setState(reload),
                                      focus: true,
                                    ),
                                    if (home)
                                      button('Cấu hình API', () => edit(true)),
                                    if (home)
                                      button(
                                        'Thử tập 172',
                                        () => play({
                                          'post': 59,
                                          'chapter': 'tap-172',
                                          'sv': preferredSv,
                                          'type': preferredType ?? 'tiktik',
                                        }),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }
                        if (s.connectionState != ConnectionState.done) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final rows = s.requireData;
                        return grid(
                          !home && ep == null && preferred != null
                              ? prioritize(rows, preferredSv)
                              : rows,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
  Widget grid(List<RowData> all) {
    final posters = home && section != 'Đã mở';
    final items = all
        .where(
          (r) =>
              (section != 'Yêu thích' || favorites.contains(r['slug'])) &&
              '${r["movie"] ?? r["title"]}'.toLowerCase().contains(
                filter.toLowerCase(),
              ),
        )
        .toList();
    if (items.isEmpty) return const Center(child: Text('Không có kết quả'));
    final count = posters
        ? 5
        : ep == null && !home
        ? 15
        : 6;
    final columns = posters || (!home && ep == null) ? 5 : 3;
    final pages = (items.length / count).ceil();
    final current = page.clamp(0, pages - 1);
    final part = items.skip(current * count).take(count).toList();
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => GridView.builder(
              key: ValueKey('$section-$current-$filter'),
              itemCount: part.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: ((box.maxHeight + 10) / (count ~/ columns) - 10)
                    .clamp(48, 340),
              ),
              itemBuilder: (context, i) {
                final r = part[i];
                final title = r['movie'] != null
                    ? '${r["movie"]}\n${r["label"]} · ${r["title"]}'
                    : !home && ep == null
                    ? '${r["title"]} · SV ${r["sv"]}'
                    : r['title'] as String;
                return FilledButton(
                  autofocus: i == 0,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(6),
                  ),
                  onPressed: () => select(r),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (posters)
                        Expanded(
                          child: r['poster'] == null
                              ? const Icon(Icons.movie)
                              : Image.network(
                                  r['poster'],
                                  cacheWidth: 240,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  errorBuilder: (_, e, s) =>
                                      const Icon(Icons.movie),
                                ),
                        ),
                      Flexible(
                        flex: posters ? 0 : 1,
                        child: Text(
                          title,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (current > 0)
              button('‹ Trước', () => setState(() => page = current - 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('${items.length} mục   ·   ${current + 1} / $pages'),
            ),
            if (current + 1 < pages)
              button('Sau ›', () => setState(() => page = current + 1)),
          ],
        ),
      ],
    );
  }
}

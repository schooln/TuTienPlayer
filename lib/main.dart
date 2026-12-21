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
bool validSite(String url) {
  if (url.contains('\\') ||
      url.contains(RegExp(r'\s')) ||
      url.split('/').take(3).join('/').contains('{')) {
    return false;
  }
  url = siteUrl(url, 'film', 'tap-1');
  if (url.contains('{') || url.contains('}')) return false;
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      uri.host.contains('.') &&
      InternetAddress.tryParse(uri.host) == null;
}

String siteUrl(String template, String slug, String chapter) => template
    .replaceAll('{slug}', Uri.encodeComponent(slug))
    .replaceAll('{chapter}', Uri.encodeComponent(chapter))
    .replaceAll(
      '{episode}',
      Uri.encodeComponent(chapter.replaceFirst(RegExp('^tap-'), '')),
    );

List<RowData> prioritize(List<RowData> rows, int sv) => [
  ...rows.where((r) => r['sv'] == sv),
  ...rows.where((r) => r['sv'] != sv),
];
const mint = Color(0xff72e6cc);
const navy = Color(0xff071319);
const apiDefault = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8787',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  const MethodChannel('tutien/player')
      .setMethodCallHandler((call) => playerRequest(call, prefs));
  runApp(PlayerApp(prefs));
}

Future<void> remember(SharedPreferences prefs, RowData entry) async {
  final list = (prefs.getStringList('recent') ?? [])
      .map((s) => jsonDecode(s) as RowData)
      .where(
        (r) => r['post'] != entry['post'] || r['chapter'] != entry['chapter'],
      );
  await prefs.setStringList(
    'recent',
    [entry, ...list].take(30).map(jsonEncode).toList(),
  );
}

Future<dynamic> playerRequest(MethodCall call, SharedPreferences prefs) async {
  final item = Map<String, dynamic>.from(call.arguments as Map);
  if (call.method == 'remember') {
    await remember(prefs, item);
    return null;
  }
  final root = '${prefs.getString('api') ?? apiDefault}/movies';
  var slug = item['slug'];
  if (slug == null) {
    final movies = await request(root);
    slug = movies.firstWhere((m) => m['title'] == item['movie'])['slug'];
  }
  final episodes = await request('$root/$slug');
  final current = episodes.firstWhere((r) => r['chapter'] == item['chapter']);
  if (call.method == 'episodes') {
    return uniqueEpisodes(
      episodes,
      item['sv'],
    ).map((e) => {...e, 'slug': slug}).toList();
  }
  if (call.method == 'variants') {
    final alternatives = episodes.where(
      (e) => e['chapter'] == current['chapter'],
    );
    final groups = await Future.wait(
      alternatives.map((e) async {
        try {
          return await request('$root/$slug/${e["chapter"]}/${e["sv"]}');
        } catch (_) {
          return <RowData>[];
        }
      }),
    );
    return groups.expand((g) => g).toList();
  }
  throw MissingPluginException();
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
    setState(() => chosenServer = null);
    if (ep != null && choice.isNotEmpty) {
      try {
        if (ep!['sv'] == preferredSv) {
          if (!(prefs.getBool('confirmSource') ?? false)) {
            await autoPlay(await data);
          }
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
    if (ep != null &&
        preferred != null &&
        !(prefs.getBool('confirmSource') ?? false)) {
      final active = data;
      active.then<void>((rows) async {
        if (!mounted || active != data) return;
        final animation = ModalRoute.of(context)?.animation;
        if (animation != null && !animation.isCompleted) {
          while (mounted && animation.status == AnimationStatus.forward) {
            await WidgetsBinding.instance.endOfFrame;
          }
        }
        if (mounted && active == data) await autoPlay(rows);
      }, onError: (Object _) {});
    }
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
      });
    }
  }

  Future<void> select(RowData item) async {
    if (home && item['movie'] != null && preferred != null) {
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
    if (ep != null || (home && item['movie'] != null)) {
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
        await remember(prefs, entry);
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
  int? chosenServer;
  int? group;
  int featured = 0;
  static const tabs = {
    'Trang chủ': Icons.home_rounded,
    'Danh mục': Icons.grid_view_rounded,
    'Lịch chiếu': Icons.calendar_today,
    'Nguồn web': Icons.public,
    'Tìm phim': Icons.search,
    'Yêu thích': Icons.favorite_outline,
    'Đã mở': Icons.history,
    'Cài đặt': Icons.settings_outlined,
  };
  void go(String tab) {
    setState(() {
      section = tab;
      selected = null;
      listing = null;
      if (tab == 'Danh mục' || tab == 'Lịch chiếu') {
        categories = request('$server/categories');
      }
      filter = '';
      featured = 0;
    });
    if (tab == 'Tìm phim') edit(false);
  }

  Future<void> favorite(RowData film) async {
    final ids = favorites;
    if (!ids.remove(film['slug'])) ids.add(film['slug']);
    await prefs.setStringList('favorites', ids);
    if (ids.contains(film['slug'])) {
      await prefs.setString('favorite:${film["slug"]}', jsonEncode(film));
    } else {
      await prefs.remove('favorite:${film["slug"]}');
    }
    if (mounted) setState(() {});
  }

  Widget rail() => Container(
    width: 76,
    color: const Color(0xff08151a),
    child: Column(
      children: [
        const SizedBox(height: 12),
        const Icon(Icons.landscape_rounded, size: 34, color: mint),
        const Text(
          'TU TIÊN',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              for (final tab in tabs.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 3,
                  ),
                  child: TvTile(
                    onTap: () => go(tab.key),
                    selected: section == tab.key,
                    child: SizedBox(
                      height: 48,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            tab.value,
                            size: 21,
                            color: section == tab.key ? mint : Colors.white70,
                          ),
                          Text(
                            tab.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: section == tab.key ? mint : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  List<RowData> get links => (prefs.getStringList('sites') ?? [])
      .map((e) => jsonDecode(e) as RowData)
      .toList();
  Future<void> editSite([int? index]) async {
    final rows = links;
    String title = index == null ? '' : rows[index]['title'];
    String url = index == null ? 'https://' : rows[index]['url'];
    final form = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(index == null ? 'Thêm nguồn web' : 'Sửa nguồn web'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  decoration: const InputDecoration(labelText: 'Tên nguồn'),
                  onChanged: (s) => title = s.trim(),
                  validator: (s) => title.isEmpty ? 'Nhập tên nguồn' : null,
                ),
                TextFormField(
                  initialValue: url,
                  decoration: const InputDecoration(
                    labelText: 'URL trang phát HTTPS',
                  ),
                  onChanged: (s) => url = s.trim(),
                  validator: (s) => validSite(url)
                      ? null
                      : 'Cần URL HTTPS công khai, không chứa mật khẩu',
                ),
                const Text(
                  'Có thể dùng {slug}, {chapter} hoặc {episode} trong đường dẫn. Ví dụ: https://example.org/{slug}/{episode}',
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (index != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: const Text('Xóa'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, 'save');
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (result == null) return;
    final site = {'title': title, 'url': url};
    if (index == null) {
      rows.add(site);
    } else if (result == 'delete') {
      rows.removeAt(index);
    } else {
      rows[index] = site;
    }
    await prefs.setStringList('sites', rows.map(jsonEncode).toList());
    if (mounted) setState(() {});
  }

  Widget websites() {
    final sites = links;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        heading('Nguồn web'),
        const Text(
          'Lưu liên kết trang phát hoặc trình phát nhúng. Dùng con trỏ để thao tác trên trang.',
          style: TextStyle(color: Colors.white70),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: button('＋ Thêm nguồn', () => editSite(), focus: true),
        ),
        for (int i = 0; i < sites.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Expanded(
                  child: button(
                    sites[i]['url'].contains('{')
                        ? 'Mẫu  ·  ${sites[i]["title"]}'
                        : 'Mở  ·  ${sites[i]["title"]}',
                    () => sites[i]['url'].contains('{')
                        ? editSite(i)
                        : play({
                            'external': sites[i]['url'],
                            'movie': sites[i]['title'],
                          }),
                  ),
                ),
                const SizedBox(width: 10),
                button('Sửa', () => editSite(i)),
              ],
            ),
          ),
      ],
    );
  }

  Future<List<RowData>>? categories, listing;
  RowData? selected;
  int currentPage = 1;
  void showCategory(RowData? category, [int n = 1]) {
    setState(() {
      selected = category;
      currentPage = n;
      listing = category == null
          ? null
          : request('$server/categories/${category["id"]}/$n');
    });
  }

  Widget categoryView() {
    final schedule = section == 'Lịch chiếu';
    return FutureBuilder<List<RowData>>(
      future: listing ?? categories,
      builder: (_, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return Center(
            child: Wrap(
              spacing: 12,
              children: [
                button(
                  'Tải lại',
                  () => selected == null
                      ? go(section)
                      : showCategory(selected, currentPage),
                  focus: true,
                ),
                if (selected != null)
                  button('Danh mục', () => showCategory(null)),
              ],
            ),
          );
        }
        final rows = s.requireData;
        if (selected != null) {
          final pages = rows.firstOrNull?['pages'] as int? ?? 1;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    button('‹  $section', () => showCategory(null)),
                    const Spacer(),
                    if (currentPage > 1)
                      button(
                        'Trước',
                        () => showCategory(selected, currentPage - 1),
                      ),
                    Text('   $currentPage / $pages   '),
                    if (currentPage < pages)
                      button(
                        'Sau',
                        () => showCategory(selected, currentPage + 1),
                      ),
                  ],
                ),
              ),
              Expanded(child: library(rows)),
            ],
          );
        }
        final choices = rows.where((r) => r['schedule'] == schedule).toList();
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            heading(section),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in choices)
                  SizedBox(
                    width: 165,
                    height: 58,
                    child: TvTile(
                      autofocus: c == choices.first,
                      onTap: () => showCategory(c),
                      child: Center(child: Text(c['title'])),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget settings() => ListView(
    padding: const EdgeInsets.all(32),
    children: [
      heading('Cài đặt'),
      const SizedBox(height: 22),
      const Text('Phát video', style: TextStyle(color: mint)),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: button('Nguồn: $sourceLabel', chooseDefault, focus: true),
      ),
      const SizedBox(height: 10),
      const Text(
        'Nếu player từ chối phát, bật xác nhận để chọn lại nguồn.',
        style: TextStyle(color: Colors.white70),
      ),
      SwitchListTile(
        title: const Text('Xác nhận nguồn trước khi mở'),
        value: prefs.getBool('confirmSource') ?? false,
        onChanged: (value) async {
          await prefs.setBool('confirmSource', value);
          if (mounted) setState(() {});
        },
      ),
      const SizedBox(height: 18),
      const Text('Máy chủ danh mục', style: TextStyle(color: mint)),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: button(server, () => edit(true)),
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: button('Cập nhật danh mục', () {
          setState(reload);
          go('Trang chủ');
        }),
      ),
    ],
  );

  Widget heading(String text) => Text(
    text,
    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22),
  );
  Widget errorView() => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, color: mint, size: 38),
          heading('Không tải được danh mục'),
          Text(server, style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              button('Thử lại', () => setState(reload), focus: true),
              if (home) ...[
                button('Cấu hình API', () => edit(true)),
                button(
                  'Thử tập 172',
                  () => play({
                    'post': 59,
                    'slug': 'tien-nghich',
                    'movie': 'Tiên Nghịch',
                    'label': 'Tập 172',
                    'title': sources[preferredType ?? 'tiktik'],
                    'chapter': 'tap-172',
                    'sv': preferredSv,
                    'type': preferredType ?? 'tiktik',
                  }),
                ),
              ],
              button('Nguồn: $sourceLabel', chooseDefault),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !home || section == 'Trang chủ',
    onPopInvokedWithResult: (popped, _) {
      if (!popped && home) {
        if (selected != null) {
          showCategory(null);
        } else {
          go('Trang chủ');
        }
      }
    },
    child: Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (home) rail(),
            Expanded(
              child: FutureBuilder<List<RowData>>(
                future: data,
                builder: (context, s) {
                  if (home && section == 'Cài đặt') return settings();
                  if (home && section == 'Nguồn web') return websites();
                  if (home &&
                      (section == 'Danh mục' || section == 'Lịch chiếu')) {
                    return categoryView();
                  }
                  if (home && section == 'Đã mở') return library(s.data ?? []);
                  if (s.hasError) return errorView();
                  if (s.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(color: mint),
                    );
                  }
                  final rows = s.requireData;
                  if (home) {
                    return section == 'Trang chủ' ? front(rows) : library(rows);
                  }
                  return ep == null ? details(rows) : variants(rows);
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget artwork(RowData film, {bool hero = false}) {
    final url = film['poster'];
    const placeholder = ColoredBox(
      color: Color(0xff153039),
      child: Center(child: Icon(Icons.landscape, size: 40, color: mint)),
    );
    if (url == null) return placeholder;
    return Image.network(
      url,
      fit: BoxFit.cover,
      alignment: hero ? const Alignment(0, -.62) : Alignment.topCenter,
      cacheWidth: hero ? 360 : 220,
      errorBuilder: (_, e, s) => placeholder,
    );
  }

  Widget banner(
    RowData film,
    double height, {
    List<RowData>? episodes,
    RowData? info,
  }) {
    final genres = (info?['genres'] as List? ?? []).join('   •   ');
    final last = recent
        .where((r) => r['slug'] == film['slug'] || r['movie'] == film['title'])
        .firstOrNull;
    final resume = episodes
        ?.where((e) => e['chapter'] == last?['chapter'])
        .firstOrNull;
    final liked = favorites.contains(film['slug']);
    final title = film['title'] as String;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: .64,
              heightFactor: 1,
              child: artwork(film, hero: true),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [navy, navy, Color(0x90051016), Colors.transparent],
                stops: [0, .36, .59, .91],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, navy],
                stops: [.6, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 0, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: .65,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episodes == null
                          ? '◆   PHIM NỔI BẬT'
                          : '◆   ${episodes.length} TẬP',
                      style: const TextStyle(
                        color: mint,
                        letterSpacing: 2,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: height > 220 ? 36 : 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.8,
                      ),
                    ),
                    Text(
                      [
                        if (genres.isNotEmpty)
                          genres
                        else if (film['original'] != null)
                          film['original'],
                        if (film['latest'] != null) film['latest'],
                      ].join('   •   '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xffffd399),
                        fontSize: 13,
                      ),
                    ),
                    if (height >= 205 && info?['synopsis'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          info!['synopsis'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Flexible(
                          child: FilledButton.icon(
                            autofocus: true,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(
                              episodes == null
                                  ? last == null
                                        ? 'Chọn tập'
                                        : 'Mở lại ${last["label"]}'
                                  : resume == null
                                  ? 'Xem ${episodes.first["title"]}'
                                  : 'Xem lại ${resume["title"]}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () => select(
                              episodes == null
                                  ? last ?? film
                                  : resume ?? episodes.first,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        button(
                          liked ? '♥  Đã thích' : '＋ Yêu thích',
                          () => favorite(film),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget card(RowData movie, {bool focus = false, VoidCallback? highlight}) {
    final history = movie['movie'] != null;
    return TvTile(
      autofocus: focus,
      onFocus: highlight,
      onTap: () => select(movie),
      child: Stack(
        fit: StackFit.expand,
        children: [
          artwork(movie),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xf9000a10)],
                stops: [.45, 1],
              ),
            ),
          ),
          if (favorites.contains(movie['slug']))
            const Positioned(
              right: 6,
              top: 6,
              child: Icon(Icons.favorite, color: mint, size: 18),
            ),
          Positioned(
            left: 8,
            right: 6,
            bottom: 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movie['movie'] ?? movie['title'],
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (history)
                  Text(
                    movie['label'] ?? '',
                    style: const TextStyle(color: mint, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget shelf(
    List<RowData> films,
    String label,
    double height, {
    bool feature = false,
  }) => SizedBox(
    height: height,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 24),
          child: Text(
            label,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 7),
            itemCount: films.length,
            itemExtent: ((height - 35) * .7).clamp(100, 185),
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: card(
                films[i],
                highlight: feature ? () => setState(() => featured = i) : null,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  List<RowData> history(List<RowData> movies) => [
    for (final entry in recent)
      {
        ...entry,
        'poster': movies
            .where((m) => m['title'] == entry['movie'])
            .firstOrNull?['poster'],
      },
  ];

  Widget front(List<RowData> movies) {
    if (movies.isEmpty) return errorView();
    final past = history(movies);
    return LayoutBuilder(
      builder: (_, box) {
        final h = box.maxHeight;
        final hero = (h * .54).clamp(160.0, 390.0);
        final strip = (h - hero).clamp(155.0, 330.0);
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            banner(movies[featured.clamp(0, movies.length - 1)], hero),
            shelf(movies, 'Khám phá', strip, feature: true),
            if (past.isNotEmpty) shelf(past, 'Mở gần đây', strip),
          ],
        );
      },
    );
  }

  Widget library(List<RowData> movies) {
    if (section == 'Yêu thích') {
      final saved = {for (final m in movies) m['slug']: m};
      for (final id in favorites) {
        final cached = prefs.getString('favorite:$id');
        if (cached != null) {
          saved.putIfAbsent(id, () => jsonDecode(cached) as RowData);
        }
      }
      movies = saved.values.toList();
    }
    final rows = section == 'Đã mở'
        ? history(movies)
        : movies
              .where(
                (m) => section == 'Yêu thích'
                    ? favorites.contains(m['slug'])
                    : m['title'].toString().toLowerCase().contains(
                        filter.toLowerCase(),
                      ),
              )
              .toList();
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: heading(selected?['title'] ?? section)),
              if (section == 'Tìm phim')
                button(
                  filter.isEmpty ? 'Nhập tên phim' : filter,
                  () => edit(false),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('Chưa có phim'))
                : GridView.builder(
                    key: ValueKey('$section-$filter'),
                    itemCount: rows.length,
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 175,
                          childAspectRatio: .7,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 12,
                        ),
                    itemBuilder: (_, i) => card(rows[i], focus: i == 0),
                  ),
          ),
        ],
      ),
    );
  }

  Widget details(List<RowData> rows) {
    if (rows.isEmpty) return errorView();
    final servers = rows.map((e) => e['sv'] as int).toSet();
    final sv = servers.contains(chosenServer ?? preferredSv)
        ? chosenServer ?? preferredSv
        : servers.first;
    final chapters = uniqueEpisodes(rows, sv);
    final seen = recent
        .where((r) => r['post'] == rows.first['post'])
        .map((r) => r['chapter'])
        .toSet();
    final groups = (chapters.length / 50).ceil();
    final active = (group ?? groups - 1).clamp(0, groups - 1);
    final visible = chapters
        .skip(active * 50)
        .take(50)
        .toList()
        .reversed
        .toList();
    return LayoutBuilder(
      builder: (_, box) => ListView(
        children: [
          banner(
            widget.movie!,
            (box.maxHeight * .44).clamp(165.0, 300.0),
            episodes: chapters.reversed.toList(),
            info: rows.first,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 6),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final id in servers)
                  button(
                    '${id == sv ? "✓ " : ""}SV$id',
                    () => setState(() => chosenServer = id),
                  ),
                button('Nguồn: $sourceLabel', chooseDefault),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Wrap(
              spacing: 6,
              children: [
                for (int i = groups - 1; i >= 0; i--)
                  button(
                    '${i == active ? "◆ " : ""}${i * 50 + 1}–${((i + 1) * 50).clamp(1, chapters.length)}',
                    () => setState(() => group = i),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              itemCount: visible.length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 145,
                mainAxisExtent: 50,
                crossAxisSpacing: 9,
                mainAxisSpacing: 9,
              ),
              itemBuilder: (_, i) {
                final row = visible[i];
                return TvTile(
                  onTap: () => select(row),
                  selected: seen.contains(row['chapter']),
                  child: Center(
                    child: Text(
                      '${seen.contains(row['chapter']) ? "✓ " : ""}${row["title"]}${row["sv"] == sv ? "" : " · SV${row["sv"]}"}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget variants(List<RowData> rows) => ListView(
    padding: const EdgeInsets.all(32),
    children: [
      heading(widget.movie!['title']),
      Text(
        '${ep!["title"]}    •    SV${ep!["sv"]}',
        style: const TextStyle(color: mint),
      ),
      const SizedBox(height: 22),
      const Text('Chọn phiên bản phát'),
      const SizedBox(height: 12),
      Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final r in rows)
            SizedBox(
              width: 165,
              height: 85,
              child: TvTile(
                autofocus: r == rows.first,
                onTap: () => select(r),
                selected: r['type'] == preferredType,
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.play_arrow_rounded, color: mint),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          r["title"],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          for (final site in links.where((s) => s['url'].contains('{')))
            SizedBox(
              width: 165,
              height: 85,
              child: TvTile(
                onTap: () => play({
                  'external': siteUrl(site['url'], slug, ep!['chapter']),
                  'movie': widget.movie!['title'],
                  'label': ep!['title'],
                }),
                child: Center(
                  child: Text(
                    site['title'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 24),
      Align(
        alignment: Alignment.centerLeft,
        child: button('Nguồn: $sourceLabel', chooseDefault),
      ),
    ],
  );
}

List<RowData> uniqueEpisodes(List<RowData> rows, int sv) {
  final byChapter = <String, RowData>{};
  for (final row in prioritize(rows, sv)) {
    byChapter.putIfAbsent(row['chapter'], () => row);
  }
  final ordered = byChapter.values.toList().reversed.toList();
  int? number(RowData r) =>
      int.tryParse(r['chapter'].toString().replaceFirst('tap-', ''));
  if (ordered.every((r) => number(r) != null)) {
    ordered.sort((a, b) => number(a)!.compareTo(number(b)!));
  }
  return ordered;
}

class TvTile extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onFocus;
  final bool selected, autofocus;
  const TvTile({
    super.key,
    required this.child,
    required this.onTap,
    this.onFocus,
    this.selected = false,
    this.autofocus = false,
  });
  @override
  State<TvTile> createState() => _TvTileState();
}

class _TvTileState extends State<TvTile> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: focused ? 1.035 : 1,
    duration: const Duration(milliseconds: 110),
    child: Material(
      color: widget.selected
          ? const Color(0xff14433f)
          : const Color(0xff11242d),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: widget.autofocus,
        onTap: widget.onTap,
        onFocusChange: (value) {
          setState(() => focused = value);
          if (value) {
            widget.onFocus?.call();
            Scrollable.ensureVisible(
              context,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              duration: const Duration(milliseconds: 130),
            );
          }
        },
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              width: focused ? 3 : 1,
              color: focused
                  ? mint
                  : widget.selected
                  ? const Color(0xff3b8474)
                  : Colors.white10,
            ),
          ),
          child: widget.child,
        ),
      ),
    ),
  );
}

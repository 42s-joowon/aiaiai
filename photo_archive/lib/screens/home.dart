import 'package:flutter/material.dart';

import '../db.dart';
import '../indexer.dart';
import '../ui/actions.dart';
import '../ui/common.dart';
import 'captures.dart';
import 'no_location.dart';
import 'search.dart';
import 'year.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 앱으로 돌아올 때마다 새로 찍은 사진을 정리
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Indexer.I.run();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('사진첩', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: '검색',
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: '연도별'), Tab(text: '캡처'), Tab(text: '위치 없음')]),
        ),
        body: const Column(children: [
          _IndexBanner(),
          Expanded(child: TabBarView(children: [YearTab(), CapturesTab(), NoLocationTab()])),
        ]),
      ),
    );
  }
}

class _IndexBanner extends StatelessWidget {
  const _IndexBanner();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: Indexer.I.status,
        builder: (context, status, _) {
          if (status == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(status, style: const TextStyle(fontSize: 12, color: kMuted)),
              const SizedBox(height: 6),
              ValueListenableBuilder<double?>(
                valueListenable: Indexer.I.progress,
                builder: (context, p, _) => LinearProgressIndicator(value: p, minHeight: 3),
              ),
            ]),
          );
        },
      );
}

class YearTab extends StatefulWidget {
  const YearTab({super.key});

  @override
  State<YearTab> createState() => _YearTabState();
}

class _YearTabState extends State<YearTab> with AutoReload<YearTab> {
  List<Group> _years = [];
  List<MediaItem> _frequent = [];
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final y = await AppDb.I.years();
    final f = await AppDb.I.frequent(12);
    if (!mounted) return;
    setState(() {
      _years = y;
      _frequent = f;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      if (_frequent.isNotEmpty) ...[
        const SectionTitle('자주 찾는 사진'),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _frequent.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final it = _frequent[i];
              return GestureDetector(
                onTap: () => openViewer(context, _frequent, i),
                child: SizedBox(
                    width: 92, child: MediaThumb(it.id, radius: 12, isVideo: it.isVideo, duration: it.duration)),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
      const SectionTitle('연도'),
      if (_loaded && _years.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Text('사진을 정리하는 중이에요. 잠시만 기다려 주세요.', textAlign: TextAlign.center, style: TextStyle(color: kMuted)),
        ),
      for (final g in _years)
        Card(
          elevation: 0,
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            contentPadding: const EdgeInsets.all(10),
            leading: SizedBox(width: 60, height: 60, child: g.coverId == null ? null : MediaThumb(g.coverId!, radius: 10)),
            title: Text(g.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            subtitle: Text('${fmtCount(g.count)}장'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => YearScreen(year: int.parse(g.name)))),
          ),
        ),
    ]);
  }
}

import 'package:flutter/material.dart';

import '../db.dart';
import '../ui/common.dart';
import '../ui/media_browser.dart';
import 'no_location.dart';

/// 연도 → 지역 폴더
class YearScreen extends StatefulWidget {
  const YearScreen({super.key, required this.year});
  final int year;

  @override
  State<YearScreen> createState() => _YearScreenState();
}

class _YearScreenState extends State<YearScreen> with AutoReload<YearScreen> {
  List<Group> _regions = [];
  int _unknown = 0;

  @override
  Future<void> reload() async {
    final r = await AppDb.I.regions(widget.year);
    final u = await AppDb.I.unknownCount(year: widget.year);
    if (!mounted) return;
    setState(() {
      _regions = r;
      _unknown = u;
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = _regions.length + (_unknown > 0 ? 1 : 0);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.year}', style: const TextStyle(fontWeight: FontWeight.w800))),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, mainAxisSpacing: 18, crossAxisSpacing: 14, childAspectRatio: 0.82),
        itemCount: count,
        itemBuilder: (context, i) {
          if (i == _regions.length) {
            return FolderTile(
              name: '위치 없음 · 지정하기',
              count: _unknown,
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => NoLocationScreen(year: widget.year))),
            );
          }
          final g = _regions[i];
          return FolderTile(
            name: g.name,
            count: g.count,
            coverId: g.coverId,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => RegionScreen(year: widget.year, region: g.name))),
          );
        },
      ),
    );
  }
}

/// 지역 → 내 레이블로 나눠 보기
class RegionScreen extends StatefulWidget {
  const RegionScreen({super.key, required this.year, required this.region});
  final int year;
  final String region;

  @override
  State<RegionScreen> createState() => _RegionScreenState();
}

class _RegionScreenState extends State<RegionScreen> with AutoReload<RegionScreen> {
  List<PhotoLabel> _labels = [];
  int? _labelId;

  @override
  Future<void> reload() async {
    final l = await AppDb.I.labelsIn(widget.year, widget.region);
    if (!mounted) return;
    setState(() {
      _labels = l;
      if (_labelId != null && !l.any((x) => x.id == _labelId)) _labelId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final header = _labels.isEmpty
        ? const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Text('사진을 길게 눌러 고른 뒤 레이블을 붙여보세요. 예: 성심당 본점, 단골 카페',
                style: TextStyle(fontSize: 13, color: kMuted)),
          )
        : SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                ChoiceChip(
                  label: const Text('전체'),
                  selected: _labelId == null,
                  onSelected: (_) => setState(() => _labelId = null),
                ),
                for (final l in _labels)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text('${l.name} ${l.count}'),
                      selected: _labelId == l.id,
                      onSelected: (_) => setState(() => _labelId = l.id),
                    ),
                  ),
              ],
            ),
          );

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('${widget.year}', style: const TextStyle(fontSize: 12, color: kMuted)),
          Text(widget.region, style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      ),
      body: MediaBrowser(
        reloadKey: _labelId,
        header: header,
        loader: () => AppDb.I.media(year: widget.year, region: widget.region, labelId: _labelId),
      ),
    );
  }
}

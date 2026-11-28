// 사진 격자 + 길게 눌러 여러 장 선택 + 하단 작업 바
import 'package:flutter/material.dart';

import '../db.dart';
import 'actions.dart';
import 'common.dart';

enum MediaAction { label, memo, region, category, delete }

class MediaBrowser extends StatefulWidget {
  const MediaBrowser({
    super.key,
    required this.loader,
    this.groupByDate = false,
    this.actions = const [MediaAction.label, MediaAction.memo, MediaAction.delete],
    this.header,
    this.emptyText = '사진이 없어요',
    this.reloadKey,
  });

  final Future<List<MediaItem>> Function() loader;
  final bool groupByDate;
  final List<MediaAction> actions;
  final Widget? header;
  final String emptyText;
  final Object? reloadKey; // 필터·검색어가 바뀌면 다시 불러오기

  @override
  State<MediaBrowser> createState() => _MediaBrowserState();
}

class _MediaBrowserState extends State<MediaBrowser> with AutoReload<MediaBrowser> {
  List<MediaItem> _items = [];
  bool _loaded = false;
  final Set<String> _sel = {};

  @override
  Future<void> reload() async {
    final items = await widget.loader();
    if (!mounted) return;
    final ids = items.map((e) => e.id).toSet();
    setState(() {
      _items = items;
      _loaded = true;
      _sel.removeWhere((id) => !ids.contains(id));
    });
  }

  @override
  void didUpdateWidget(covariant MediaBrowser old) {
    super.didUpdateWidget(old);
    if (old.reloadKey != widget.reloadKey) {
      _sel.clear();
      reload();
    }
  }

  void _toggle(String id) => setState(() => _sel.contains(id) ? _sel.remove(id) : _sel.add(id));

  List<({DateTime day, List<MediaItem> items})> _days() {
    final out = <({DateTime day, List<MediaItem> items})>[];
    for (final it in _items) {
      final d = DateTime(it.date.year, it.date.month, it.date.day);
      if (out.isEmpty || out.last.day != d) out.add((day: d, items: <MediaItem>[]));
      out.last.items.add(it);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final slivers = <Widget>[
      if (widget.header != null) SliverToBoxAdapter(child: widget.header),
    ];
    if (_loaded && _items.isEmpty) {
      slivers.add(SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(widget.emptyText, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
          ),
        ),
      ));
    } else if (widget.groupByDate) {
      for (final g in _days()) {
        slivers.add(SliverToBoxAdapter(child: _dayHeader(g.day, g.items)));
        slivers.add(_grid(g.items));
      }
    } else {
      slivers.add(_grid(_items));
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 24)));

    return Column(children: [
      Expanded(child: CustomScrollView(slivers: slivers)),
      if (_sel.isNotEmpty) _bar(),
    ]);
  }

  Widget _dayHeader(DateTime day, List<MediaItem> items) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 6),
        child: Row(children: [
          Text(fmtDate(day), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Text('${items.length}장', style: const TextStyle(fontSize: 12, color: kMuted)),
          const Spacer(),
          TextButton(
            onPressed: () => setState(() => _sel.addAll(items.map((e) => e.id))),
            child: const Text('이 날 모두 선택'),
          ),
        ]),
      );

  Widget _grid(List<MediaItem> list) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2),
          delegate: SliverChildBuilderDelegate((context, i) => _tile(list[i]), childCount: list.length),
        ),
      );

  Widget _tile(MediaItem it) {
    final selected = _sel.contains(it.id);
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => _sel.isNotEmpty ? _toggle(it.id) : openViewer(context, _items, _items.indexOf(it)),
      onLongPress: () => _toggle(it.id),
      child: Stack(fit: StackFit.expand, children: [
        MediaThumb(it.id, isVideo: it.isVideo, duration: it.duration),
        if (selected) const ColoredBox(color: Color(0x55000000)),
        if (_sel.isNotEmpty)
          Positioned(
            top: 6,
            right: 6,
            child: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected ? scheme.primary : Colors.white, size: 22),
          ),
      ]),
    );
  }

  Widget _bar() {
    return Material(
      elevation: 8,
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
          child: Row(children: [
            IconButton(tooltip: '선택 해제', icon: const Icon(Icons.close), onPressed: () => setState(_sel.clear)),
            Text('${_sel.length}장', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            for (final a in widget.actions) _actionButton(a),
          ]),
        ),
      ),
    );
  }

  Widget _actionButton(MediaAction a) {
    final (icon, label) = switch (a) {
      MediaAction.label => (Icons.sell_outlined, '레이블'),
      MediaAction.memo => (Icons.edit_note, '메모'),
      MediaAction.region => (Icons.place_outlined, '위치'),
      MediaAction.category => (Icons.folder_outlined, '분류'),
      MediaAction.delete => (Icons.delete_outline, '삭제'),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => _run(a),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 22),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11)),
        ]),
      ),
    );
  }

  Future<void> _run(MediaAction a) async {
    final items = _items.where((e) => _sel.contains(e.id)).toList();
    var done = false;
    switch (a) {
      case MediaAction.label:
        done = await showLabelSheet(context, items);
      case MediaAction.memo:
        done = await showMemoSheet(context, items) != null;
      case MediaAction.region:
        done = await showRegionSheet(context, items);
      case MediaAction.category:
        done = await showCategorySheet(context, items);
      case MediaAction.delete:
        done = await deleteItems(context, items);
    }
    if (done && mounted) setState(_sel.clear);
  }
}

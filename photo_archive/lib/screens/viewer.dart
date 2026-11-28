import 'package:flutter/material.dart';

import '../db.dart';
import '../ui/actions.dart';
import '../ui/common.dart';

/// 사진 크게 보기 + 지역 · 레이블 · 메모. 열 때마다 '자주 찾는 사진' 횟수가 올라가요.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.items, required this.index});
  final List<MediaItem> items;
  final int index;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  late final PageController _pc = PageController(initialPage: widget.index);
  late int _idx = widget.index;
  List<PhotoLabel> _labels = [];
  final Map<String, String?> _memo = {};

  MediaItem get _item => widget.items[_idx];

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final id = _item.id;
    await AppDb.I.markOpened(id);
    final labels = await AppDb.I.labelsOf(id);
    if (mounted && id == _item.id) setState(() => _labels = labels);
  }

  @override
  void dispose() {
    _pc.dispose();
    Future.microtask(AppDb.I.notify); // 목록 화면의 '자주 찾는 사진' 갱신
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final it = _item;
    final memo = _memo.containsKey(it.id) ? _memo[it.id] : it.memo;
    final place = it.isShot ? (it.shotCat ?? '캡처') : (it.region ?? '위치 없음');

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(fmtDate(it.date), style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: '레이블',
            icon: const Icon(Icons.sell_outlined),
            onPressed: () async {
              if (await showLabelSheet(context, [it])) _open();
            },
          ),
          IconButton(
            tooltip: '메모',
            icon: const Icon(Icons.edit_note),
            onPressed: () async {
              final m = await showMemoSheet(context, [it], initial: memo ?? '');
              if (m != null && mounted) setState(() => _memo[it.id] = m.isEmpty ? null : m);
            },
          ),
          IconButton(
            tooltip: '삭제',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final deleted = await deleteItems(context, [it]);
              if (deleted && mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: PageView.builder(
            controller: _pc,
            itemCount: widget.items.length,
            onPageChanged: (i) {
              setState(() {
                _idx = i;
                _labels = [];
              });
              _open();
            },
            itemBuilder: (context, i) {
              final x = widget.items[i];
              return InteractiveViewer(
                child: Center(
                  child: MediaThumb(x.id, size: 1600, fit: BoxFit.contain, isVideo: x.isVideo, duration: x.duration),
                ),
              );
            },
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          decoration: const BoxDecoration(
            color: kGround,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                const Icon(Icons.place_outlined, size: 18, color: kInk),
                const SizedBox(width: 6),
                Text(place, style: const TextStyle(fontWeight: FontWeight.w700, color: kInk)),
              ]),
              if (_labels.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final l in _labels)
                    InputChip(
                      label: Text(l.name),
                      onDeleted: () async {
                        await AppDb.I.detach(it.id, l.id);
                        _open();
                      },
                    ),
                ]),
              ],
              if (memo != null) ...[
                const SizedBox(height: 10),
                Text(memo, style: const TextStyle(color: kInk, height: 1.5)),
              ],
              if (it.isVideo) ...[
                const SizedBox(height: 8),
                const Text('동영상 재생은 다음 버전에서 지원해요', style: TextStyle(fontSize: 12, color: kMuted)),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

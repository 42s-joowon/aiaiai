import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../db.dart';

/// DB가 바뀌면 화면을 자동으로 새로고침하는 믹스인
mixin AutoReload<T extends StatefulWidget> on State<T> {
  Future<void> reload();

  @override
  void initState() {
    super.initState();
    AppDb.I.changes.addListener(_onChange);
    reload();
  }

  void _onChange() {
    if (mounted) reload();
  }

  @override
  void dispose() {
    AppDb.I.changes.removeListener(_onChange);
    super.dispose();
  }
}

String fmtDate(DateTime d) => '${d.year}년 ${d.month}월 ${d.day}일';

String fmtDur(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

String fmtCount(int n) =>
    n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

const kInk = Color(0xFF1A1A1A);
const kMuted = Color(0xFF5E5E5E);
const kGround = Color(0xFFF6F5F2);

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

/// 사진·영상 썸네일. 원본은 읽기만 해요.
class MediaThumb extends StatelessWidget {
  const MediaThumb(this.id,
      {super.key, this.size = 250, this.fit = BoxFit.cover, this.isVideo = false, this.duration = 0, this.radius = 0});

  final String id;
  final int size;
  final BoxFit fit;
  final bool isVideo;
  final int duration;
  final double radius;

  static final Map<String, Future<Uint8List?>> _cache = {};

  static Future<Uint8List?> _load(String id, int size) {
    if (_cache.length > 600) _cache.clear();
    return _cache.putIfAbsent('$id@$size', () async {
      final e = await AssetEntity.fromId(id);
      return e?.thumbnailDataWithSize(ThumbnailSize(size, size));
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget child = FutureBuilder<Uint8List?>(
      future: _load(id, size),
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) return const ColoredBox(color: Color(0xFFE6E3DC));
        return Image.memory(bytes, fit: fit, gaplessPlayback: true);
      },
    );
    if (isVideo) {
      child = Stack(fit: StackFit.expand, children: [
        child,
        Positioned(
          right: 4,
          bottom: 4,
          child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Text(fmtDur(duration), style: const TextStyle(color: Colors.white, fontSize: 11)),
            ),
          ),
        ),
      ]);
    }
    if (radius > 0) child = ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
    return child;
  }
}

/// 표지 사진 + 이름 + 장수로 된 폴더 타일
class FolderTile extends StatelessWidget {
  const FolderTile({super.key, required this.name, required this.count, this.coverId, required this.onTap});
  final String name;
  final int count;
  final String? coverId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: coverId == null
                ? Container(
                    decoration: BoxDecoration(color: const Color(0xFFE6E3DC), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.photo_outlined, color: kMuted),
                  )
                : MediaThumb(coverId!, radius: 16),
          ),
          const SizedBox(height: 8),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          Text('${fmtCount(count)}장', style: const TextStyle(fontSize: 12, color: kMuted)),
        ]),
      );
}

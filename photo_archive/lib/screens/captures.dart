import 'package:flutter/material.dart';

import '../db.dart';
import '../ui/common.dart';
import '../ui/media_browser.dart';

/// 캡처 카테고리 폴더
class CapturesTab extends StatefulWidget {
  const CapturesTab({super.key});

  @override
  State<CapturesTab> createState() => _CapturesTabState();
}

class _CapturesTabState extends State<CapturesTab> with AutoReload<CapturesTab> {
  List<Group> _cats = [];
  bool _loaded = false;

  @override
  Future<void> reload() async {
    final c = await AppDb.I.shotCats();
    if (!mounted) return;
    setState(() {
      _cats = c;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loaded && _cats.isEmpty) {
      return const Center(child: Text('캡처가 없어요', style: TextStyle(color: kMuted)));
    }
    return CustomScrollView(slivers: [
      const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text('캡처 속 글자를 읽어 자동으로 나눴어요. 틀린 건 길게 눌러 분류를 바꿀 수 있어요.',
              style: TextStyle(fontSize: 13, color: kMuted, height: 1.5)),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 18, crossAxisSpacing: 14, childAspectRatio: 0.82),
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final g = _cats[i];
              return FolderTile(
                name: g.name,
                count: g.count,
                coverId: g.coverId,
                onTap: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => ShotCategoryScreen(category: g.name))),
              );
            },
            childCount: _cats.length,
          ),
        ),
      ),
    ]);
  }
}

class ShotCategoryScreen extends StatelessWidget {
  const ShotCategoryScreen({super.key, required this.category});
  final String category;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(category)),
        body: MediaBrowser(
          actions: const [MediaAction.category, MediaAction.label, MediaAction.memo, MediaAction.delete],
          loader: () => AppDb.I.shots(category),
        ),
      );
}

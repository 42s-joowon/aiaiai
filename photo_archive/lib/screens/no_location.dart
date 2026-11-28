import 'package:flutter/material.dart';

import '../db.dart';
import '../ui/common.dart';
import '../ui/media_browser.dart';

/// 위치 정보가 없는 사진(스크린샷 제외)을 날짜별로 묶어 보여주고 일괄 지정
class NoLocationTab extends StatelessWidget {
  const NoLocationTab({super.key, this.year});
  final int? year;

  @override
  Widget build(BuildContext context) => MediaBrowser(
        groupByDate: true,
        actions: const [MediaAction.region, MediaAction.label, MediaAction.memo, MediaAction.delete],
        loader: () => AppDb.I.noLocation(year: year),
        emptyText: '위치 없는 사진이 없어요',
        header: const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Text(
            '위치 정보가 없는 사진이에요. 길게 눌러 여러 장을 고른 뒤 위치를 지정하면, 같은 날 찍은 다른 사진의 위치를 추천해 드려요.',
            style: TextStyle(fontSize: 13, color: kMuted, height: 1.5),
          ),
        ),
      );
}

class NoLocationScreen extends StatelessWidget {
  const NoLocationScreen({super.key, required this.year});
  final int year;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('$year · 위치 없음')),
        body: NoLocationTab(year: year),
      );
}

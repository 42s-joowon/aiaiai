// 레이블 · 메모 · 위치 지정 · 분류 변경 · 삭제
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../classifier.dart';
import '../db.dart';
import '../screens/viewer.dart';

Future<void> openViewer(BuildContext context, List<MediaItem> items, int index) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => ViewerScreen(items: items, index: index)));

class _Sheet extends StatelessWidget {
  const _Sheet({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

TextStyle? _title(BuildContext c) => Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
TextStyle? _caption(BuildContext c) => Theme.of(c).textTheme.labelLarge?.copyWith(color: const Color(0xFF5E5E5E));

/// 레이블 붙이기. GPS가 있는 사진이면 근처 100m 사진에도 자동 적용할 수 있어요.
Future<bool> showLabelSheet(BuildContext context, List<MediaItem> items) async {
  final labels = await AppDb.I.allLabels();
  if (!context.mounted) return false;
  final ctrl = TextEditingController();
  final gps = items.where((e) => e.hasGps).toList();
  var nearby = gps.isNotEmpty;

  final name = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => _Sheet(children: [
        Text('${items.length}장에 레이블 붙이기', style: _title(ctx)),
        const SizedBox(height: 12),
        TextField(
          controller: ctrl,
          autofocus: labels.isEmpty,
          decoration: const InputDecoration(labelText: '새 레이블 (예: 성심당 본점)', border: OutlineInputBorder()),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        if (labels.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('내 레이블', style: _caption(ctx)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final l in labels.take(24))
              ActionChip(label: Text(l.name), onPressed: () => Navigator.pop(ctx, l.name)),
          ]),
        ],
        if (gps.isNotEmpty)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: nearby,
            onChanged: (v) => setS(() => nearby = v),
            title: const Text('근처 100m에서 찍은 사진에도 자동 적용'),
            subtitle: const Text('앞으로 찍는 사진도 알아서 모여요'),
          ),
        const SizedBox(height: 8),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('저장')),
      ]),
    ),
  );
  if (name == null || name.isEmpty) return false;

  double? lat, lng;
  if (nearby && gps.isNotEmpty) {
    lat = gps.map((e) => e.lat!).reduce((a, b) => a + b) / gps.length;
    lng = gps.map((e) => e.lng!).reduce((a, b) => a + b) / gps.length;
  }
  final id = await AppDb.I.labelId(name, lat: lat, lng: lng, radius: lat != null ? 100 : null);
  await AppDb.I.attach(items.map((e) => e.id).toList(), id);
  if (lat != null) await AppDb.I.applyNearby(id);
  AppDb.I.notify();
  return true;
}

/// 메모 남기기. 저장하면 새 메모(지우면 빈 문자열), 취소하면 null
Future<String?> showMemoSheet(BuildContext context, List<MediaItem> items, {String? initial}) async {
  final ctrl = TextEditingController(text: initial ?? (items.length == 1 ? items.first.memo ?? '' : ''));
  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _Sheet(children: [
      Text(items.length == 1 ? '메모' : '${items.length}장에 같은 메모 남기기', style: _title(ctx)),
      const SizedBox(height: 12),
      TextField(
        controller: ctrl,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        decoration: const InputDecoration(hintText: '예: 엄마 생신, 다음에 또 가기', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('저장')),
    ]),
  );
  if (result == null) return null;
  await AppDb.I.setMemo(items.map((e) => e.id).toList(), result.isEmpty ? null : result);
  AppDb.I.notify();
  return result;
}

/// 위치 없는 사진에 위치 지정. 같은 날 찍은 사진의 지역을 먼저 추천해요.
Future<bool> showRegionSheet(BuildContext context, List<MediaItem> items) async {
  final ids = items.map((e) => e.id).toList();
  final sameDay = await AppDb.I.sameDayRegions(ids);
  final others = (await AppDb.I.topRegions(12)).where((r) => !sameDay.contains(r)).toList();
  if (!context.mounted) return false;
  final ctrl = TextEditingController();

  final region = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _Sheet(children: [
      Text('${items.length}장의 위치 지정', style: _title(ctx)),
      if (sameDay.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text('같은 날 찍은 사진의 위치', style: _caption(ctx)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in sameDay) FilledButton.tonal(onPressed: () => Navigator.pop(ctx, r), child: Text(r)),
        ]),
      ],
      if (others.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text('자주 나오는 지역', style: _caption(ctx)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in others) ActionChip(label: Text(r), onPressed: () => Navigator.pop(ctx, r)),
        ]),
      ],
      const SizedBox(height: 16),
      TextField(
        controller: ctrl,
        decoration: const InputDecoration(labelText: '직접 입력 (예: 제주, 대전 유성구)', border: OutlineInputBorder()),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('저장')),
    ]),
  );
  if (region == null || region.isEmpty) return false;
  await AppDb.I.setManualRegion(ids, region);
  AppDb.I.notify();
  return true;
}

/// 캡처 분류 바꾸기
Future<bool> showCategorySheet(BuildContext context, List<MediaItem> items) async {
  final cat = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 8), child: Text('${items.length}장 분류 변경', style: _title(ctx))),
        for (final c in Classifier.categories) ListTile(title: Text(c), onTap: () => Navigator.pop(ctx, c)),
      ]),
    ),
  );
  if (cat == null) return false;
  await AppDb.I.setShotCatManual(items.map((e) => e.id).toList(), cat);
  AppDb.I.notify();
  return true;
}

/// 삭제. 바로 지우지 않고 휴지통(아이폰은 '최근 삭제된 항목')으로 보내요.
Future<bool> deleteItems(BuildContext context, List<MediaItem> items) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('${fmtNum(items.length)}장을 삭제할까요?'),
      content: Text(Platform.isAndroid
          ? '휴지통으로 이동해서 30일 안에 갤러리 앱에서 복구할 수 있어요. 안드로이드 10 이하 기기는 휴지통 없이 바로 삭제돼요.'
          : "'최근 삭제된 항목'으로 이동해서 30일 안에 복구할 수 있어요."),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제')),
      ],
    ),
  );
  if (ok != true) return false;

  final ids = items.map((e) => e.id).toList();
  var done = <String>[];
  try {
    if (Platform.isAndroid) {
      final entities = <AssetEntity>[];
      for (final id in ids) {
        final e = await AssetEntity.fromId(id);
        if (e != null) entities.add(e);
      }
      try {
        done = await PhotoManager.editor.android.moveToTrash(entities); // 안드로이드 11 이상
      } catch (_) {
        done = await PhotoManager.editor.deleteWithIds(ids);
      }
    } else {
      done = await PhotoManager.editor.deleteWithIds(ids);
    }
  } catch (_) {}
  await AppDb.I.removeIds(done);
  AppDb.I.notify();
  return done.isNotEmpty;
}

String fmtNum(int n) => n.toString();

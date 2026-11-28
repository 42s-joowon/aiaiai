// 갤러리를 훑어서 DB를 채우는 백그라운드 작업.
// 1) 사진·영상 목록 → 2) GPS 읽기 → 3) 지역 이름 찾기 → 4) 캡처 글자 읽고 분류
// 이미 처리한 사진은 건너뛰니, 두 번째 실행부터는 새 사진만 처리해요.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:geocoding/geocoding.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:photo_manager/photo_manager.dart';

import 'classifier.dart';
import 'db.dart';

class Indexer {
  Indexer._();
  static final Indexer I = Indexer._();

  final status = ValueNotifier<String?>(null);
  final progress = ValueNotifier<double?>(null);
  bool _running = false;

  Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      await _scan();
      await _readLocations();
      await _nameRegions();
      await _classifyScreenshots();
    } catch (e, s) {
      debugPrint('indexing failed: $e\n$s');
    } finally {
      status.value = null;
      progress.value = null;
      _running = false;
      AppDb.I.notify();
    }
  }

  void _report(String msg, int done, int total) {
    status.value = msg;
    progress.value = total == 0 ? null : done / total;
  }

  bool _isScreenshot(AssetEntity e) {
    if (e.type != AssetType.image) return false;
    final path = (e.relativePath ?? '').toLowerCase();
    final title = (e.title ?? '').toLowerCase();
    if (path.contains('screenshot') || title.startsWith('screenshot')) return true;
    if (Platform.isIOS && (e.subtype & 4) != 0) return true; // iOS 스크린샷 표시
    return false;
  }

  Future<void> _scan() async {
    final paths = await PhotoManager.getAssetPathList(type: RequestType.common, onlyAll: true);
    if (paths.isEmpty) return;
    final all = paths.first;
    final total = await all.assetCountAsync;
    final seen = <String>{};
    const page = 500;
    for (var start = 0; start < total; start += page) {
      final list = await all.getAssetListRange(start: start, end: math.min(start + page, total));
      final rows = <Map<String, Object?>>[];
      for (final e in list) {
        seen.add(e.id);
        final t = e.createDateTime;
        rows.add({
          'id': e.id,
          'ts': t.millisecondsSinceEpoch,
          'year': t.year,
          'is_video': e.type == AssetType.video ? 1 : 0,
          'is_shot': _isScreenshot(e) ? 1 : 0,
          'duration': e.duration,
        });
      }
      await AppDb.I.insertBasic(rows);
      _report('사진 목록 불러오는 중', start + list.length, total);
    }
    // 갤러리에서 지워진 사진은 DB에서도 정리
    if (seen.isNotEmpty) await AppDb.I.removeMissing(seen);
    AppDb.I.notify();
  }

  bool _empty(double? a, double? b) => a == null || b == null || (a == 0 && b == 0);

  Future<void> _readLocations() async {
    final total = await AppDb.I.countPendingGeo();
    if (total == 0) return;
    var done = 0;
    while (true) {
      final ids = await AppDb.I.pendingGeo(200);
      if (ids.isEmpty) break;
      final rows = <(String, double?, double?)>[];
      for (final id in ids) {
        double? lat, lng;
        try {
          final e = await AssetEntity.fromId(id);
          if (e != null) {
            lat = e.latitude;
            lng = e.longitude;
            if (_empty(lat, lng)) {
              // 안드로이드 10 이상은 위치를 따로 요청해야 해요.
              final ll = await e.latlngAsync();
              lat = ll?.latitude;
              lng = ll?.longitude;
            }
          }
        } catch (_) {}
        if (_empty(lat, lng)) {
          lat = null;
          lng = null;
        }
        rows.add((id, lat, lng));
      }
      await AppDb.I.setGeoBatch(rows);
      done += ids.length;
      _report('위치 정보 읽는 중', done, total);
    }
    await AppDb.I.applyAllLabels(); // 새 사진에도 반경 레이블 적용
    AppDb.I.notify();
  }

  Future<void> _nameRegions() async {
    final cells = await AppDb.I.cellsNeedingRegion();
    if (cells.isEmpty) return;
    final geo = Geocoding(locale: const Locale('ko', 'KR'));
    var done = 0;
    for (final c in cells) {
      final cell = c['cell'] as String;
      var name = await AppDb.I.cachedCell(cell);
      if (name == null) {
        try {
          final marks = await geo.placemarkFromCoordinates(
              (c['lat'] as num).toDouble(), (c['lng'] as num).toDouble());
          if (marks.isNotEmpty) name = regionName(marks.first);
        } catch (_) {}
        // 아이폰 지오코더는 요청 횟수 제한이 있어서 천천히 보내요.
        if (Platform.isIOS) await Future.delayed(const Duration(milliseconds: 1300));
      }
      if (name != null && name.isNotEmpty) await AppDb.I.setCellRegion(cell, name);
      done++;
      _report('지역 이름 찾는 중', done, cells.length);
      if (done % 20 == 0) AppDb.I.notify();
    }
  }

  Future<void> _classifyScreenshots() async {
    final total = await AppDb.I.countPendingOcr();
    if (total == 0) return;
    final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
    var done = 0;
    try {
      while (true) {
        final ids = await AppDb.I.pendingOcr(50);
        if (ids.isEmpty) break;
        for (final id in ids) {
          var cat = Classifier.fallback;
          String? text;
          try {
            final e = await AssetEntity.fromId(id);
            final f = await e?.file;
            if (f != null) {
              final r = await recognizer.processImage(InputImage.fromFilePath(f.path));
              text = r.text;
              cat = Classifier.classify(r.text);
            }
          } catch (_) {}
          await AppDb.I.setShot(id, cat, text: text);
          done++;
        }
        _report('캡처 분류하는 중', done, total);
        AppDb.I.notify();
      }
    } finally {
      await recognizer.close();
    }
  }
}

const _areas = {
  '서울특별시': '서울', '부산광역시': '부산', '대구광역시': '대구', '인천광역시': '인천',
  '광주광역시': '광주', '대전광역시': '대전', '울산광역시': '울산', '세종특별자치시': '세종',
  '경기도': '경기', '강원도': '강원', '강원특별자치도': '강원', '충청북도': '충북', '충청남도': '충남',
  '전라북도': '전북', '전북특별자치도': '전북', '전라남도': '전남', '경상북도': '경북',
  '경상남도': '경남', '제주특별자치도': '제주',
};

/// "대전광역시 유성구" → "대전 유성구", 해외는 "일본 오사카시"처럼 나라 + 도시
String regionName(Placemark p) {
  final area = p.administrativeArea ?? '';
  if (p.isoCountryCode == 'KR') {
    final short = _areas[area] ?? area;
    String? district;
    for (final s in [p.locality, p.subAdministrativeArea, p.subLocality]) {
      if (s != null && s.isNotEmpty && !_areas.containsKey(s) && RegExp(r'(시|군|구)$').hasMatch(s)) {
        district = s;
        break;
      }
    }
    if (short == '세종' || district == null) return short;
    return '$short $district';
  }
  final city = (p.locality?.isNotEmpty ?? false) ? p.locality! : area;
  return [p.country ?? '', city].where((s) => s.isNotEmpty).join(' ');
}

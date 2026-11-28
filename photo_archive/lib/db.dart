// 앱 전용 데이터베이스.
// 원본 사진 파일은 건드리지 않고, 사진 ID별로 지역·레이블·메모·분류를 따로 저장해요.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class MediaItem {
  MediaItem.fromRow(Map<String, Object?> r)
      : id = r['id'] as String,
        ts = r['ts'] as int,
        year = r['year'] as int,
        lat = (r['lat'] as num?)?.toDouble(),
        lng = (r['lng'] as num?)?.toDouble(),
        isVideo = (r['is_video'] as int? ?? 0) == 1,
        isShot = (r['is_shot'] as int? ?? 0) == 1,
        duration = r['duration'] as int? ?? 0,
        region = r['eff'] as String?,
        shotCat = r['shot_cat'] as String?,
        memo = r['memo'] as String?;

  final String id;
  final int ts;
  final int year;
  final double? lat;
  final double? lng;
  final bool isVideo;
  final bool isShot;
  final int duration;
  final String? region; // 직접 지정한 위치가 있으면 그걸, 없으면 GPS로 찾은 지역
  final String? shotCat;
  final String? memo;

  DateTime get date => DateTime.fromMillisecondsSinceEpoch(ts);
  bool get hasGps => lat != null && lng != null;
}

class Group {
  Group(this.name, this.count, this.coverId);
  final String name;
  final int count;
  final String? coverId;
}

class PhotoLabel {
  PhotoLabel(this.id, this.name, [this.count = 0]);
  final int id;
  final String name;
  final int count;
}

const _eff = 'COALESCE(m.manual_region, m.region)';
const _cols = 'm.id, m.ts, m.year, m.lat, m.lng, m.is_video, m.is_shot, m.duration, '
    '$_eff AS eff, m.shot_cat, m.memo';

double distanceM(double a1, double o1, double a2, double o2) {
  const r = 6371000.0;
  final dA = (a2 - a1) * math.pi / 180;
  final dO = (o2 - o1) * math.pi / 180;
  final num h = math.pow(math.sin(dA / 2), 2) +
      math.cos(a1 * math.pi / 180) * math.cos(a2 * math.pi / 180) * math.pow(math.sin(dO / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

class AppDb {
  AppDb._();
  static final AppDb I = AppDb._();

  late Database db;

  /// 데이터가 바뀔 때마다 숫자가 올라가고, 화면들이 이걸 보고 새로고침해요.
  final changes = ValueNotifier<int>(0);
  void notify() => changes.value++;

  Future<void> open() async {
    db = await openDatabase(
      p.join(await getDatabasesPath(), 'gallery.db'),
      version: 1,
      onCreate: (d, _) async {
        await d.execute('''CREATE TABLE media(
          id TEXT PRIMARY KEY, ts INTEGER NOT NULL, year INTEGER NOT NULL,
          lat REAL, lng REAL, is_video INTEGER DEFAULT 0, is_shot INTEGER DEFAULT 0,
          duration INTEGER DEFAULT 0, cell TEXT, region TEXT, manual_region TEXT,
          shot_cat TEXT, ocr_text TEXT, memo TEXT, open_count INTEGER DEFAULT 0,
          last_open INTEGER, geo_done INTEGER DEFAULT 0, ocr_done INTEGER DEFAULT 0)''');
        await d.execute('CREATE INDEX idx_media_year ON media(year)');
        await d.execute('CREATE INDEX idx_media_cell ON media(cell)');
        await d.execute('CREATE TABLE geocells(cell TEXT PRIMARY KEY, region TEXT)');
        await d.execute('CREATE TABLE labels(id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'name TEXT UNIQUE NOT NULL, lat REAL, lng REAL, radius REAL)');
        await d.execute('CREATE TABLE asset_labels(asset_id TEXT NOT NULL, '
            'label_id INTEGER NOT NULL, PRIMARY KEY(asset_id, label_id))');
      },
    );
  }

  List<MediaItem> _items(List<Map<String, Object?>> rows) => rows.map(MediaItem.fromRow).toList();

  List<Group> _groups(List<Map<String, Object?>> rows) =>
      rows.map((r) => Group('${r['name']}', r['c'] as int, r['cover'] as String?)).toList();

  // ---------- 인덱싱 ----------

  Future<void> insertBasic(List<Map<String, Object?>> rows) async {
    final b = db.batch();
    for (final r in rows) {
      b.insert('media', r, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await b.commit(noResult: true);
  }

  Future<void> removeMissing(Set<String> seen) async {
    final rows = await db.query('media', columns: ['id']);
    final gone = rows.map((r) => r['id'] as String).where((id) => !seen.contains(id)).toList();
    await removeIds(gone);
  }

  Future<void> removeIds(List<String> ids) async {
    if (ids.isEmpty) return;
    final b = db.batch();
    for (final id in ids) {
      b.delete('media', where: 'id=?', whereArgs: [id]);
      b.delete('asset_labels', where: 'asset_id=?', whereArgs: [id]);
    }
    await b.commit(noResult: true);
  }

  Future<int> countPendingGeo() async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM media WHERE geo_done=0 AND is_shot=0')) ?? 0;

  Future<List<String>> pendingGeo(int n) async =>
      (await db.rawQuery('SELECT id FROM media WHERE geo_done=0 AND is_shot=0 LIMIT ?', [n]))
          .map((r) => r['id'] as String)
          .toList();

  Future<void> setGeoBatch(List<(String, double?, double?)> rows) async {
    final b = db.batch();
    for (final (id, lat, lng) in rows) {
      // 약 1km 격자. 같은 칸의 사진은 지역 이름을 한 번만 찾아요.
      final cell = (lat == null || lng == null) ? null : '${(lat * 100).round()}_${(lng * 100).round()}';
      b.update('media', {'lat': lat, 'lng': lng, 'cell': cell, 'geo_done': 1}, where: 'id=?', whereArgs: [id]);
    }
    await b.commit(noResult: true);
  }

  Future<List<Map<String, Object?>>> cellsNeedingRegion() => db.rawQuery(
      'SELECT cell, AVG(lat) AS lat, AVG(lng) AS lng FROM media '
      'WHERE cell IS NOT NULL AND region IS NULL GROUP BY cell');

  Future<String?> cachedCell(String cell) async {
    final r = await db.query('geocells', where: 'cell=?', whereArgs: [cell]);
    return r.isEmpty ? null : r.first['region'] as String?;
  }

  Future<void> setCellRegion(String cell, String region) async {
    await db.insert('geocells', {'cell': cell, 'region': region}, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.update('media', {'region': region}, where: 'cell=?', whereArgs: [cell]);
  }

  Future<int> countPendingOcr() async =>
      Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM media WHERE is_shot=1 AND ocr_done=0')) ?? 0;

  Future<List<String>> pendingOcr(int n) async =>
      (await db.rawQuery('SELECT id FROM media WHERE is_shot=1 AND ocr_done=0 LIMIT ?', [n]))
          .map((r) => r['id'] as String)
          .toList();

  Future<void> setShot(String id, String cat, {String? text}) => db.update(
      'media', {'shot_cat': cat, 'ocr_text': text, 'ocr_done': 1},
      where: 'id=?', whereArgs: [id]);

  // ---------- 둘러보기 ----------

  Future<List<Group>> years() async => _groups(await db.rawQuery(
      'SELECT m.year AS name, COUNT(*) AS c, m.id AS cover, MAX(m.ts) AS mx '
      'FROM media m WHERE m.is_shot=0 GROUP BY m.year ORDER BY m.year DESC'));

  Future<List<Group>> regions(int year) async => _groups(await db.rawQuery(
      'SELECT $_eff AS name, COUNT(*) AS c, m.id AS cover, MAX(m.ts) AS mx FROM media m '
      'WHERE m.is_shot=0 AND m.year=? AND $_eff IS NOT NULL GROUP BY $_eff ORDER BY c DESC',
      [year]));

  Future<int> unknownCount({int? year}) async {
    final rows = await db.rawQuery(
        'SELECT COUNT(*) FROM media m WHERE m.is_shot=0 AND m.geo_done=1 AND $_eff IS NULL'
        '${year != null ? ' AND m.year=?' : ''}',
        [if (year != null) year]);
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<List<MediaItem>> media({required int year, required String region, int? labelId}) async {
    final join = labelId == null ? '' : 'JOIN asset_labels al ON al.asset_id=m.id AND al.label_id=?';
    return _items(await db.rawQuery(
        'SELECT $_cols FROM media m $join WHERE m.is_shot=0 AND m.year=? AND $_eff=? ORDER BY m.ts DESC',
        [if (labelId != null) labelId, year, region]));
  }

  Future<List<MediaItem>> noLocation({int? year}) async => _items(await db.rawQuery(
      'SELECT $_cols FROM media m WHERE m.is_shot=0 AND m.geo_done=1 AND $_eff IS NULL'
      '${year != null ? ' AND m.year=?' : ''} ORDER BY m.ts DESC',
      [if (year != null) year]));

  /// 고른 사진들과 같은 날 찍힌, 위치가 있는 사진들의 지역
  Future<List<String>> sameDayRegions(List<String> ids) async {
    final some = ids.take(500).toList();
    if (some.isEmpty) return [];
    final ph = List.filled(some.length, '?').join(',');
    final rows = await db.rawQuery(
        "SELECT $_eff AS r, COUNT(*) AS c FROM media m WHERE $_eff IS NOT NULL "
        "AND date(m.ts/1000,'unixepoch','localtime') IN "
        "(SELECT date(ts/1000,'unixepoch','localtime') FROM media WHERE id IN ($ph)) "
        'GROUP BY r ORDER BY c DESC LIMIT 5',
        some);
    return rows.map((r) => r['r'] as String).toList();
  }

  Future<List<String>> topRegions(int n) async => (await db.rawQuery(
          'SELECT $_eff AS r FROM media m WHERE $_eff IS NOT NULL GROUP BY r ORDER BY COUNT(*) DESC LIMIT ?', [n]))
      .map((r) => r['r'] as String)
      .toList();

  Future<void> setManualRegion(List<String> ids, String region) async {
    final b = db.batch();
    for (final id in ids) {
      b.update('media', {'manual_region': region}, where: 'id=?', whereArgs: [id]);
    }
    await b.commit(noResult: true);
  }

  Future<List<Group>> shotCats() async => _groups(await db.rawQuery(
      "SELECT COALESCE(m.shot_cat, '분석 중') AS name, COUNT(*) AS c, m.id AS cover, MAX(m.ts) AS mx "
      'FROM media m WHERE m.is_shot=1 GROUP BY name ORDER BY c DESC'));

  Future<List<MediaItem>> shots(String cat) async => cat == '분석 중'
      ? _items(await db.rawQuery(
          'SELECT $_cols FROM media m WHERE m.is_shot=1 AND m.shot_cat IS NULL ORDER BY m.ts DESC'))
      : _items(await db.rawQuery(
          'SELECT $_cols FROM media m WHERE m.is_shot=1 AND m.shot_cat=? ORDER BY m.ts DESC', [cat]));

  Future<void> setShotCatManual(List<String> ids, String cat) async {
    final b = db.batch();
    for (final id in ids) {
      b.update('media', {'shot_cat': cat, 'ocr_done': 1}, where: 'id=?', whereArgs: [id]);
    }
    await b.commit(noResult: true);
  }

  // ---------- 레이블 ----------

  List<PhotoLabel> _labels(List<Map<String, Object?>> rows) =>
      rows.map((r) => PhotoLabel(r['id'] as int, r['name'] as String, (r['c'] as int?) ?? 0)).toList();

  Future<List<PhotoLabel>> allLabels() async => _labels(await db.rawQuery(
      'SELECT l.id, l.name, COUNT(al.asset_id) AS c FROM labels l '
      'LEFT JOIN asset_labels al ON al.label_id=l.id GROUP BY l.id ORDER BY c DESC'));

  Future<List<PhotoLabel>> labelsIn(int year, String region) async => _labels(await db.rawQuery(
      'SELECT l.id, l.name, COUNT(*) AS c FROM labels l '
      'JOIN asset_labels al ON al.label_id=l.id JOIN media m ON m.id=al.asset_id '
      'WHERE m.year=? AND $_eff=? GROUP BY l.id ORDER BY c DESC',
      [year, region]));

  Future<List<PhotoLabel>> labelsOf(String id) async => _labels(await db.rawQuery(
      'SELECT l.id, l.name FROM labels l JOIN asset_labels al ON al.label_id=l.id WHERE al.asset_id=?', [id]));

  Future<int> labelId(String name, {double? lat, double? lng, double? radius}) async {
    final rows = await db.query('labels', where: 'name=?', whereArgs: [name]);
    if (rows.isNotEmpty) {
      final id = rows.first['id'] as int;
      if (lat != null && rows.first['lat'] == null) {
        await db.update('labels', {'lat': lat, 'lng': lng, 'radius': radius}, where: 'id=?', whereArgs: [id]);
      }
      return id;
    }
    return db.insert('labels', {'name': name, 'lat': lat, 'lng': lng, 'radius': radius});
  }

  Future<void> attach(List<String> ids, int labelId) async {
    final b = db.batch();
    for (final id in ids) {
      b.insert('asset_labels', {'asset_id': id, 'label_id': labelId}, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await b.commit(noResult: true);
  }

  Future<void> detach(String id, int labelId) =>
      db.delete('asset_labels', where: 'asset_id=? AND label_id=?', whereArgs: [id, labelId]);

  /// 레이블 중심에서 반경 안에 찍힌 사진에 레이블을 자동으로 붙여요.
  Future<int> applyNearby(int labelId) async {
    final rows = await db.query('labels', where: 'id=?', whereArgs: [labelId]);
    if (rows.isEmpty) return 0;
    final lat = (rows.first['lat'] as num?)?.toDouble();
    final lng = (rows.first['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return 0;
    final radius = (rows.first['radius'] as num?)?.toDouble() ?? 100;
    final dLat = radius / 111000;
    final dLng = radius / (111000 * math.max(0.01, math.cos(lat * math.pi / 180).abs()));
    final cands = await db.rawQuery(
        'SELECT id, lat, lng FROM media WHERE lat BETWEEN ? AND ? AND lng BETWEEN ? AND ?',
        [lat - dLat, lat + dLat, lng - dLng, lng + dLng]);
    final ids = cands
        .where((r) => distanceM(lat, lng, (r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()) <= radius)
        .map((r) => r['id'] as String)
        .toList();
    await attach(ids, labelId);
    return ids.length;
  }

  Future<void> applyAllLabels() async {
    final ls = await db.query('labels', columns: ['id'], where: 'lat IS NOT NULL');
    for (final l in ls) {
      await applyNearby(l['id'] as int);
    }
  }

  // ---------- 메모 · 자주 찾는 사진 · 검색 ----------

  Future<void> setMemo(List<String> ids, String? memo) async {
    final b = db.batch();
    for (final id in ids) {
      b.update('media', {'memo': memo}, where: 'id=?', whereArgs: [id]);
    }
    await b.commit(noResult: true);
  }

  Future<void> markOpened(String id) => db.rawUpdate(
      'UPDATE media SET open_count=open_count+1, last_open=? WHERE id=?',
      [DateTime.now().millisecondsSinceEpoch, id]);

  Future<List<MediaItem>> frequent(int n) async => _items(await db.rawQuery(
      'SELECT $_cols FROM media m WHERE m.open_count>=2 '
      'ORDER BY m.open_count DESC, m.last_open DESC LIMIT ?',
      [n]));

  Future<List<MediaItem>> search(String q) async {
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).take(5).toList();
    if (tokens.isEmpty) return [];
    final where = <String>[];
    final args = <Object?>[];
    for (final raw in tokens) {
      final t = RegExp(r'^\d{4}년$').hasMatch(raw) ? raw.substring(0, 4) : raw;
      final like = '%$t%';
      where.add('(EXISTS (SELECT 1 FROM asset_labels al JOIN labels l ON l.id=al.label_id '
          'WHERE al.asset_id=m.id AND l.name LIKE ?) OR m.memo LIKE ? OR $_eff LIKE ? '
          'OR m.shot_cat LIKE ? OR m.ocr_text LIKE ? OR CAST(m.year AS TEXT)=?)');
      args.addAll([like, like, like, like, like, t]);
    }
    return _items(await db.rawQuery(
        'SELECT $_cols FROM media m WHERE ${where.join(' AND ')} ORDER BY m.ts DESC LIMIT 600', args));
  }
}

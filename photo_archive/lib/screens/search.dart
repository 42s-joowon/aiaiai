import 'dart:async';

import 'package:flutter/material.dart';

import '../db.dart';
import '../ui/media_browser.dart';

/// 레이블 · 메모 · 지역 · 연도 · 캡처 속 글자로 검색 (예: "2024 제주", "성심당", "영수증")
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _q = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: '성심당, 2024 제주, 영수증…', border: InputBorder.none),
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 300), () {
              if (mounted) setState(() => _q = v.trim());
            });
          },
        ),
      ),
      body: MediaBrowser(
        reloadKey: _q,
        loader: () => _q.isEmpty ? Future.value(<MediaItem>[]) : AppDb.I.search(_q),
        emptyText: _q.isEmpty ? '레이블, 메모, 지역, 연도, 캡처 속 글자로 찾을 수 있어요' : '검색 결과가 없어요',
      ),
    );
  }
}

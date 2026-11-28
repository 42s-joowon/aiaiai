import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import 'db.dart';
import 'indexer.dart';
import 'screens/home.dart';
import 'ui/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb.I.open();
  runApp(const GalleryApp());
}

class GalleryApp extends StatelessWidget {
  const GalleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '사진첩',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF2F5BEA),
        scaffoldBackgroundColor: kGround,
        appBarTheme: const AppBarTheme(backgroundColor: kGround, surfaceTintColor: Colors.transparent),
      ),
      home: const PermissionGate(),
    );
  }
}

/// 사진 접근 권한을 받은 뒤 홈으로
class PermissionGate extends StatefulWidget {
  const PermissionGate({super.key});

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  bool? _granted;

  @override
  void initState() {
    super.initState();
    _request();
  }

  Future<void> _request() async {
    final ps = await PhotoManager.requestPermissionExtend(
      requestOption: PermissionRequestOption(
        // 사진 속 GPS를 읽으려면 위치 정보 접근도 필요해요(안드로이드).
        androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
      ),
    );
    final ok = ps.isAuth || ps == PermissionState.limited;
    if (!mounted) return;
    setState(() => _granted = ok);
    if (ok) Indexer.I.run();
  }

  @override
  Widget build(BuildContext context) {
    if (_granted == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_granted == true) return const HomeScreen();
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('사진을 정리하려면 사진 접근 권한이 필요해요.', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _request, child: const Text('다시 요청')),
            TextButton(onPressed: PhotoManager.openSetting, child: const Text('설정 열기')),
          ]),
        ),
      ),
    );
  }
}

// 장학알림 — 배재대 장학 공고 중 내 자격에 맞는 것을 마감 전에 알려 주는 앱 (Flutter 판)
import 'package:flutter/material.dart';

import 'app.dart';
import 'notify.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Background.init();
  runApp(const ScholarshipApp());
}

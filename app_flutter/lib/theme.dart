// 색과 공통 스타일 — Figma 프로토타입(app/src/index.css)의 값을 그대로 옮겼다.
import 'package:flutter/material.dart';

class C {
  static const primary = Color(0xFF3B6FF5);
  static const primaryDark = Color(0xFF2F5FDC);
  static const text = Color(0xFF1F2329);
  static const sub = Color(0xFF6B7280);
  static const bg = Color(0xFFF7F8FA);
  static const canvas = Color(0xFFEEF1F7);
  static const iconTint = Color(0xFFE9EFFF);
  static const border = Color(0xFFEAEDF2);
  static const cardBorder = Color(0xFFEAEDF1);
  static const muted = Color(0xFF8A919C);
  static const faint = Color(0xFFA3A9B3);
  static const chevron = Color(0xFFB8BDC6);
  static const label = Color(0xFF555D6A);
  static const inputBorder = Color(0xFFE4E7EC);
  static const inputBg = Color(0xFFFAFBFC);
  static const inputText = Color(0xFF292E36);

  // 배지
  static const okFg = Color(0xFF16855A), okBg = Color(0xFFE3F5EC);
  static const checkFg = Color(0xFF9B681C), checkBg = Color(0xFFFDF3E1);
  static const urgentFg = Color(0xFFD93F3F), urgentBg = Color(0xFFFDECEC);
  static const ddayFg = Color(0xFF3B6FF5), ddayBg = Color(0xFFE8EFFE);
  static const doneFg = Color(0xFF57606D), doneBg = Color(0xFFEDF0F4);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: C.primary, primary: C.primary, surface: C.bg),
    scaffoldBackgroundColor: C.bg,
    // 앱에 묶은 Noto Sans KR (pubspec.yaml fonts). 네트워크 없이도 프로토타입과 같은 글꼴로 보인다.
    fontFamily: 'Noto Sans KR',
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
  );
}

/// 그림자 한 겹 (CSS box-shadow 0 y blur rgba)
List<BoxShadow> shadow(double y, double blur, Color color) => [BoxShadow(offset: Offset(0, y), blurRadius: blur, color: color)];

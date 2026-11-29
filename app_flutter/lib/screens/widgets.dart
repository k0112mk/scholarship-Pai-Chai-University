// 여러 화면이 함께 쓰는 작은 부품 (배지·버튼·날짜 표시)
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core.dart';
import '../models.dart';
import '../theme.dart';

class Badge2 extends StatelessWidget {
  final String text;
  final Color fg, bg;
  final IconData? icon;
  const Badge2(this.text, {super.key, required this.fg, required this.bg, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 3)],
        Text(text, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w700, height: 1)),
      ]),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final Verdict verdict;
  const StatusBadge(this.verdict, {super.key});

  @override
  Widget build(BuildContext context) {
    final ok = verdict == Verdict.ok;
    return Badge2(verdict.label,
        fg: ok ? C.okFg : C.checkFg, bg: ok ? C.okBg : C.checkBg, icon: ok ? LucideIcons.check : LucideIcons.info);
  }
}

class DdayBadge extends StatelessWidget {
  final int? days;
  const DdayBadge(this.days, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = days;
    final (fg, bg) = d == null ? (C.checkFg, C.checkBg) : (d <= 3 ? (C.urgentFg, C.urgentBg) : (C.ddayFg, C.ddayBg));
    return Badge2(ddayLabel(d), fg: fg, bg: bg);
  }
}

class DoneBadge extends StatelessWidget {
  const DoneBadge({super.key});
  @override
  Widget build(BuildContext context) => const Badge2('신청 완료', fg: C.doneFg, bg: C.doneBg);
}

/// 42×42 흰 사각 아이콘 버튼 (plain = 테두리·배경 없음)
class IconBox extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final bool plain;
  final double size;
  final Color? color;
  const IconBox(this.icon,
      {super.key, this.onTap, required this.tooltip, this.plain = false, this.size = 21, this.color});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: tooltip,
      child: Material(
        color: plain ? Colors.transparent : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: plain ? BorderSide.none : const BorderSide(color: Color(0xFFE8EBF0)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: onTap,
          child: SizedBox(width: 42, height: 42, child: Icon(icon, size: size, color: color ?? const Color(0xFF3C424B))),
        ),
      ),
    );
  }
}

/// 연한 파란 바탕 아이콘 상자 (브랜드 마크·카드 아이콘)
class TintBox extends StatelessWidget {
  final double size, radius, iconSize;
  final IconData icon;
  const TintBox({super.key, required this.size, required this.radius, required this.iconSize, this.icon = LucideIcons.graduationCap});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: C.iconTint, borderRadius: BorderRadius.circular(radius)),
        child: Icon(icon, size: iconSize, color: C.primary),
      );
}

class PrimaryButton extends StatelessWidget {
  final String text;
  final IconData? trailing;
  final VoidCallback onTap;
  const PrimaryButton(this.text, {super.key, this.trailing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: shadow(10, 24, const Color(0x383B6FF5)),
      ),
      child: Material(
        color: C.primary,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            height: 54,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
              if (trailing != null) ...[const SizedBox(width: 8), Icon(trailing, size: 18, color: Colors.white)],
            ]),
          ),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  final Widget child;
  final bool completed;
  final VoidCallback onTap;
  const SecondaryButton({super.key, required this.child, required this.completed, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = completed ? C.okFg : C.primary;
    return Material(
      color: completed ? const Color(0xFFEFFAF5) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: completed ? const Color(0xFFCBEADD) : const Color(0xFFCCD8F9)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          height: 54,
          child: Center(
            child: DefaultTextStyle.merge(
              style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w700),
              child: IconTheme.merge(data: IconThemeData(color: fg, size: 18), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// "2026-11-28T18:05:00+09:00" → "오늘 18:05", "어제 22:00", "11월 27일 14:00" (기기 시간대)
String formatWhen(String? iso, [DateTime? now]) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final n = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(d.hour)}:${two(d.minute)}';
  final diff = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return '오늘 $hm';
  if (diff == 1) return '어제 $hm';
  return '${d.month}월 ${d.day}일 $hm';
}

String formatDay(String? day) => day == null ? '' : day.replaceAll('-', '.');

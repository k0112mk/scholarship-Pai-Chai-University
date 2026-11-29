// 장학금 상세 — 실제 공고 필드, 자격 판정 이유, 신청·원문 열기, 신청 완료 표시.
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core.dart';
import '../match.dart';
import '../models.dart';
import '../theme.dart';
import 'profile_screen.dart' show screenPadding;
import 'widgets.dart';

String _period(Post p) {
  final s = formatDay(p.applyStart);
  final e = formatDay(p.applyEnd);
  if (s.isNotEmpty && e.isNotEmpty) return '$s ~ ${s.substring(0, 4) == e.substring(0, 4) ? e.substring(5) : e}';
  if (e.isNotEmpty) return '~ $e';
  return '공고에서 확인해 주세요';
}

List<(String, String)> _rows(Post p) {
  final r = p.requirements;
  return [
    ('신청 기간', _period(p)),
    ('대상 학년', (r.grades?.isNotEmpty ?? false) ? formatGrades(r.grades!) : '제한 없음'),
    (
      '최소 학점',
      r.minGpa != null ? '${fmtNum(r.minGpa!)} 이상${r.gpaScale != null ? ' (${fmtNum(r.gpaScale!)} 만점)' : ''}' : '제한 없음'
    ),
    ('소득 기준', r.maxIncomeLevel != null ? '학자금 지원구간 ${r.maxIncomeLevel}구간 이하' : '제한 없음'),
    if (r.departments?.isNotEmpty ?? false) ('대상 학과', r.departments!.join(', ')),
    if (r.enrollment != null) ('재학 상태', r.enrollment!),
    ('지역 조건', r.residence ?? '제한 없음'),
    if (r.freeText != null) ('기타 조건', r.freeText!),
    ('지원 금액', p.amount ?? '공고에서 확인해 주세요'),
    ('제출 서류', p.documents.isNotEmpty ? p.documents.join(', ') : '공고에서 확인해 주세요'),
  ];
}

class DetailScreen extends StatelessWidget {
  final Entry entry;
  final VoidCallback onBack;
  final VoidCallback onApply;
  final VoidCallback onOpenSource;
  final VoidCallback onToggleDone;

  const DetailScreen({
    super.key,
    required this.entry,
    required this.onBack,
    required this.onApply,
    required this.onOpenSource,
    required this.onToggleDone,
  });

  @override
  Widget build(BuildContext context) {
    final post = entry.post;
    final ok = entry.match.verdict == Verdict.ok;
    final reminding = !entry.applied && post.applyEnd != null && (entry.days ?? -1) >= 1;

    return ListView(
      padding: screenPadding(context),
      children: [
        SizedBox(
          height: 42,
          child: Stack(alignment: Alignment.center, children: [
            Align(
                alignment: Alignment.centerLeft,
                child: IconBox(LucideIcons.arrowLeft, tooltip: '목록으로 돌아가기', plain: true, size: 22, onTap: onBack)),
            const Text('장학금 상세', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Align(
              alignment: Alignment.centerRight,
              child: IconBox(reminding ? LucideIcons.bell : LucideIcons.bellOff,
                  tooltip: reminding ? '마감 알림 예약됨' : '마감 알림 없음',
                  plain: true,
                  size: 20,
                  color: reminding ? null : C.chevron),
            ),
          ]),
        ),
        // 머리
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 28, 0, 22),
          child: Column(children: [
            const TintBox(size: 54, radius: 17, iconSize: 26),
            const SizedBox(height: 13),
            Text(post.organizer, style: const TextStyle(color: Color(0xFF8D949F), fontSize: 11)),
            const SizedBox(height: 5),
            Text(post.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -1)),
            const SizedBox(height: 13),
            Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
              StatusBadge(entry.match.verdict),
              DdayBadge(entry.days),
              if (entry.applied) const DoneBadge(),
            ]),
          ]),
        ),
        _Eligibility(ok: ok, reasons: entry.match.reasons),
        const SizedBox(height: 23),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text('공고 정보', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 11),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.cardBorder),
          ),
          child: Column(children: [
            for (final (label, value) in _rows(post)) _InfoRow(label: label, child: _value(value)),
            _InfoRow(
              label: '원문 공지',
              last: true,
              child: InkWell(
                onTap: onOpenSource,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Flexible(
                      child: Text(post.postTitle.isNotEmpty ? post.postTitle : '공지 열기',
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: C.primary, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 4),
                    const Icon(LucideIcons.externalLink, size: 12, color: C.primary),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 9, 2, 0),
          child: Text('자동으로 정리한 내용이라 틀릴 수 있어요. 신청 전에 원문 공지를 꼭 확인해 주세요.',
              style: TextStyle(color: C.faint, fontSize: 10, height: 1.5)),
        ),
        const SizedBox(height: 20),
        PrimaryButton(post.applyUrl != null ? '신청 사이트로 이동' : '원문 공지에서 신청하기',
            trailing: LucideIcons.externalLink, onTap: onApply),
        const SizedBox(height: 9),
        SecondaryButton(
          completed: entry.applied,
          onTap: onToggleDone,
          child: entry.applied
              ? const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.check),
                  SizedBox(width: 8),
                  Text('신청 완료 (다시 누르면 해제)'),
                ])
              : const Text('신청 완료로 표시'),
        ),
      ],
    );
  }

  Widget _value(String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.5)),
      );
}

class _InfoRow extends StatelessWidget {
  final String label;
  final Widget child;
  final bool last;
  const _InfoRow({required this.label, required this.child, this.last = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 49),
      decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFEFF1F4)))),
      child: Row(children: [
        Text(label, style: const TextStyle(color: Color(0xFF8C939E), fontSize: 11)),
        const SizedBox(width: 14),
        Expanded(child: Align(alignment: Alignment.centerRight, child: child)),
      ]),
    );
  }
}

class _Eligibility extends StatelessWidget {
  final bool ok;
  final List<String> reasons;
  const _Eligibility({required this.ok, required this.reasons});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFEFFAF5) : const Color(0xFFFFFAF0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ok ? const Color(0xFFCBEADD) : const Color(0xFFF3DFB8)),
      ),
      child: Row(crossAxisAlignment: ok ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? const Color(0xFF26A875) : const Color(0xFFE3A53B)),
          child: Icon(ok ? LucideIcons.check : LucideIcons.info, size: 19, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ok ? '지원 자격을 모두 충족해요' : '몇 가지 조건은 직접 확인해 주세요',
                style: TextStyle(
                    color: ok ? const Color(0xFF147D55) : C.checkFg, fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            if (ok)
              const Text('입력한 내 정보와 공고 조건을 비교했어요.', style: TextStyle(color: Color(0xFF65927E), fontSize: 10))
            else
              for (final r in reasons)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('•  ', style: TextStyle(color: Color(0xFF8A6A35), fontSize: 11, height: 1.55)),
                    Expanded(
                        child: Text(r, style: const TextStyle(color: Color(0xFF8A6A35), fontSize: 11, height: 1.55))),
                  ]),
                ),
          ]),
        ),
      ]),
    );
  }
}

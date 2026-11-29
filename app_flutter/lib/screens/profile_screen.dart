// 프로필 입력 화면 — 입력한 정보는 이 기기 저장소에만 둔다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models.dart';
import '../regions.dart';
import '../theme.dart';
import 'widgets.dart';

class ProfileScreen extends StatefulWidget {
  final Profile? initial;
  final ValueChanged<Profile> onSave;
  final VoidCallback? onBack;
  const ProfileScreen({super.key, this.initial, required this.onSave, this.onBack});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late int grade;
  late final TextEditingController dept;
  late final TextEditingController gpa;
  late double scale;
  int? income;
  late Enrollment enrollment;
  late String sido;
  late String sigungu;
  String error = '';

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    grade = p?.grade ?? 1;
    dept = TextEditingController(text: p?.department ?? '');
    gpa = TextEditingController(text: p?.gpa == null ? '' : '${p!.gpa}');
    scale = p?.gpaScale ?? 4.5;
    income = p?.incomeLevel;
    enrollment = p?.enrollment ?? Enrollment.enrolled;
    sido = p?.sido ?? '';
    sigungu = p?.sigungu ?? '';
  }

  @override
  void dispose() {
    dept.dispose();
    gpa.dispose();
    super.dispose();
  }

  void _save() {
    double? g;
    final raw = gpa.text.trim();
    if (raw.isNotEmpty) {
      g = double.tryParse(raw);
      if (g == null || g < 0 || g > scale) {
        setState(() => error = '학점은 0 ~ $scale 사이 숫자로 입력해 주세요.');
        return;
      }
    }
    setState(() => error = '');
    FocusScope.of(context).unfocus();
    widget.onSave(Profile(
      grade: grade,
      department: dept.text.trim(),
      gpa: g,
      gpaScale: scale,
      incomeLevel: income,
      enrollment: enrollment,
      sido: sido,
      sigungu: sigungu,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final sigunguList = sigunguOf(sido);
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView(
        padding: screenPadding(context),
        children: [
          Row(children: [
            if (editing && widget.onBack != null)
              IconBox(LucideIcons.arrowLeft, tooltip: '목록으로 돌아가기', onTap: widget.onBack)
            else
              const TintBox(size: 42, radius: 13, iconSize: 22),
          ]),
          const SizedBox(height: 24),
          Text(editing ? '내 정보 수정' : '나만의 장학금 도우미',
              style: const TextStyle(color: C.primary, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: -0.12)),
          const SizedBox(height: 9),
          const Text.rich(
            TextSpan(children: [
              TextSpan(text: '놓치기 아까운 장학금,\n'),
              TextSpan(text: '딱 맞는 것만 알려드려요.', style: TextStyle(color: C.primary)),
            ]),
            style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.35),
          ),
          const SizedBox(height: 13),
          const Text('몇 가지 정보만 입력하면 지원 가능한 장학금을 마감 전에 찾아드릴게요.',
              style: TextStyle(color: C.sub, fontSize: 13, height: 1.65)),
          const SizedBox(height: 25),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: C.border),
              boxShadow: shadow(8, 28, const Color(0x0D283550)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // 좌우 칸은 라벨 한 줄 + 42px 입력칸으로 높이를 똑같이 맞춘다 (단차 방지)
              _Split(
                _Field('학년',
                    child: _Select<int>(
                      value: grade,
                      items: {for (var g = 1; g <= 4; g++) g: '$g학년', 5: '5학년 이상'},
                      onChanged: (v) => setState(() => grade = v),
                    )),
                _Field('학과', child: _Input(controller: dept, hint: '예: 경영학과')),
              ),
              const SizedBox(height: 15),
              _Split(
                _Field('직전 학기 학점',
                    optional: true,
                    child: _Input(
                      controller: gpa,
                      hint: '예: 3.6',
                      keyboard: const TextInputType.numberWithOptions(decimal: true),
                      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                    )),
                _Field('만점',
                    child: _Select<double>(
                      value: scale,
                      items: {4.5: '4.5 만점', 4.3: '4.3 만점'},
                      onChanged: (v) => setState(() => scale = v),
                    )),
              ),
              const SizedBox(height: 15),
              _Field('학자금 지원구간',
                  optional: true,
                  child: _Select<int?>(
                    value: income,
                    items: {null: '선택 안 함', for (var i = 0; i <= 10; i++) i: '$i구간'},
                    onChanged: (v) => setState(() => income = v),
                  )),
              const SizedBox(height: 15),
              _Field('재학 상태',
                  child: _Segmented(value: enrollment, onChanged: (v) => setState(() => enrollment = v))),
              const SizedBox(height: 15),
              _Split(
                _Field('거주지',
                    optional: true,
                    child: _Select<String>(
                      value: sido,
                      items: {'': '시·도', for (final s in kSido) s.name: s.name},
                      onChanged: (v) => setState(() {
                        sido = v;
                        sigungu = '';
                      }),
                    )),
                _Field('시·군·구',
                    optional: true,
                    child: _Select<String>(
                      value: sigungu,
                      items: {'': sigunguList.isEmpty ? '-' : '시·군·구', for (final g in sigunguList) g: g},
                      onChanged: sigunguList.isEmpty ? null : (v) => setState(() => sigungu = v),
                    )),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(2, 9, 2, 0),
                child: Text('지역 장학금(시·군·구 장학회 등)을 판정할 때만 써요.', style: TextStyle(color: C.faint, fontSize: 10)),
              ),
            ]),
          ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 12, 2, 0),
              child: Text(error, style: const TextStyle(color: C.urgentFg, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 16),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(LucideIcons.shieldCheck, size: 17, color: Color(0xFF6A8CE9)),
            SizedBox(width: 6),
            Text('입력한 정보는 이 기기에만 안전하게 저장돼요.', style: TextStyle(color: Color(0xFF8B929D), fontSize: 11)),
          ]),
          const SizedBox(height: 18),
          PrimaryButton(editing ? '저장하기' : '내 장학금 찾아보기', trailing: LucideIcons.chevronRight, onTap: _save),
        ],
      ),
    );
  }
}

/// 화면 공통 여백: 상태 바·내비게이션 바(safe area) + 프로토타입 여백
EdgeInsets screenPadding(BuildContext context) {
  final pad = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(20 + pad.left, 18 + pad.top, 20 + pad.right, 26 + pad.bottom);
}

class _Split extends StatelessWidget {
  final Widget left, right;
  const _Split(this.left, this.right);

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: left),
        const SizedBox(width: 11),
        Expanded(child: right),
      ]);
}

class _Field extends StatelessWidget {
  final String label;
  final bool optional;
  final Widget child;
  const _Field(this.label, {required this.child, this.optional = false});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text.rich(
        TextSpan(children: [
          TextSpan(text: label),
          if (optional)
            const TextSpan(text: '  선택', style: TextStyle(color: C.faint, fontSize: 10, fontWeight: FontWeight.w500)),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: C.label, fontSize: 12, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 7),
      child,
    ]);
  }
}

InputDecoration _decoration({String? hint}) => InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(color: C.faint, fontSize: 13),
      filled: true,
      fillColor: C.inputBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.inputBorder)),
      disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.inputBorder)),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.primary)),
    );

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  const _Input({required this.controller, required this.hint, this.keyboard, this.formatters});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 42,
        child: TextField(
          controller: controller,
          keyboardType: keyboard,
          inputFormatters: formatters,
          style: const TextStyle(color: C.inputText, fontSize: 13),
          decoration: _decoration(hint: hint),
        ),
      );
}

class _Select<T> extends StatelessWidget {
  final T value;
  final Map<T, String> items;
  final ValueChanged<T>? onChanged;
  const _Select({required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return SizedBox(
      height: 42,
      child: DropdownButtonFormField<T>(
        initialValue: items.containsKey(value) ? value : items.keys.first,
        key: ValueKey(Object.hash(value, items.length)),
        isExpanded: true,
        isDense: true,
        menuMaxHeight: 360,
        borderRadius: BorderRadius.circular(12),
        dropdownColor: Colors.white,
        icon: Icon(LucideIcons.chevronDown, size: 17, color: enabled ? const Color(0xFF808794) : C.chevron),
        style: TextStyle(color: enabled ? C.inputText : const Color(0xFFB0B6BF), fontSize: 13, fontFamily: 'Noto Sans KR'),
        decoration: _decoration().copyWith(contentPadding: const EdgeInsets.fromLTRB(12, 11, 11, 11)),
        items: [
          for (final e in items.entries)
            DropdownMenuItem<T>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: enabled ? (v) => onChanged!(v as T) : null,
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  final Enrollment value;
  final ValueChanged<Enrollment> onChanged;
  const _Segmented({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFF1F3F6), borderRadius: BorderRadius.circular(11)),
      child: Row(children: [
        for (final (i, e) in Enrollment.values.indexed) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(e),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: e == value ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: e == value ? shadow(2, 8, const Color(0x1A2D3A53)) : null,
                ),
                child: Text(e.label,
                    style: TextStyle(
                        color: e == value ? C.primary : const Color(0xFF7A818D),
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

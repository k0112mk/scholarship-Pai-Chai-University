// 자격 판정 — 폰 안에서만 돈다. 결과는 충족 / 확인 필요 / 미달.
//
// 원칙: 놓치는 것이 잘못 알리는 것보다 나쁘다.
// 그래서 조건이 "명백히" 안 맞을 때만 미달로 숨기고, 판단할 근거가 모자라면
// 확인 필요로 두어 목록과 알림에 남긴다. (app/src/match.ts와 같은 규칙)

import 'dart:math' as math;

import 'models.dart';
import 'regions.dart';

MatchResult evaluate(Post post, Profile profile) {
  final req = post.requirements;
  final fails = <String>[];
  final checks = <String>[];

  // 1. 학년: 목록에 학생 학년이 없으면 미달.
  //    단 "5학년 이상"은 공고가 4학년까지만 적어도 마지막 학년을 뜻할 수 있어 확인 필요로 둔다.
  final grades = req.grades;
  if (grades != null && grades.isNotEmpty && !grades.contains(profile.grade)) {
    if (profile.grade >= 5 && grades.reduce(math.max) >= 4) {
      checks.add('대상 학년(${formatGrades(grades)})에 5학년 이상이 포함되는지 확인이 필요해요');
    } else {
      fails.add('대상 학년이 ${formatGrades(grades)}이에요');
    }
  }

  // 2. 학과: 꼬리("학과/학부/과/전공")와 공백을 떼고 서로 포함 관계면 같은 학과로 본다.
  //    "공과대학", "이공계열"처럼 묶음 이름은 학과 이름만으로 판단할 수 없어 확인 필요.
  final depts = (req.departments ?? const <String>[]).where((d) => d.isNotEmpty && !_isAllDepartments(d)).toList();
  if (depts.isNotEmpty) {
    final mine = normDept(profile.department);
    if (mine.isEmpty) {
      checks.add('대상 학과가 정해져 있어요 — 프로필에 학과를 입력하면 판정할 수 있어요');
    } else if (!depts.any((d) => _sameDept(normDept(d), mine))) {
      if (depts.any(_isDeptGroup)) {
        checks.add('대상(${depts.join(', ')})에 내 학과가 포함되는지 확인이 필요해요');
      } else {
        fails.add('대상 학과가 ${depts.join(', ')}이에요');
      }
    }
  }

  // 3. 재학 상태
  final enr = req.enrollment;
  if (enr != null) {
    final r = judgeEnrollment(enr, profile.enrollment);
    if (r == Judge.fail) fails.add('재학 상태 조건이 "$enr"이에요');
    if (r == Judge.check) checks.add('재학 상태 조건 "$enr" 확인이 필요해요');
  }

  // 4. 학점: 공고 만점(4.5·4.3·100 등 어떤 값이든)과 학생 만점이 다르면
  //    "학생 학점 / 학생 만점 × 공고 만점"으로 바꿔 비교한다 (예: 3.8/4.5 → 100점 만점 84.4점).
  final minGpa = req.minGpa;
  if (minGpa != null && minGpa > 0) {
    final scale = gpaScaleOf(minGpa, req.gpaScale);
    if (scale == null) {
      // 만점이 0·음수이거나 최소 학점이 만점보다 큰 경우: 추출이 잘못됐을 수 있어 미달로 숨기지 않는다
      checks.add('학점 조건(${fmtNum(minGpa)})의 기준을 공고에서 확인해 주세요');
    } else if (profile.gpa == null) {
      checks.add('최소 학점 ${fmtNum(minGpa)}(${fmtNum(scale)} 만점) 조건이 있어요 — 프로필에 학점을 입력하면 판정할 수 있어요');
    } else if (convertGpa(profile.gpa!, profile.gpaScale, scale) + 1e-9 < minGpa) {
      fails.add('최소 학점이 ${fmtNum(minGpa)}(${fmtNum(scale)} 만점)이에요');
    }
  }

  // 5. 소득: 학자금 지원구간이 상한보다 높으면 미달, 학생이 고르지 않았으면 확인 필요.
  final maxIncome = req.maxIncomeLevel;
  if (maxIncome != null) {
    if (profile.incomeLevel == null) {
      checks.add('학자금 지원구간 $maxIncome구간 이하 조건이 있어요');
    } else if (profile.incomeLevel! > maxIncome) {
      fails.add('학자금 지원구간 $maxIncome구간 이하만 지원할 수 있어요');
    }
  }

  // 6. 지역 (지자체 장학금)
  final res = req.residence;
  if (res != null) {
    final r = judgeResidence(res, profile);
    if (r == Judge.fail) fails.add('지역 조건: $res');
    if (r == Judge.check) checks.add('지역 조건 확인 필요: $res');
  }

  // 7. 기계가 비교할 수 없는 조건, 추출 단계에서 의심스러웠던 공고
  if (req.freeText != null) checks.add('기타 조건: ${req.freeText}');
  if (post.status == '확인 필요') {
    final why = post.issues.isNotEmpty ? post.issues.join(', ') : '공고 내용 일부를 자동으로 읽지 못했어요';
    checks.add('공고 확인 필요: $why');
  }

  // 8. 하나라도 미달이면 미달, 아니면 확인할 것이 있을 때 확인 필요
  if (fails.isNotEmpty) return MatchResult(Verdict.fail, fails);
  if (checks.isNotEmpty) return MatchResult(Verdict.check, checks);
  return const MatchResult(Verdict.ok, []);
}

/// 3.0 → "3", 3.5 → "3.5" (공고에 적힌 모양 그대로 보이게)
String fmtNum(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

// ---------- 학년 ----------
String formatGrades(List<int> grades) {
  final g = grades.toSet().toList()..sort();
  var consecutive = true;
  for (var i = 1; i < g.length; i++) {
    if (g[i] != g[i - 1] + 1) consecutive = false;
  }
  if (g.length >= 2 && consecutive) return '${g.first}~${g.last}학년';
  return '${g.join('·')}학년';
}

// ---------- 학과 ----------
/// "경영학과"→"경영학", "경영학부"→"경영학"
String normDept(String name) => name.replaceAll(RegExp(r'\s+'), '').replaceFirst(RegExp(r'(학부|전공|과)$'), '');

bool _sameDept(String a, String b) => a.isNotEmpty && b.isNotEmpty && (a.contains(b) || b.contains(a));

bool _isAllDepartments(String d) => RegExp(r'^(전체|전\s*학과|모든\s*학과|전공\s*무관|제한\s*없음)').hasMatch(d.trim());

bool _isDeptGroup(String d) => RegExp(r'(대학|계열|단과|분야)$').hasMatch(d.replaceAll(RegExp(r'\s+'), ''));

// ---------- 재학 상태 ----------
enum Judge { ok, check, fail }

/// 조건 글이 자유 문장이므로 "명백히 다른 경우"만 미달로 본다.
Judge judgeEnrollment(String cond, Enrollment mine) {
  final c = cond.replaceAll(RegExp(r'\s+'), '');
  bool excludes(String word) => RegExp('$word[^,.·/]*(제외|불가|안됨)').hasMatch(c);
  final saysEnrolled = RegExp(r'재학|등록(생|자)').hasMatch(c); // "정규학기 등록자"도 재학생이다
  final saysLeave = c.contains('휴학') && !excludes('휴학');
  final saysGrad = c.contains('졸업') && !excludes('졸업');
  final saysFresh = c.contains('신입');

  switch (mine) {
    case Enrollment.leave:
      if (saysLeave) return Judge.ok;
      if (excludes('휴학')) return Judge.fail;
      if (saysEnrolled || saysGrad) return Judge.fail; // 예: 조건 "재학생", 학생 "휴학"
      return Judge.check;
    case Enrollment.graduating:
      if (excludes('졸업')) return Judge.fail;
      if (saysGrad || saysEnrolled) return Judge.ok; // 졸업예정자도 마지막 학기 재학생이다
      if (saysLeave) return Judge.fail;
      return Judge.check;
    case Enrollment.enrolled:
      if (saysEnrolled) return Judge.ok;
      if (saysFresh) return Judge.check; // 신입생 대상: 1학년이면 해당될 수 있다
      if (saysLeave || saysGrad) return Judge.fail; // 휴학생·졸업(예정)자만 대상
      return Judge.check;
  }
}

// ---------- 지역 ----------
class Place {
  final String sido;
  final String? sigungu;
  const Place(this.sido, this.sigungu);

  @override
  bool operator ==(Object other) => other is Place && other.sido == sido && other.sigungu == sigungu;
  @override
  int get hashCode => Object.hash(sido, sigungu);
  @override
  String toString() => 'Place($sido, $sigungu)';
}

final _hangul = RegExp(r'[가-힣]');
final _sidoSuffix = RegExp(r'^(특별자치시|특별자치도|특별시|광역시|도|시)');

bool _isHangulAt(String s, int i) => i >= 0 && i < s.length && _hangul.hasMatch(s[i]);

/// 조건 글에서 시·도와 시·군·구를 찾는다. 동음 지명(중구·고성군 등)은 같이 적힌 시·도로 좁힌다.
List<Place> findPlaces(String text) {
  var rest = text;
  final sidos = <String>{};
  // (1) 시·도: 정식 이름 → 짧은 이름 순. 찾은 부분은 지워서 "서울시강남구" 같은 붙여 쓰기도 처리한다.
  for (final s in kSido) {
    if (rest.contains(s.name)) {
      sidos.add(s.name);
      rest = rest.split(s.name).join(' ');
    }
  }
  for (final s in kSido) {
    for (final alias in s.aliases) {
      var idx = rest.indexOf(alias);
      while (idx >= 0) {
        final after = rest.substring(idx + alias.length);
        final suffix = _sidoSuffix.firstMatch(after)?.group(0) ?? '';
        // "대전 거주", "대전시", "제주도"는 지명, "경남대학교"·"세종대왕"은 지명이 아님
        final ok = !_isHangulAt(rest, idx - 1) && (suffix.isNotEmpty || !_isHangulAt(after, 0));
        if (ok) {
          // "광주시"는 광주광역시일 수도, 경기도 광주시일 수도 있어 시·군·구 검사용으로 남겨 둔다
          final keepForSigungu = alias == '광주' && suffix == '시';
          sidos.add(s.name);
          if (!keepForSigungu) {
            rest = rest.substring(0, idx) + ' ' * (alias.length + suffix.length) + after.substring(suffix.length);
          }
        }
        idx = rest.indexOf(alias, idx + 1);
      }
    }
  }
  // (2) 시·군·구: 앞 글자가 한글이 아니어야 한다 ("강남구" 안의 "남구"를 잘못 잡지 않게)
  final found = <Place>[];
  final names = <String>{for (final s in kSido) ...s.sigungu};
  for (final name in names) {
    var idx = rest.indexOf(name);
    var hit = false;
    while (idx >= 0 && !hit) {
      if (!_isHangulAt(rest, idx - 1)) hit = true;
      idx = rest.indexOf(name, idx + 1);
    }
    if (!hit) continue;
    final owners = [for (final s in kSido) if (s.sigungu.contains(name)) s.name];
    final narrowed = owners.where(sidos.contains).toList();
    for (final o in narrowed.isNotEmpty ? narrowed : owners) {
      found.add(Place(o, name));
    }
  }
  // 시·군·구 없이 시·도만 적힌 경우
  for (final s in sidos) {
    if (!found.any((p) => p.sido == s)) found.add(Place(s, null));
  }
  return found;
}

Judge judgeResidence(String cond, Profile profile) {
  // "대전 외 지역", "○○ 제외"처럼 빼는 조건은 글자 대조로 판단하기 위험하다
  if (RegExp(r'(제외|이외|외\s*지역|타\s*지역)').hasMatch(cond)) return Judge.check;
  final places = findPlaces(cond);
  if (places.isEmpty) return Judge.check; // 지명을 못 찾음
  if (profile.sido.isEmpty) return Judge.check; // 학생이 거주지를 안 넣음

  final sameSido = places.where((p) => p.sido == profile.sido).toList();
  if (sameSido.isEmpty) return Judge.fail; // 지명이 있는데 하나도 안 맞음
  if (sameSido.any((p) => p.sigungu == null)) return Judge.ok; // 시·도 전체가 대상
  if (profile.sigungu.isEmpty) return Judge.check; // 시·군·구까지 봐야 하는데 학생이 시·도만 넣음
  return sameSido.any((p) => p.sigungu == profile.sigungu) ? Judge.ok : Judge.fail;
}

// ---------- 학점 ----------
/// 공고의 학점 만점. 비교할 수 없으면(애매하면) null → 호출 쪽에서 "확인 필요".
/// gpa_scale이 있으면 그 값(4.5·4.3·100 등), 없으면 min_gpa가 5 이하면 4.5, 5 초과면 100.
double? gpaScaleOf(double minGpa, double? gpaScale) {
  final scale = gpaScale ?? (minGpa <= 5 ? 4.5 : 100.0);
  if (!scale.isFinite || scale <= 0 || minGpa > scale) return null;
  return scale;
}

/// 학생 학점을 공고 만점 기준으로 바꾼다: 학생 학점 / 학생 만점 × 공고 만점
double convertGpa(double gpa, double fromScale, double toScale) =>
    fromScale == toScale ? gpa : gpa / fromScale * toScale;

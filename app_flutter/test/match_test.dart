// 자격 판정 규칙 시험 — CLAUDE.md 단계 2 "자격 판정" 1~8번을 그대로 확인한다.
// (app/src/match.test.ts와 같은 사례)
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarship_alarm/match.dart';
import 'package:scholarship_alarm/models.dart';

import 'fixtures.dart';

String v(Requirements req, [Profile Function(Profile p)? prof, Post Function(Post p)? edit]) =>
    evaluate(post(req, edit), prof == null ? me : prof(me)).verdict.label;

void main() {
  test('조건이 없으면 충족', () {
    final r = evaluate(post(), me);
    expect(r.verdict, Verdict.ok);
    expect(r.reasons, isEmpty);
  });

  test('1. 학년 목록에 학생 학년이 없으면 미달', () {
    expect(v(const Requirements(grades: [2, 3, 4])), '충족');
    expect(v(const Requirements(grades: [1, 2])), '미달');
    expect(v(const Requirements(grades: [3]), (p) => p.copyWith(grade: 4)), '미달');
    expect(v(const Requirements(grades: [2, 3, 4]), (p) => p.copyWith(grade: 5)), '확인 필요'); // 5학년 이상은 마지막 학년일 수 있음
    expect(v(const Requirements(grades: [1, 2]), (p) => p.copyWith(grade: 5)), '미달');
  });

  test('2. 학과는 공백·학과/학부/과 꼬리를 떼고 서로 포함 관계로 비교', () {
    expect(normDept(' 컴퓨터 공학과 '), '컴퓨터공학');
    expect(v(const Requirements(departments: ['컴퓨터공학부'])), '충족');
    expect(v(const Requirements(departments: ['컴퓨터공학'])), '충족');
    expect(v(const Requirements(departments: ['공학'])), '충족'); // 포함 관계
    expect(v(const Requirements(departments: ['간호학과', '유아교육과'])), '미달');
    expect(v(const Requirements(departments: ['전체'])), '충족');
    expect(v(const Requirements(departments: ['공과대학'])), '확인 필요'); // 묶음 이름은 판단 불가
    expect(v(const Requirements(departments: ['간호학과']), (p) => p.copyWith(department: '')), '확인 필요');
  });

  test('3. 재학 상태가 명백히 다르면 미달, 애매하면 확인 필요', () {
    Profile leave(Profile p) => p.copyWith(enrollment: Enrollment.leave);
    Profile grad(Profile p) => p.copyWith(enrollment: Enrollment.graduating);
    expect(v(const Requirements(enrollment: '재학생')), '충족');
    expect(v(const Requirements(enrollment: '재학생'), leave), '미달');
    expect(v(const Requirements(enrollment: '재학생 및 휴학생'), leave), '충족');
    expect(v(const Requirements(enrollment: '재학생(휴학생 제외)'), leave), '미달');
    expect(v(const Requirements(enrollment: '졸업예정자')), '미달');
    expect(v(const Requirements(enrollment: '졸업예정자'), grad), '충족');
    expect(v(const Requirements(enrollment: '재학생'), grad), '충족');
    expect(v(const Requirements(enrollment: '정규학기 등록자')), '충족');
    expect(v(const Requirements(enrollment: '신입생')), '확인 필요');
    expect(judgeEnrollment('만 30세 미만', Enrollment.enrolled), Judge.check);
  });

  test('4. 학점: 없으면 확인 필요, 만점이 다르면 비율 환산, 모자라면 미달', () {
    expect(v(const Requirements(minGpa: 3.5, gpaScale: 4.5)), '충족');
    expect(v(const Requirements(minGpa: 3.5, gpaScale: 4.5), (p) => p.copyWith(gpa: null)), '확인 필요');
    expect(v(const Requirements(minGpa: 3.7, gpaScale: 4.5)), '미달');
    // 3.4/4.3 = 0.791 ≥ 3.5/4.5 = 0.778 → 충족, 3.3/4.3 = 0.767 → 미달
    expect(v(const Requirements(minGpa: 3.5, gpaScale: 4.5), (p) => p.copyWith(gpa: 3.4, gpaScale: 4.3)), '충족');
    expect(v(const Requirements(minGpa: 3.5, gpaScale: 4.5), (p) => p.copyWith(gpa: 3.3, gpaScale: 4.3)), '미달');
    expect(v(const Requirements(minGpa: 3.6, gpaScale: 4.5)), '충족'); // 같으면 통과
    // 공고 만점이 무엇이든 환산: 3.6/4.5 × 100 = 80점
    expect(v(const Requirements(minGpa: 70, gpaScale: 100)), '충족');
    expect(v(const Requirements(minGpa: 85, gpaScale: 100)), '미달');
    expect(v(const Requirements(minGpa: 70, gpaScale: 100), (p) => p.copyWith(gpa: null)), '확인 필요');
    expect(v(const Requirements(minGpa: 3.5, gpaScale: 4.3)), '미달'); // 3.6/4.5×4.3 = 3.44
    // 만점이 없으면 5 이하는 4.5, 5 초과는 100 만점
    expect(v(const Requirements(minGpa: 60)), '충족');
    expect(v(const Requirements(minGpa: 85)), '미달');
    // 환산이 애매하면 확인 필요
    expect(v(const Requirements(minGpa: 80, gpaScale: 4.5)), '확인 필요');
    expect(v(const Requirements(minGpa: 4.8)), '확인 필요');
  });

  test('5. 소득: 선택 안 했으면 확인 필요, 넘으면 미달', () {
    expect(v(const Requirements(maxIncomeLevel: 8)), '충족');
    expect(v(const Requirements(maxIncomeLevel: 8), (p) => p.copyWith(incomeLevel: null)), '확인 필요');
    expect(v(const Requirements(maxIncomeLevel: 4)), '미달');
    expect(v(const Requirements(maxIncomeLevel: 5)), '충족');
  });

  test('6. 지역: 맞으면 통과, 지명이 있는데 안 맞으면 미달, 모르면 확인 필요', () {
    expect(v(const Requirements(residence: '본인 또는 부모가 대전 1년 이상 거주')), '충족');
    expect(v(const Requirements(residence: '대전광역시 서구 거주자')), '충족');
    expect(v(const Requirements(residence: '대전광역시 유성구 거주자')), '미달');
    expect(v(const Requirements(residence: '공고일 기준 3년 이상 통영시 거주')), '미달');
    expect(
        v(const Requirements(residence: '공고일 기준 3년 이상 통영시 거주'),
            (p) => p.copyWith(sido: '경상남도', sigungu: '통영시')),
        '충족');
    expect(v(const Requirements(residence: '통영시 거주'), (p) => p.copyWith(sido: '경상남도', sigungu: '')), '확인 필요');
    expect(v(const Requirements(residence: '대전 거주'), (p) => p.copyWith(sido: '', sigungu: '')), '확인 필요'); // 거주지 안 넣음
    expect(v(const Requirements(residence: '관내 고등학교 졸업자')), '확인 필요'); // 지명 없음
    expect(v(const Requirements(residence: '대전 외 지역 출신')), '확인 필요'); // 빼는 조건은 판단 보류
  });

  test('6. 지명 찾기: 붙여 쓰기, 동음 지명, 지명이 아닌 단어', () {
    expect(findPlaces('서울시강남구 거주'), [const Place('서울특별시', '강남구')]);
    expect(findPlaces('대전 중구'), [const Place('대전광역시', '중구')]);
    expect(findPlaces('경남대학교 재학생'), isEmpty); // "경남"이 지명이 아님
    expect(findPlaces('강원도 고성군'), [const Place('강원특별자치도', '고성군')]);
    expect(findPlaces('고성군 거주').map((p) => p.sido).toList()..sort(), ['강원특별자치도', '경상남도']);
  });

  test('7. 기타 조건이 있거나 공고가 확인 필요면 확인 필요 (이유 포함)', () {
    final r = evaluate(post(const Requirements(freeText: 'TOEIC 900점 이상')), me);
    expect(r.verdict, Verdict.check);
    expect(r.reasons.first, contains('TOEIC 900점 이상'));
    final s = evaluate(post(const Requirements(), (p) => p.copyWith(status: '확인 필요', issues: ['마감일 없음'])), me);
    expect(s.verdict, Verdict.check);
    expect(s.reasons.first, contains('마감일 없음'));
  });

  test('8. 미달이 하나라도 있으면 미달, 확인 표시만 있으면 확인 필요', () {
    expect(v(const Requirements(grades: [1], freeText: '기타')), '미달');
    expect(v(const Requirements(minGpa: 3.0, maxIncomeLevel: 8), (p) => p.copyWith(gpa: null, incomeLevel: null)),
        '확인 필요');
  });
}

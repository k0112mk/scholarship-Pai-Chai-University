// 시험용 가짜 장학금·프로필 (app/src/test-fixtures.ts와 같은 값)
import 'package:scholarship_alarm/models.dart';

Post post([Requirements req = const Requirements(), Post Function(Post p)? edit]) {
  final p = Post(
    id: 'a1b2c3d4e5',
    updatedAt: '2026-11-28T18:05:00+09:00',
    name: '교내장학금',
    organizer: '배재대학교',
    applyStart: '2026-12-01',
    applyEnd: '2026-12-28',
    sourceUrl: 'https://www.pcu.ac.kr/kor/article/scholarship/1',
    source: 'pcu',
    postTitle: '공지',
    postedAt: '2026-11-27',
    amount: '100만원',
    requirements: req,
  );
  return edit == null ? p : edit(p);
}

const me = Profile(
  grade: 3,
  department: '컴퓨터공학과',
  gpa: 3.6,
  gpaScale: 4.5,
  incomeLevel: 5,
  enrollment: Enrollment.enrolled,
  sido: '대전광역시',
  sigungu: '서구',
);

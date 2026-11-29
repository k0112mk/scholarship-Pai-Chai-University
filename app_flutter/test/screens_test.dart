// 화면 시험: 좁은 폰(360×780)에서 넘침 없이 그려지고, 버튼이 제 일을 하는지 확인한다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholarship_alarm/core.dart';
import 'package:scholarship_alarm/match.dart';
import 'package:scholarship_alarm/models.dart';
import 'package:scholarship_alarm/screens/detail_screen.dart';
import 'package:scholarship_alarm/screens/list_screen.dart';
import 'package:scholarship_alarm/screens/profile_screen.dart';
import 'package:scholarship_alarm/theme.dart';

import 'fixtures.dart';

Future<void> pumpScreen(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(360, 780);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: child)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('프로필: 학점이 만점보다 크면 오류, 고치면 저장', (t) async {
    Profile? saved;
    await pumpScreen(t, ProfileScreen(onSave: (p) => saved = p));
    await t.enterText(find.byType(TextField).at(0), ' 경영학과 ');
    await t.enterText(find.byType(TextField).at(1), '4.8');
    await t.scrollUntilVisible(find.text('내 장학금 찾아보기'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('내 장학금 찾아보기'));
    await t.pump();
    expect(find.textContaining('학점은 0 ~ 4.5 사이'), findsOneWidget);
    expect(saved, isNull);

    await t.enterText(find.byType(TextField).at(1), '3.9');
    await t.tap(find.text('내 장학금 찾아보기'));
    await t.pump();
    expect(saved?.department, '경영학과');
    expect(saved?.gpa, 3.9);
    expect(saved?.enrollment, Enrollment.enrolled);
  });

  testWidgets('프로필: 좌우 칸(학년·학과)의 입력칸 높이와 위치가 같다', (t) async {
    await pumpScreen(t, ProfileScreen(onSave: (_) {}));
    final grade = t.getRect(find.byType(DropdownButtonFormField<int>).first);
    final dept = t.getRect(find.byType(TextField).first);
    expect(grade.top, dept.top);
    expect(grade.height, dept.height);
  });

  testWidgets('목록: 요약 숫자는 신청 완료를 뺀 수, 숨긴 건수 안내', (t) async {
    final a = post(const Requirements(), (p) => p.copyWith(id: 'a', name: '희망장학금'));
    final b = post(const Requirements(freeText: '기타'), (p) => p.copyWith(id: 'b', name: '나눔장학금'));
    String? opened;
    await pumpScreen(
      t,
      ListScreen(
        entries: [
          Entry(a, evaluate(a, me), 3, false),
          Entry(b, evaluate(b, me), 10, true),
        ],
        hiddenCount: 2,
        generatedAt: null,
        syncState: SyncState.idle,
        hasData: true,
        onSelect: (id) => opened = id,
        onEditProfile: () {},
        onRefresh: () async {},
      ),
    );
    expect(find.textContaining('1'), findsWidgets);
    expect(find.text('신청 완료'), findsOneWidget);
    expect(find.text('자격 조건이 맞지 않는 2건은 숨겼어요.'), findsOneWidget);
    await t.tap(find.text('희망장학금'));
    expect(opened, 'a');
  });

  testWidgets('상세: 확인 필요 이유와 버튼 문구', (t) async {
    final p = post(const Requirements(minGpa: 3.0, gpaScale: 4.5, freeText: 'TOEIC 800 이상'));
    var toggled = 0;
    await pumpScreen(
      t,
      DetailScreen(
        entry: Entry(p, evaluate(p, me.copyWith(gpa: null)), 7, false),
        onBack: () {},
        onApply: () {},
        onOpenSource: () {},
        onToggleDone: () => toggled++,
      ),
    );
    expect(find.text('몇 가지 조건은 직접 확인해 주세요'), findsOneWidget);
    expect(find.textContaining('기타 조건: TOEIC 800 이상'), findsOneWidget);
    expect(find.text('3 이상 (4.5 만점)'), findsOneWidget);
    await t.scrollUntilVisible(find.text('신청 완료로 표시'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('원문 공지에서 신청하기'), findsOneWidget); // apply_url이 없으면 원문으로
    await t.tap(find.text('신청 완료로 표시'));
    expect(toggled, 1);
  });
}

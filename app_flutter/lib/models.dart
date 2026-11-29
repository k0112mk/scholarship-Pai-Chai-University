// posts.json 형식 (crawler/scholarship_crawler/build.py가 만든다)과 학생 프로필.

class Requirements {
  final List<int>? grades;
  final double? minGpa;
  final double? gpaScale;
  final int? maxIncomeLevel;
  final List<String>? departments;
  final String? enrollment;
  final String? residence;
  final String? freeText;

  const Requirements({
    this.grades,
    this.minGpa,
    this.gpaScale,
    this.maxIncomeLevel,
    this.departments,
    this.enrollment,
    this.residence,
    this.freeText,
  });

  factory Requirements.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const Requirements();
    return Requirements(
      grades: (j['grades'] as List?)?.map((e) => (e as num).toInt()).toList(),
      minGpa: (j['min_gpa'] as num?)?.toDouble(),
      gpaScale: (j['gpa_scale'] as num?)?.toDouble(),
      maxIncomeLevel: (j['max_income_level'] as num?)?.toInt(),
      departments: (j['departments'] as List?)?.map((e) => '$e').toList(),
      enrollment: _str(j['enrollment']),
      residence: _str(j['residence']),
      freeText: _str(j['free_text']),
    );
  }

  Requirements copyWith({
    List<int>? grades,
    double? minGpa,
    double? gpaScale,
    int? maxIncomeLevel,
    List<String>? departments,
    String? enrollment,
    String? residence,
    String? freeText,
  }) =>
      Requirements(
        grades: grades ?? this.grades,
        minGpa: minGpa ?? this.minGpa,
        gpaScale: gpaScale ?? this.gpaScale,
        maxIncomeLevel: maxIncomeLevel ?? this.maxIncomeLevel,
        departments: departments ?? this.departments,
        enrollment: enrollment ?? this.enrollment,
        residence: residence ?? this.residence,
        freeText: freeText ?? this.freeText,
      );
}

/// 빈 문자열은 "조건 없음"으로 본다
String? _str(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

class Post {
  final String id;
  final String updatedAt;
  final bool deleted;
  final String status; // "정상" | "확인 필요"
  final List<String> issues;
  final String name;
  final String organizer;
  final String? applyStart;
  final String? applyEnd;
  final String? applyUrl;
  final String sourceUrl;
  final String source;
  final String postTitle;
  final String? postedAt;
  final String? amount;
  final List<String> documents;
  final Requirements requirements;

  const Post({
    required this.id,
    this.updatedAt = '',
    this.deleted = false,
    this.status = '정상',
    this.issues = const [],
    required this.name,
    this.organizer = '',
    this.applyStart,
    this.applyEnd,
    this.applyUrl,
    this.sourceUrl = '',
    this.source = '',
    this.postTitle = '',
    this.postedAt,
    this.amount,
    this.documents = const [],
    this.requirements = const Requirements(),
  });

  factory Post.fromJson(Map<String, dynamic> j) => Post(
        id: '${j['id']}',
        updatedAt: '${j['updated_at'] ?? ''}',
        deleted: j['deleted'] == true,
        status: '${j['status'] ?? '정상'}',
        issues: ((j['issues'] as List?) ?? const []).map((e) => '$e').toList(),
        name: '${j['name'] ?? ''}',
        organizer: '${j['organizer'] ?? ''}',
        applyStart: _str(j['apply_start']),
        applyEnd: _str(j['apply_end']),
        applyUrl: _str(j['apply_url']),
        sourceUrl: '${j['source_url'] ?? ''}',
        source: '${j['source'] ?? ''}',
        postTitle: '${j['post_title'] ?? ''}',
        postedAt: _str(j['posted_at']),
        amount: _str(j['amount']),
        documents: ((j['documents'] as List?) ?? const []).map((e) => '$e').toList(),
        requirements: Requirements.fromJson(j['requirements'] as Map<String, dynamic>?),
      );

  Post copyWith({
    String? id,
    bool? deleted,
    String? status,
    List<String>? issues,
    String? name,
    String? applyEnd,
    bool clearApplyEnd = false,
    Requirements? requirements,
  }) =>
      Post(
        id: id ?? this.id,
        updatedAt: updatedAt,
        deleted: deleted ?? this.deleted,
        status: status ?? this.status,
        issues: issues ?? this.issues,
        name: name ?? this.name,
        organizer: organizer,
        applyStart: applyStart,
        applyEnd: clearApplyEnd ? null : (applyEnd ?? this.applyEnd),
        applyUrl: applyUrl,
        sourceUrl: sourceUrl,
        source: source,
        postTitle: postTitle,
        postedAt: postedAt,
        amount: amount,
        documents: documents,
        requirements: requirements ?? this.requirements,
      );
}

class PostsFile {
  final int version;
  final String generatedAt;
  final List<Post> posts;

  const PostsFile({required this.version, required this.generatedAt, required this.posts});

  /// 형식이 맞지 않으면 null (알 수 없는 버전·깨진 파일은 쓰지 않는다)
  static PostsFile? tryParse(Object? j) {
    if (j is! Map<String, dynamic> || j['version'] != 1 || j['posts'] is! List) return null;
    try {
      return PostsFile(
        version: 1,
        generatedAt: '${j['generated_at'] ?? ''}',
        posts: (j['posts'] as List).whereType<Map<String, dynamic>>().map(Post.fromJson).toList(),
      );
    } catch (_) {
      return null;
    }
  }
}

// ---------- 학생 프로필: 이 기기 저장소에만 둔다 (서버·분석 도구로 보내지 않음) ----------

enum Enrollment {
  enrolled('재학'),
  leave('휴학'),
  graduating('졸업예정');

  final String label;
  const Enrollment(this.label);

  static Enrollment fromLabel(String? s) =>
      Enrollment.values.firstWhere((e) => e.label == s, orElse: () => Enrollment.enrolled);
}

class Profile {
  final int grade; // 1~4, 5는 "5학년 이상"
  final String department;
  final double? gpa;
  final double gpaScale; // 4.5 또는 4.3
  final int? incomeLevel; // 학자금 지원구간 0~10, null = 선택 안 함
  final Enrollment enrollment;
  final String sido; // 시·도 정식 이름, "" = 선택 안 함
  final String sigungu; // 시·군·구 이름, "" = 선택 안 함

  const Profile({
    required this.grade,
    this.department = '',
    this.gpa,
    this.gpaScale = 4.5,
    this.incomeLevel,
    this.enrollment = Enrollment.enrolled,
    this.sido = '',
    this.sigungu = '',
  });

  // copyWith의 null 지정용 표시
  static const _keep = Object();

  Profile copyWith({
    int? grade,
    String? department,
    Object? gpa = _keep,
    double? gpaScale,
    Object? incomeLevel = _keep,
    Enrollment? enrollment,
    String? sido,
    String? sigungu,
  }) =>
      Profile(
        grade: grade ?? this.grade,
        department: department ?? this.department,
        gpa: identical(gpa, _keep) ? this.gpa : gpa as double?,
        gpaScale: gpaScale ?? this.gpaScale,
        incomeLevel: identical(incomeLevel, _keep) ? this.incomeLevel : incomeLevel as int?,
        enrollment: enrollment ?? this.enrollment,
        sido: sido ?? this.sido,
        sigungu: sigungu ?? this.sigungu,
      );

  Map<String, dynamic> toJson() => {
        'grade': grade,
        'department': department,
        'gpa': gpa,
        'gpaScale': gpaScale,
        'incomeLevel': incomeLevel,
        'enrollment': enrollment.label,
        'sido': sido,
        'sigungu': sigungu,
      };

  static Profile? tryParse(Object? j) {
    if (j is! Map<String, dynamic> || j['grade'] is! num) return null;
    return Profile(
      grade: (j['grade'] as num).toInt(),
      department: '${j['department'] ?? ''}',
      gpa: (j['gpa'] as num?)?.toDouble(),
      gpaScale: (j['gpaScale'] as num?)?.toDouble() == 4.3 ? 4.3 : 4.5,
      incomeLevel: (j['incomeLevel'] as num?)?.toInt(),
      enrollment: Enrollment.fromLabel(j['enrollment'] as String?),
      sido: '${j['sido'] ?? ''}',
      sigungu: '${j['sigungu'] ?? ''}',
    );
  }
}

enum Verdict {
  ok('충족'),
  check('확인 필요'),
  fail('미달');

  final String label;
  const Verdict(this.label);
}

class MatchResult {
  final Verdict verdict;

  /// 확인 필요·미달인 이유 (상세 화면 자격 카드에 그대로 보여 준다)
  final List<String> reasons;
  const MatchResult(this.verdict, this.reasons);
}

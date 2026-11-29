// 앱 뼈대: 저장소 읽기 → 화면 고르기 → 동기화, 그리고 알림·뒤로 가기·앱 복귀 처리.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core.dart';
import 'match.dart';
import 'models.dart';
import 'notify.dart';
import 'screens/detail_screen.dart';
import 'screens/list_screen.dart';
import 'screens/profile_screen.dart';
import 'storage.dart';
import 'sync.dart';
import 'theme.dart';

class ScholarshipApp extends StatelessWidget {
  const ScholarshipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '장학알림',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ko'),
      home: const _PhoneFrame(child: Home()),
    );
  }
}

/// 넓은 브라우저(웹 미리보기)에서는 폰 크기 틀 안에 보여 준다. 폰에서는 전체 화면.
class _PhoneFrame extends StatelessWidget {
  final Widget child;
  const _PhoneFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (!kIsWeb || size.width < 760) return child;
    final h = size.height - 48 < 844 ? size.height - 48 : 844.0;
    return ColoredBox(
      color: C.canvas,
      child: Center(
        child: Container(
          width: 390,
          height: h,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: C.bg,
            borderRadius: BorderRadius.circular(48),
            border: Border.all(color: const Color(0xFF171A21), width: 7),
            boxShadow: shadow(50, 100, const Color(0x3820293D)),
          ),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: Size(376, h - 14), padding: const EdgeInsets.only(top: 35)),
            child: child,
          ),
        ),
      ),
    );
  }
}

enum _Screen { profile, list, detail }

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool booted = false;
  Profile? profile;
  PostsFile? file;
  Set<String> applied = {};
  SyncState syncState = SyncState.idle;
  _Screen screen = _Screen.profile;
  String? selectedId;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: _onResume);
    _boot();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  // 시작: 기기 저장소 → 화면 → 동기화 (앱을 열 때마다)
  Future<void> _boot() async {
    final p = Profile.tryParse(await Store.loadJson(K.profile));
    final a = await Store.loadList(K.applied) ?? const <String>[];
    final cached = await loadCached();
    setState(() {
      profile = p;
      applied = a.toSet();
      file = cached.file;
      screen = p == null ? _Screen.profile : _Screen.list;
      booted = true;
    });
    // 알림을 눌러 앱이 켜졌으면 그 장학금 상세로
    await Notifier.init(onTap: _openPost);
    final launched = await Notifier.launchPostId();
    if (launched != null) _openPost(launched);
    // 백그라운드 동기화 등록을 매번 확인한다 (같은 이름이면 덮어쓰기라 중복되지 않음).
    // 받을 주소 없이 빌드했다가 주소를 넣어 다시 설치한 경우에도 등록되게.
    if (p != null) await Background.register();
    await _reconcile();
    await _sync();
  }

  Future<void> _onResume() async {
    // 꺼져 있는 동안 백그라운드 작업이 받아 둔 목록이 있으면 먼저 보여 주고, 새로 받는다
    final cached = await loadCached();
    if (cached.file != null && mounted) setState(() => file = cached.file);
    await _sync();
  }

  /// 새 목록을 받는다 (폰 수집 또는 공개 주소). 실패해도 보관본은 그대로 보인다.
  /// manual = 사용자가 목록을 당겨 새로 고침.
  Future<void> _sync({bool manual = false}) async {
    if (!remoteEnabled) return; // 받을 길 없이 빌드한 앱: 묶인 목록만 쓴다
    setState(() => syncState = SyncState.syncing);
    try {
      final fresh = await refresh(manual: manual);
      if (!mounted) return;
      setState(() {
        if (fresh?.file != null) file = fresh!.file;
        syncState = SyncState.idle;
      });
      if (file != null && profile != null) await Notifier.notifyNewPosts(file!.posts, profile!);
      await _reconcile();
    } catch (e) {
      debugPrint('동기화 실패: $e');
      if (!mounted) return;
      setState(() => syncState = SyncState.error);
      // 폰 수집 중 실패했어도 그때까지 만든 목록은 저장돼 있으니 다시 읽어 보여 준다
      final cached = await loadCached();
      if (cached.file != null && mounted) setState(() => file = cached.file);
      if (manual && mounted) {
        final msg = '$e'.contains('Gemini') ? 'Gemini 키나 모델을 확인해 주세요.' : '학교 사이트에 연결하지 못했어요.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('새로 고치지 못했어요. $msg')));
      }
    }
  }

  /// 목록·프로필·신청 기록이 바뀔 때마다 마감 리마인더를 맞춘다
  /// (신청 완료·삭제·마감일 변경·프로필 수정으로 미달이 된 경우 모두 여기서 취소·재예약)
  Future<void> _reconcile() async {
    if (profile != null && file != null) await Notifier.reconcile(file!.posts, profile!, applied);
  }

  void _openPost(String id) => setState(() {
        selectedId = id;
        screen = _Screen.detail;
      });

  Future<void> _saveProfile(Profile p) async {
    final first = profile == null;
    await Store.saveJson(K.profile, p.toJson());
    setState(() {
      profile = p;
      screen = _Screen.list;
    });
    if (first) {
      await Notifier.requestPermission(); // 안드로이드 13 이상 알림 권한은 프로필 저장 직후에 요청
      if (file != null) await Notifier.notifyNewPosts(file!.posts, p); // 첫 기록: 지금 보이는 공고는 알리지 않음
      await Background.register();
    }
    await _reconcile();
  }

  Future<void> _toggleDone(String id) async {
    final next = {...applied};
    if (!next.remove(id)) next.add(id);
    setState(() => applied = next);
    await Store.saveJson(K.applied, next.toList());
    await _reconcile();
  }

  /// 신청 사이트·원문 공지는 앱 안이 아니라 외부 브라우저로 연다
  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('브라우저를 열지 못했어요.')));
    }
  }

  /// 뒤로 가기: 상세·프로필 수정 → 목록, 목록·첫 프로필 → 앱 닫기
  bool get _canPop => screen == _Screen.list || (screen == _Screen.profile && profile == null);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: _canPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => screen = _Screen.list);
        },
        child: Scaffold(
          backgroundColor: C.bg,
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: KeyedSubtree(key: ValueKey('$screen-$selectedId'), child: _body()),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (!booted) return const SizedBox.expand();
    final p = profile;
    final f = file;
    if (screen == _Screen.profile || p == null) {
      return ProfileScreen(
        initial: p,
        onSave: _saveProfile,
        onBack: p == null ? null : () => setState(() => screen = _Screen.list),
      );
    }
    final now = DateTime.now();
    if (screen == _Screen.detail) {
      // 상세는 목록에 없는 항목(예: 알림을 누른 뒤 미달이 된 항목)도 열 수 있게 직접 계산한다
      final post = f?.posts.where((x) => x.id == selectedId).firstOrNull;
      if (post != null) {
        final entry = Entry(post, evaluate(post, p), daysUntil(post.applyEnd, now), applied.contains(post.id));
        return DetailScreen(
          entry: entry,
          onBack: () => setState(() => screen = _Screen.list),
          onApply: () => _openExternal(post.applyUrl ?? post.sourceUrl),
          onOpenSource: () => _openExternal(post.sourceUrl),
          onToggleDone: () => _toggleDone(post.id),
        );
      }
    }
    return ListScreen(
      entries: f == null ? const [] : visibleEntries(f.posts, p, applied, now),
      hiddenCount: f == null ? 0 : hiddenFailCount(f.posts, p, now),
      generatedAt: f?.generatedAt,
      syncState: syncState,
      hasData: f != null,
      onSelect: _openPost,
      onEditProfile: () => setState(() => screen = _Screen.profile),
      onRefresh: () => _sync(manual: true),
    );
  }
}

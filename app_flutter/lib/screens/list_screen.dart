// 맞춤 장학금 목록 — 미달·마감 지남·삭제 항목은 숨기고 마감 임박 순으로 보여 준다.
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core.dart';
import '../theme.dart';
import 'profile_screen.dart' show screenPadding;
import 'widgets.dart';

enum SyncState { idle, syncing, error }

String _greeting(DateTime now) {
  final h = now.hour;
  if (h < 5) return '늦은 밤이에요';
  if (h < 11) return '좋은 아침이에요';
  if (h < 17) return '좋은 오후예요';
  return '좋은 저녁이에요';
}

class ListScreen extends StatelessWidget {
  final List<Entry> entries;
  final int hiddenCount;
  final String? generatedAt;
  final SyncState syncState;
  final bool hasData;
  final ValueChanged<String> onSelect;
  final VoidCallback onEditProfile;
  final Future<void> Function() onRefresh;

  const ListScreen({
    super.key,
    required this.entries,
    required this.hiddenCount,
    required this.generatedAt,
    required this.syncState,
    required this.hasData,
    required this.onSelect,
    required this.onEditProfile,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final open = entries.where((e) => !e.applied).length;
    final updated = formatWhen(generatedAt);
    final meta = switch (syncState) {
      SyncState.syncing => '불러오는 중…',
      SyncState.error => updated.isNotEmpty ? '갱신 실패 · $updated 기준' : '불러오지 못했어요',
      SyncState.idle => updated.isNotEmpty ? '$updated 갱신' : '',
    };

    return RefreshIndicator(
      color: C.primary,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: screenPadding(context),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_greeting(DateTime.now()), style: const TextStyle(color: C.muted, fontSize: 12)),
                const SizedBox(height: 2),
                const Text('맞춤 장학금', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -1)),
              ]),
            ),
            IconBox(LucideIcons.userRound, tooltip: '내 정보 수정', onTap: onEditProfile),
          ]),
          const SizedBox(height: 24),
          _Summary(open: open),
          const SizedBox(height: 25),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(children: [
              const Text('마감 임박 순', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const Spacer(),
              InkWell(
                onTap: syncState == SyncState.syncing ? null : onRefresh,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
                  child: Row(children: [
                    Text(meta, style: const TextStyle(color: Color(0xFF9AA1AC), fontSize: 10)),
                    const SizedBox(width: 4),
                    _SpinIcon(spinning: syncState == SyncState.syncing),
                  ]),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          for (final e in entries) ...[
            _Card(entry: e, onTap: () => onSelect(e.post.id)),
            const SizedBox(height: 10),
          ],
          if (entries.isEmpty) _Empty(hasData: hasData),
          if (hiddenCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('자격 조건이 맞지 않는 $hiddenCount건은 숨겼어요.',
                  textAlign: TextAlign.center, style: const TextStyle(color: C.faint, fontSize: 10)),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final int open;
  const _Summary({required this.open});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 92,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3568ED), Color(0xFF658CF5)]),
        boxShadow: shadow(12, 26, const Color(0x333B6FF5)),
      ),
      child: Stack(children: [
        Positioned(
          right: -24,
          top: (92 - 115) / 2,
          child: Container(
            width: 115,
            height: 115,
            decoration: BoxDecoration(
                shape: BoxShape.circle, border: Border.all(color: const Color(0x14FFFFFF), width: 17)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(13)),
              child: const Icon(LucideIcons.sparkles, size: 22, color: Colors.white),
            ),
            const SizedBox(width: 13),
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('지원 가능한 장학금', style: TextStyle(color: Color(0xC7FFFFFF), fontSize: 11)),
              const SizedBox(height: 3),
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: '$open',
                      style: const TextStyle(color: Color(0xFFDFE7FF), fontSize: 21, fontWeight: FontWeight.w800)),
                  const TextSpan(text: '\u2009개의 기회를 찾았어요'),
                ]),
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  final Entry entry;
  final VoidCallback onTap;
  const _Card({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final post = entry.post;
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(17), boxShadow: shadow(5, 20, const Color(0x09293348))),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17), side: const BorderSide(color: C.cardBorder)),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(children: [
                const TintBox(size: 38, radius: 11, iconSize: 20),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(post.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.35)),
                    const SizedBox(height: 3),
                    Text(post.organizer,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.muted, fontSize: 11)),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: C.chevron),
              ]),
              const SizedBox(height: 15),
              Row(children: [
                StatusBadge(entry.match.verdict),
                if (entry.applied) ...[const SizedBox(width: 6), const DoneBadge()],
                const SizedBox(width: 8),
                const Spacer(),
                if (post.amount != null)
                  Flexible(
                    flex: 100,
                    child: Text(post.amount!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: Color(0xFF737B87), fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
                const SizedBox(width: 6),
                DdayBadge(entry.days),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool hasData;
  const _Empty({required this.hasData});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFD9DEE6)),
      ),
      child: Column(children: [
        Text(hasData ? '지금은 조건에 맞는 장학금이 없어요' : '아직 장학금 목록을 받지 못했어요',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(hasData ? '새 공고가 올라오면 알림으로 알려드릴게요.' : '인터넷에 연결된 상태에서 화면을 아래로 당겨 새로 고쳐 주세요.',
            textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: 11)),
      ]),
    );
  }
}

class _SpinIcon extends StatefulWidget {
  final bool spinning;
  const _SpinIcon({required this.spinning});
  @override
  State<_SpinIcon> createState() => _SpinIconState();
}

class _SpinIconState extends State<_SpinIcon> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didUpdateWidget(covariant _SpinIcon old) {
    super.didUpdateWidget(old);
    widget.spinning ? c.repeat() : c.reset();
  }

  @override
  void initState() {
    super.initState();
    if (widget.spinning) c.repeat();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: c, child: const Icon(LucideIcons.refreshCw, size: 11, color: Color(0xFF9AA1AC)));
}

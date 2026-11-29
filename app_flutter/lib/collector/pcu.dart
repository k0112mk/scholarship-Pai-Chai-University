// 배재대학교 장학공지 게시판 읽기 (https://www.pcu.ac.kr/kor/article/scholarship).
// crawler/scholarship_crawler/sources/pcu.py를 옮긴 것. 사이트 구조에 맞춰 시험한 규칙이라 함부로 바꾸지 않는다:
//  - 목록은 div.notice_list li, 글 ID는 onclick="article.view('ID')"
//  - 상세 본문은 li.content div.contents
//  - 첨부 링크는 href가 두 번 들어 있다 → HTML 파서가 첫 번째 값만 남기므로 그대로 쓰면 된다
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

const kBase = 'https://www.pcu.ac.kr';
const kListUrl = '$kBase/kor/article/scholarship';

class ListItem {
  final String postId;
  final String title;
  final String url;
  final String? postedAt;
  final String? author;
  final bool pinned;
  const ListItem(
      {required this.postId, required this.title, required this.url, this.postedAt, this.author, this.pinned = false});
}

class Attachment {
  final String name;
  final String url;
  const Attachment(this.name, this.url);
}

class PostDetail {
  final String bodyText;
  final List<String> bodyImages;
  final List<Attachment> attachments;
  const PostDetail(this.bodyText, this.bodyImages, this.attachments);
}

final _idInUrl = RegExp(r'/scholarship/(\d{6,})');
final _idInAttr = RegExp(r'(\d{8,})');
final _sizeSuffix = RegExp(r'\s*\(\s*[\d.,]+\s*[KMG]?B\s*\)\s*$', caseSensitive: false);
final _fileName =
    RegExp(r'([^\n/\\]+?\.(?:pdf|hwpx?|docx?|xlsx?|pptx?|zip|jpe?g|png|gif|txt))', caseSensitive: false);
const _genericLabels = {'', '다운로드', '미리보기', '내려받기', 'download'};

String listUrl(int page) => '$kListUrl?pageIndex=$page';

/// 사이트가 쓰는 형식 그대로 (쿼리가 없으면 글이 안 열릴 수 있음)
String detailUrl(String id) => '$kListUrl/$id?mno=&pageIndex=1&searchCondition=&searchKeyword=';

String _clean(String? t) => (t ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// 목록 HTML에서 글 줄들을 뽑는다.
List<ListItem> parseList(String source) {
  final doc = html.parse(source);
  final out = <ListItem>[];
  for (final li in doc.querySelectorAll('div.notice_list li')) {
    if (li.classes.contains('thead')) continue; // 머리줄
    final id = _findId(li);
    if (id == null) continue;
    String text(String cls) => _clean(li.querySelector('p.$cls')?.text);
    final number = text('no');
    out.add(ListItem(
      postId: id,
      title: text('subject'),
      url: detailUrl(id),
      postedAt: text('date').isEmpty ? null : text('date'),
      author: text('writer').isEmpty ? null : text('writer'),
      // <li class="notice"> 이거나 번호가 숫자가 아니면 고정 공지 (모든 쪽에 반복해서 나옴)
      pinned: li.classes.contains('notice') || !RegExp(r'^\d+$').hasMatch(number),
    ));
  }
  if (out.isNotEmpty) return out;
  // 예비용: 사이트가 표 구조로 바뀌었을 때
  var rows = doc.querySelectorAll('table tbody tr');
  if (rows.isEmpty) rows = doc.querySelectorAll('table tr');
  final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  for (final tr in rows) {
    final cells = tr.querySelectorAll('td');
    if (cells.length < 3) continue;
    final id = _findId(tr);
    if (id == null) continue;
    final number = _clean(cells[0].text);
    final link = tr.querySelector('a');
    final di = cells.indexWhere((c) => date.hasMatch(_clean(c.text)));
    final posted = di >= 0 ? _clean(cells[di].text) : RegExp(r'\d{4}-\d{2}-\d{2}').firstMatch(tr.text)?.group(0);
    final author = di >= 0 && di + 1 < cells.length ? _clean(cells[di + 1].text) : '';
    out.add(ListItem(
      postId: id,
      title: _clean(link?.text ?? cells[1].text),
      url: detailUrl(id),
      postedAt: posted,
      author: author.isEmpty ? null : author,
      pinned: !RegExp(r'^\d+$').hasMatch(number),
    ));
  }
  return out;
}

String? _findId(Element row) {
  for (final a in row.querySelectorAll('a[href]')) {
    final m = _idInUrl.firstMatch(a.attributes['href']!);
    if (m != null) return m.group(1);
  }
  for (final el in [row, ...row.querySelectorAll('*')]) {
    for (final e in el.attributes.entries) {
      final name = '${e.key}';
      if (name == 'onclick' || name.startsWith('data-')) {
        final m = _idInUrl.firstMatch(e.value) ?? _idInAttr.firstMatch(e.value);
        if (m != null) return m.group(1);
      }
    }
  }
  return null;
}

/// 상세 HTML에서 본문·본문 이미지·첨부를 뽑는다.
PostDetail parseDetail(String source, String pageUrl) {
  final doc = html.parse(source);
  final base = Uri.parse(pageUrl);
  final body = doc.querySelector('li.content div.contents');
  final scope = body ?? doc.documentElement!;
  final images = <String>{};
  for (final img in scope.querySelectorAll('img[src]')) {
    final src = img.attributes['src']!;
    if (src.contains('/upload/')) images.add(base.resolve(src).toString());
  }
  return PostDetail(body == null ? '' : _blockText(body), images.toList(), _attachments(doc, base));
}

/// 줄바꿈을 살려 글자를 모은다 (BeautifulSoup get_text("\n")과 같은 효과)
String _blockText(Element el) {
  final buf = StringBuffer();
  void walk(Node n) {
    if (n is Text) {
      buf.write(n.text);
      buf.write('\n');
    } else if (n is Element) {
      if (n.localName == 'br') buf.write('\n');
      for (final c in n.nodes) {
        walk(c);
      }
    }
  }

  walk(el);
  return buf.toString().split('\n').map(_clean).where((l) => l.isNotEmpty).join('\n');
}

List<Attachment> _attachments(Document doc, Uri base) {
  final found = <String, Attachment>{};
  final links = doc.querySelectorAll('a[href]');
  for (final a in links) {
    final url = base.resolve(a.attributes['href']!).toString();
    if (!url.contains('/attach/') || url.contains('/attach/preview/')) continue;
    var name = _clean(a.text).replaceFirst(_sizeSuffix, '');
    if (_genericLabels.contains(name.toLowerCase()) || !_fileName.hasMatch(name)) {
      name = _nameBefore(a) ?? url.split('/').last;
    }
    found.putIfAbsent(url, () => Attachment(name, url));
  }
  return found.values.toList();
}

/// 링크 앞쪽 글자에서 가장 가까운 파일 이름 (링크 글자가 "다운로드" 같은 버튼일 때)
String? _nameBefore(Element a) {
  final texts = <String>[];
  void collect(Node n) {
    if (n is Text) texts.add(n.text);
    for (final c in n.nodes) {
      collect(c);
    }
  }

  // 같은 부모 안에서 링크 앞에 있는 형제들 → 부모의 앞 형제들 순으로 살핀다
  Node? cur = a;
  var steps = 0;
  while (cur != null && steps < 40) {
    final parent = cur.parentNode;
    if (parent == null) break;
    final idx = parent.nodes.indexOf(cur);
    for (var i = idx - 1; i >= 0 && steps < 40; i--, steps++) {
      texts.clear();
      collect(parent.nodes[i]);
      for (final t in texts.reversed) {
        final m = _fileName.firstMatch(_clean(t));
        if (m != null) return m.group(1)!.trim();
      }
    }
    cur = parent;
  }
  return null;
}

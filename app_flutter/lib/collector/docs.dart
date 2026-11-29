// 첨부 파일을 Gemini에 넣을 수 있는 형태로 바꾼다 (crawler/scholarship_crawler/docs.py를 옮긴 것).
//  - HWP(한글 5.x): Gemini가 못 읽으므로 직접 글자를 뽑는다 (OLE 복합 문서 → 압축 풀기 → 문단 레코드)
//  - HWPX: ZIP 안의 Contents/sectionN.xml에서 글자를 뽑는다
//  - PDF·이미지: Gemini가 직접 읽도록 파일째 보낸다
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

const _maxInlineBytes = 15 * 1024 * 1024; // Gemini 요청에 바로 넣을 파일 최대 크기
const _mime = {
  '.pdf': 'application/pdf',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
};

class PreparedDoc {
  final String name;
  final String? text; // 직접 뽑은 글자 (HWP, HWPX, 본문)
  final String? mime; // 파일째 보낼 때의 형식 (PDF, 이미지)
  final Uint8List? data;
  final String? skipped; // 못 쓰는 경우 그 이유
  const PreparedDoc(this.name, {this.text, this.mime, this.data, this.skipped});
  bool get usable => (text != null && text!.isNotEmpty) || data != null;
}

String extOf(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i).toLowerCase();
}

String? mimeOf(String name) => _mime[extOf(name)];

/// 파일 확장자에 따라 처리 방법을 고른다. 깨진 파일은 이유를 남기고 건너뛴다.
PreparedDoc prepare(String name, Uint8List bytes) {
  final ext = extOf(name);
  try {
    if (ext == '.hwp') return PreparedDoc(name, text: hwp5Text(bytes));
    if (ext == '.hwpx') return PreparedDoc(name, text: hwpxText(bytes));
    final mime = _mime[ext];
    if (mime != null) {
      if (bytes.length > _maxInlineBytes) return PreparedDoc(name, skipped: '${bytes.length ~/ 1024 ~/ 1024}MB로 너무 큼');
      return PreparedDoc(name, mime: mime, data: bytes);
    }
    return PreparedDoc(name, skipped: '지원하지 않는 형식 $ext');
  } catch (e) {
    return PreparedDoc(name, skipped: '읽기 실패: $e');
  }
}

// ---------- HWP 5.x ----------

const _paraText = 67; // HWP 레코드 종류: 문단 글자 (HWPTAG_BEGIN 16 + 51)
final _eightWchar = {for (var i = 1; i < 10; i++) i, 11, 12, for (var i = 14; i < 24; i++) i}; // 8글자 크기 제어 문자

String hwp5Text(Uint8List bytes) {
  final ole = OleFile(bytes);
  final header = ole.stream('FileHeader');
  if (header == null) throw const FormatException('HWP 파일 머리를 찾지 못함');
  final flags = ByteData.sublistView(header).getUint32(36, Endian.little);
  final compressed = flags & 1 != 0, encrypted = flags & 2 != 0;
  final parts = <String>[];
  if (!encrypted) {
    final sections = ole.paths.where((p) => p.length == 2 && p[0] == 'BodyText').toList()
      ..sort((a, b) => _num(a[1]).compareTo(_num(b[1])));
    for (final s in sections) {
      var data = ole.stream(s.join('/'))!;
      if (compressed) data = Inflate(data).getBytes(); // 머리 없는(raw) deflate
      parts.add(paraTexts(data));
    }
  }
  var text = parts.where((p) => p.isNotEmpty).join('\n').trim();
  if (text.isEmpty) {
    // 암호·배포용 문서: 미리보기 글자라도 쓴다
    final prv = ole.stream('PrvText');
    if (prv != null) text = _utf16(prv).trim();
  }
  return text;
}

int _num(String s) => int.tryParse(s.replaceAll(RegExp(r'\D'), '')) ?? 0;

String _utf16(Uint8List b) {
  final codes = <int>[];
  for (var i = 0; i + 1 < b.length; i += 2) {
    codes.add(b[i] | (b[i + 1] << 8));
  }
  return String.fromCharCodes(codes);
}

/// 압축을 푼 구역 바이트에서 문단 글자만 꺼낸다.
String paraTexts(Uint8List data) {
  final bd = ByteData.sublistView(data);
  final lines = <String>[];
  var pos = 0;
  while (pos + 4 <= data.length) {
    final head = bd.getUint32(pos, Endian.little);
    final tag = head & 0x3FF;
    var size = (head >> 20) & 0xFFF;
    pos += 4;
    if (size == 0xFFF) {
      if (pos + 4 > data.length) break;
      size = bd.getUint32(pos, Endian.little); // 크기가 4095 이상이면 다음 4바이트에 실제 크기
      pos += 4;
    }
    if (tag == _paraText && pos + size <= data.length) {
      lines.add(decodePara(Uint8List.sublistView(data, pos, pos + size)));
    }
    pos += size;
  }
  return lines.where((l) => l.trim().isNotEmpty).join('\n');
}

/// 문단 레코드(UTF-16)를 글자로 바꾼다. 표·그림 같은 제어 문자는 건너뛴다.
String decodePara(Uint8List raw) {
  final out = StringBuffer();
  final n = raw.length ~/ 2;
  var i = 0;
  while (i < n) {
    final c = raw[i * 2] | (raw[i * 2 + 1] << 8);
    if (_eightWchar.contains(c)) {
      if (c == 9) out.write('\t');
      i += 8;
    } else if (c == 10 || c == 13) {
      out.write('\n');
      i += 1;
    } else if (c < 32) {
      i += 1;
    } else {
      out.writeCharCode(c);
      i += 1;
    }
  }
  return out.toString().trim();
}

// ---------- HWPX ----------

String hwpxText(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  final sections = zip.files.where((f) => RegExp(r'^Contents/section\d+\.xml$').hasMatch(f.name)).toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  final out = StringBuffer();
  for (final f in sections) {
    final doc = XmlDocument.parse(utf8.decode(f.content));
    void walk(XmlElement el) {
      if (el.localName == 't') {
        out.write(el.innerText);
        return;
      }
      for (final c in el.childElements) {
        walk(c);
      }
      if (el.localName == 'p') out.write('\n');
    }

    walk(doc.rootElement);
  }
  return out.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

// ---------- OLE 복합 문서 (HWP 5.x의 그릇) ----------

/// 읽기 전용 최소 구현: 디렉터리를 훑어 "BodyText/Section0" 같은 경로로 스트림을 꺼낸다.
class OleFile {
  static const _endOfChain = 0xFFFFFFFE;
  static const _free = 0xFFFFFFFF;
  final Uint8List _b;
  final ByteData _d;
  late final int _sectorSize, _miniSectorSize, _miniCutoff;
  late final List<int> _fat, _miniFat;
  late final Uint8List _miniStream;
  final Map<String, _DirEntry> _byPath = {};

  OleFile(this._b) : _d = ByteData.sublistView(_b) {
    const magic = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];
    for (var i = 0; i < 8; i++) {
      if (_b.length < 512 || _b[i] != magic[i]) throw const FormatException('OLE 파일이 아님');
    }
    _sectorSize = 1 << _u16(0x1E);
    _miniSectorSize = 1 << _u16(0x20);
    _miniCutoff = _u32(0x38);
    // FAT: 머리의 DIFAT 109칸 + DIFAT 사슬
    final fatSectors = <int>[];
    for (var i = 0; i < 109; i++) {
      final s = _u32(0x4C + i * 4);
      if (s == _free || s == _endOfChain) break;
      fatSectors.add(s);
    }
    var difat = _u32(0x44);
    var guard = 0;
    while (difat != _endOfChain && difat != _free && guard++ < 10000) {
      final off = _off(difat);
      final per = _sectorSize ~/ 4 - 1;
      for (var i = 0; i < per; i++) {
        final s = _u32(off + i * 4);
        if (s != _free && s != _endOfChain) fatSectors.add(s);
      }
      difat = _u32(off + per * 4);
    }
    _fat = [
      for (final s in fatSectors)
        for (var i = 0; i < _sectorSize ~/ 4; i++) _u32(_off(s) + i * 4)
    ];
    // 디렉터리
    final dirBytes = _readChain(_u32(0x30));
    final entries = <_DirEntry>[];
    for (var o = 0; o + 128 <= dirBytes.length; o += 128) {
      entries.add(_DirEntry.parse(ByteData.sublistView(dirBytes, o, o + 128)));
    }
    final root = entries.first;
    _miniStream = _readChain(root.start, root.size);
    _miniFat = _chainInts(_u32(0x3C));
    // 트리 훑기: 각 저장소의 child에서 left/right 형제를 모두 방문
    void visit(int idx, List<String> parent, int depth) {
      if (idx < 0 || idx >= entries.length || depth > 64) return;
      final e = entries[idx];
      visit(e.left, parent, depth + 1);
      visit(e.right, parent, depth + 1);
      final path = [...parent, e.name];
      if (e.type == 2) _byPath[path.join('/')] = e;
      if (e.type == 1) visit(e.child, path, depth + 1);
    }

    visit(root.child, const [], 0);
  }

  List<List<String>> get paths => _byPath.keys.map((k) => k.split('/')).toList();

  Uint8List? stream(String path) {
    final e = _byPath[path];
    if (e == null) return null;
    if (e.size < _miniCutoff) {
      final out = BytesBuilder();
      var s = e.start;
      var guard = 0;
      while (s != _endOfChain && s < _miniFat.length && guard++ < 1000000) {
        final o = s * _miniSectorSize;
        out.add(Uint8List.sublistView(_miniStream, o, (o + _miniSectorSize).clamp(0, _miniStream.length)));
        s = _miniFat[s];
      }
      final b = out.toBytes();
      return Uint8List.sublistView(b, 0, e.size.clamp(0, b.length));
    }
    return _readChain(e.start, e.size);
  }

  int _u16(int o) => _d.getUint16(o, Endian.little);
  int _u32(int o) => _d.getUint32(o, Endian.little);
  int _off(int sector) => (sector + 1) * _sectorSize;

  Uint8List _readChain(int start, [int? size]) {
    final out = BytesBuilder();
    var s = start;
    var guard = 0;
    while (s != _endOfChain && s != _free && s < _fat.length && guard++ < 1000000) {
      final o = _off(s);
      if (o >= _b.length) break;
      out.add(Uint8List.sublistView(_b, o, (o + _sectorSize).clamp(0, _b.length)));
      s = _fat[s];
    }
    final b = out.toBytes();
    return size == null ? b : Uint8List.sublistView(b, 0, size.clamp(0, b.length));
  }

  List<int> _chainInts(int start) {
    if (start == _endOfChain || start == _free) return const [];
    final b = _readChain(start);
    final d = ByteData.sublistView(b);
    return [for (var i = 0; i + 4 <= b.length; i += 4) d.getUint32(i, Endian.little)];
  }
}

class _DirEntry {
  final String name;
  final int type, left, right, child, start, size;
  _DirEntry(this.name, this.type, this.left, this.right, this.child, this.start, this.size);

  static int _sid(int v) => v == 0xFFFFFFFF ? -1 : v;

  factory _DirEntry.parse(ByteData d) {
    final nameLen = d.getUint16(0x40, Endian.little);
    final codes = <int>[];
    for (var i = 0; i + 1 < nameLen - 2 && i < 64; i += 2) {
      codes.add(d.getUint16(i, Endian.little));
    }
    return _DirEntry(
      String.fromCharCodes(codes),
      d.getUint8(0x42),
      _sid(d.getUint32(0x44, Endian.little)),
      _sid(d.getUint32(0x48, Endian.little)),
      _sid(d.getUint32(0x4C, Endian.little)),
      d.getUint32(0x74, Endian.little),
      d.getUint32(0x78, Endian.little),
    );
  }
}

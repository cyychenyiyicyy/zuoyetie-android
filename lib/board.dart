import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

const Map<String, String> subjects = <String, String>{
  'chinese': '语文',
  'math': '数学',
  'english': '英语',
  'physics': '物理',
  'chemistry': '化学',
  'biology': '生物',
  'politics': '政治',
  'history': '历史',
  'geography': '地理',
  'other': '其他',
};

typedef Json = Map<String, dynamic>;
String keyFor(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class ClassSummary {
  const ClassSummary({
    required this.id,
    required this.slug,
    required this.name,
    this.grade = '',
    this.publicRead = false,
  });

  final String id;
  final String slug;
  final String name;
  final String grade;
  final bool publicRead;

  factory ClassSummary.fromJson(Json json) => ClassSummary(
    id: (json['id'] ?? '').toString(),
    slug: (json['slug'] ?? json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    grade: (json['grade'] ?? '').toString(),
    publicRead: json['publicRead'] == true,
  );
}

class AnnouncementItem {
  const AnnouncementItem({
    required this.id,
    required this.text,
    this.detail = '',
    this.tone = 'info',
  });

  final String id;
  final String text;
  final String detail;
  final String tone;

  factory AnnouncementItem.fromJson(Json json) => AnnouncementItem(
    id: (json['id'] ?? '').toString(),
    text: (json['text'] ?? '').toString(),
    detail: (json['detail'] ?? '').toString(),
    tone: (json['tone'] ?? 'info').toString(),
  );
}

class DiscoveryResult {
  const DiscoveryResult({
    required this.orgName,
    required this.classes,
    this.isCentralV2 = true,
  });

  final String orgName;
  final List<ClassSummary> classes;
  final bool isCentralV2;
}

class BoardSnapshot {
  const BoardSnapshot({
    required this.board,
    this.orgName = '作业帖',
    this.classId = '',
    this.className = '',
    this.announcements = const <AnnouncementItem>[],
    this.role = 'public',
    this.editable = false,
    this.serverTimeMs,
  });

  final Board board;
  final String orgName;
  final String classId;
  final String className;
  final List<AnnouncementItem> announcements;
  final String role; // 'public' | 'read' | 'edit'
  final bool editable;
  final int? serverTimeMs;
}

class Board {
  Board(this.data);
  final Json data;

  int get revision => (data['revision'] as num?)?.toInt() ?? 0;

  Map<String, String> get names {
    final Map<String, String> out = <String, String>{...subjects};
    final dynamic rawSubjects = data['subjects'];
    if (rawSubjects is List<dynamic>) {
      for (final dynamic p in rawSubjects) {
        if (p is Map<dynamic, dynamic>) {
          final String id = (p['id'] ?? '').toString();
          final String name = (p['name'] ?? '').toString();
          if (id.isNotEmpty && name.isNotEmpty) out[id] = name;
        }
      }
    }
    return out;
  }

  Map<String, String> get active {
    final Set<String> archived = <String>{};
    final dynamic rawArch = data['archivedSubjects'];
    if (rawArch is List<dynamic>) {
      for (final dynamic id in rawArch) {
        archived.add(id.toString());
      }
    }
    return names..removeWhere((String k, String _) => archived.contains(k));
  }

  Map<String, List<Json>> day(DateTime date) {
    final dynamic days = data['days'];
    if (days is! Map<dynamic, dynamic>) return <String, List<Json>>{};
    final dynamic dayMap = days[keyFor(date)];
    if (dayMap is! Map<dynamic, dynamic>) return <String, List<Json>>{};
    final Map<String, List<Json>> result = <String, List<Json>>{};
    for (final MapEntry<dynamic, dynamic> entry in dayMap.entries) {
      final dynamic list = entry.value;
      if (list is List<dynamic>) {
        result[entry.key.toString()] = list
            .whereType<Map<dynamic, dynamic>>()
            .map((Map<dynamic, dynamic> m) => Map<String, dynamic>.from(m))
            .toList();
      }
    }
    return result;
  }

  /// L2: Most recent past date key that actually has homework (handles Saturday makeup classes).
  DateTime defaultCheckinDate(DateTime now) {
    final String today = keyFor(now);
    final dynamic days = data['days'];
    if (days is Map<dynamic, dynamic>) {
      final List<String> past = <String>[];
      for (final MapEntry<dynamic, dynamic> entry in days.entries) {
        final String dk = entry.key.toString();
        if (dk.compareTo(today) >= 0) continue;
        final dynamic dm = entry.value;
        if (dm is Map<dynamic, dynamic> &&
            dm.values.any((dynamic v) => v is List<dynamic> && v.isNotEmpty)) {
          past.add(dk);
        }
      }
      if (past.isNotEmpty) {
        past.sort();
        final DateTime? parsed = DateTime.tryParse(past.last);
        if (parsed != null)
          return DateTime(parsed.year, parsed.month, parsed.day);
      }
    }
    final DateTime d = DateTime(now.year, now.month, now.day);
    return d.subtract(Duration(days: d.weekday == DateTime.monday ? 3 : 1));
  }

  bool get hasCheckinPayload => data['checkin'] is Map<dynamic, dynamic>;

  Json get _checkin => data['checkin'] is Map<dynamic, dynamic>
      ? Map<String, dynamic>.from(data['checkin'] as Map<dynamic, dynamic>)
      : const <String, dynamic>{};

  int get seatCount {
    final dynamic raw = _checkin['seatCount'];
    final int n = raw is num ? raw.toInt() : 50;
    return n.clamp(1, 200);
  }

  List<int> get excludedSeats =>
      cleanSeats(_checkin['excludedSeats'], seatCount);

  int get activeSeatCount =>
      (seatCount - excludedSeats.length).clamp(0, seatCount);

  Json _checkinDay(DateTime date) {
    final dynamic days = _checkin['days'];
    if (days is! Map<dynamic, dynamic>) return const <String, dynamic>{};
    final dynamic raw = days[keyFor(date)];
    return raw is Map<dynamic, dynamic>
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
  }

  List<int> leaveSeatsFor(DateTime date) {
    final Set<int> excluded = excludedSeats.toSet();
    return cleanSeats(
      _checkinDay(date)['leaveSeats'],
      seatCount,
    ).where((int s) => !excluded.contains(s)).toList();
  }

  List<int> missingSeatsFor(DateTime date, String itemId) {
    final dynamic rawMissing = _checkinDay(date)['missing'];
    if (rawMissing is! Map<dynamic, dynamic>) return const <int>[];
    final Set<int> excluded = excludedSeats.toSet();
    final Set<int> leave = leaveSeatsFor(date).toSet();
    return cleanSeats(
      rawMissing[itemId],
      seatCount,
    ).where((int s) => !excluded.contains(s) && !leave.contains(s)).toList();
  }

  /// H11: Distinguish unregistered vs all-submitted cleanly!
  bool isRegisteredFor(DateTime date, String itemId) {
    if (missingSeatsFor(date, itemId).isNotEmpty) return true;
    final dynamic rawReg = _checkinDay(date)['registered'];
    if (rawReg is List<dynamic>) {
      return rawReg.any((dynamic v) => v.toString() == itemId);
    }
    return false;
  }

  bool hasCheckinFor(DateTime date) {
    if (leaveSeatsFor(date).isNotEmpty) return true;
    final Map<String, List<Json>> lists = day(date);
    for (final List<Json> items in lists.values) {
      for (final Json item in items) {
        final String id = (item['id'] ?? '').toString();
        if (id.isNotEmpty && isRegisteredFor(date, id)) return true;
      }
    }
    return false;
  }

  static List<int> cleanSeats(dynamic raw, int maxSeat) {
    if (raw is! List<dynamic>) return const <int>[];
    final Set<int> out = <int>{};
    for (final dynamic v in raw) {
      final int? n = v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
      if (n != null && n >= 1 && n <= maxSeat) out.add(n);
    }
    return out.toList()..sort();
  }
}

enum SyncErrorKind { network, auth, classMissing, invalidData, server }

class SyncError implements Exception {
  const SyncError(
    this.message, {
    this.kind = SyncErrorKind.network,
    this.classMissing = false,
  });
  final String message;
  final SyncErrorKind kind;
  final bool classMissing;
  bool get isAuth => kind == SyncErrorKind.auth;
  @override
  String toString() => message;
}

/// Validates and normalizes LAN HTTP & HTTPS server addresses (H16).
(String, String, String) parseClassLink(String input) {
  final url = Uri.tryParse(input.trim());
  if (url == null ||
      !['http', 'https'].contains(url.scheme) ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty) {
    throw const SyncError('请输入学校服务器地址');
  }
  final parts = url.pathSegments;
  final length = parts.isNotEmpty && parts.last.isEmpty
      ? parts.length - 1
      : parts.length;
  final classLink = length >= 2 && parts[length - 2] == 'c';
  final mobile = length > 0 && parts[length - 1] == 'm';
  final keep =
      length -
      (classLink
          ? 2
          : mobile
          ? 1
          : 0);
  final base =
      url.origin +
      (keep > 0
          ? '/' + parts.take(keep).map(Uri.encodeComponent).join('/')
          : '');
  parseServerAddress(base);
  final selection =
      url.queryParameters['class'] ?? (classLink ? parts[length - 1] : '');
  final ticket = Uri.splitQueryString(url.fragment)['qr'] ?? '';
  return (base, selection.trim(), ticket.trim());
}

Uri parseServerAddress(String rawAddress) {
  final String trimmed = rawAddress.trim().replaceAll(RegExp(r'/+$'), '');
  final Uri? url = Uri.tryParse(trimmed);
  if (url == null ||
      (url.scheme != 'https' && url.scheme != 'http') ||
      url.host.isEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      url.userInfo.isNotEmpty) {
    throw const SyncError(
      '请填写完整的 HTTP 或 HTTPS 集控服务端地址（如 http://192.168.1.10:8080）',
    );
  }
  if (url.scheme == 'http') {
    final h = url.host.toLowerCase();
    final parts = h.split('.');
    final privateIp =
        parts.length == 4 &&
        parts.every(
          (part) =>
              RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(part) &&
              int.parse(part) <= 255,
        ) &&
        (parts.first == '10' ||
            parts.first == '127' ||
            (parts.first == '100' &&
                int.parse(parts[1]) >= 64 &&
                int.parse(parts[1]) <= 127) ||
            h.startsWith('192.168.') ||
            (parts.first == '172' &&
                int.parse(parts[1]) >= 16 &&
                int.parse(parts[1]) <= 31));
    final lanHost = RegExp(r'^[a-z0-9][a-z0-9-]{0,62}$').hasMatch(h);
    final ipv6Ula =
        h.contains(':') && (h.startsWith('fc') || h.startsWith('fd'));
    final lanSuffix =
        h.endsWith('.local') ||
        h.endsWith('.lan') ||
        h.endsWith('.home') ||
        h.endsWith('.ts.net');
    if (!privateIp &&
        !lanHost &&
        !ipv6Ula &&
        !lanSuffix &&
        h != 'localhost' &&
        h != '::1')
      throw const SyncError(
        '公网集控地址请使用 HTTPS，HTTP 仅限内网地址',
        kind: SyncErrorKind.invalidData,
      );
  }
  return url;
}

class _OriginClient extends http.BaseClient {
  _OriginClient(this.address, this.inner);
  final String address;
  final http.Client inner;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.origin != parseServerAddress(address).origin)
      throw const SyncError('拒绝跨站请求');
    request.followRedirects = false;
    return inner.send(request);
  }

  @override
  void close() => inner.close();
}

Json editFields(Json original, Map<String, String> changes) =>
    <String, dynamic>{
      ...original,
      for (final field in ['book', 'detail', 'due', 'note'])
        if (changes.containsKey(field)) field: changes[field]!.trim(),
    };

class Classroom {
  Classroom(
    this.address,
    this.code, {
    this.classId = '',
    this.className = '',
    this.orgName = '作业帖',
    this.sessionToken = '',
    this.role = 'public',
    this.useCentralV2 = false,
    http.Client? client,
  }) : client = _OriginClient(address, client ?? http.Client());

  final String address;
  final String code;
  String classId;
  String className;
  String orgName;
  String sessionToken;
  String role; // 'public' | 'read' | 'edit'
  bool useCentralV2;
  String etag = '';
  Json policy = <String, dynamic>{};
  final http.Client client;

  bool get canEdit => !useCentralV2 ? code.trim().isNotEmpty : role == 'edit';

  static Future<DiscoveryResult> discover(
    String address, {
    http.Client? client,
  }) async {
    final Uri base = parseServerAddress(address);
    final http.Client c = _OriginClient(address, client ?? http.Client());
    try {
      final http.Response res = await c
          .get(Uri.parse('$base/api/v1/public/classes'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final dynamic raw = jsonDecode(utf8.decode(res.bodyBytes));
        if (raw is Map<dynamic, dynamic>) {
          final dynamic org = raw['org'];
          final String orgName = org is Map<dynamic, dynamic>
              ? (org['name'] ?? '作业帖集控中心').toString()
              : '作业帖集控中心';
          final List<ClassSummary> classes = <ClassSummary>[];
          final dynamic list = raw['classes'];
          if (list is List<dynamic>) {
            for (final dynamic item in list) {
              if (item is Map<dynamic, dynamic>) {
                classes.add(
                  ClassSummary.fromJson(Map<String, dynamic>.from(item)),
                );
              }
            }
          }
          return DiscoveryResult(
            orgName: orgName,
            classes: classes,
            isCentralV2: true,
          );
        }
      }
      // Fallback check for v1 server
      final http.Response health = await c
          .get(Uri.parse('$base/health'))
          .timeout(const Duration(seconds: 8));
      if (health.statusCode == 200) {
        return const DiscoveryResult(
          orgName: '作业帖服务端 (v1)',
          classes: <ClassSummary>[],
          isCentralV2: false,
        );
      }
      throw SyncError('服务端返回 ${res.statusCode}，请核对地址');
    } on SyncError {
      rethrow;
    } catch (_) {
      throw const SyncError('无法连接集控服务器，请检查校园网络与地址');
    } finally {
      if (client == null) c.close();
    }
  }

  /// Connects using Central Control v2 (multi-class read/edit code or public class)
  /// with clean fallback to legacy v1 `/v1/homework` when talking to older v1 servers.
  Future<BoardSnapshot> _renew() async {
    if (code.trim().isEmpty) throw const SyncError('班级授权已失效，请重新输入班级码');
    sessionToken = '';
    etag = '';
    try {
      return await connectAndFetch(renewing: true);
    } catch (e) {
      sessionToken = '';
      throw SyncError('班级授权续期失败，请重新绑定。$e');
    }
  }

  Future<BoardSnapshot> connectAndFetch({bool renewing = false}) async {
    final Uri base = parseServerAddress(address);
    final String cleanCode = code.trim();

    // Try v2 Central Control unlock first when code is provided
    if (useCentralV2 || classId.isNotEmpty) {
      if (cleanCode.isNotEmpty && sessionToken.isEmpty) {
        final String unlockPath = classId.isNotEmpty
            ? '$base/api/v1/public/classes/${Uri.encodeComponent(classId)}/unlock'
            : '$base/api/v1/public/unlock-by-code';
        final http.Response uRes = await client
            .post(
              Uri.parse(unlockPath),
              headers: const <String, String>{
                'Content-Type': 'application/json',
              },
              body: jsonEncode(<String, String>{'code': cleanCode}),
            )
            .timeout(const Duration(seconds: 12));
        if (uRes.statusCode == 200) {
          final Json uData = Map<String, dynamic>.from(
            jsonDecode(utf8.decode(uRes.bodyBytes)) as Map<dynamic, dynamic>,
          );
          sessionToken = (uData['token'] ?? '').toString();
          if (sessionToken.isEmpty) throw const SyncError('服务端未返回授权令牌');
          role =
              (uData['role'] ?? (uData['editable'] == true ? 'edit' : 'read'))
                  .toString();
          if ((uData['classId'] ?? '').toString().isNotEmpty) {
            classId = uData['classId'].toString();
          }
          if ((uData['className'] ?? '').toString().isNotEmpty) {
            className = uData['className'].toString();
          }
          useCentralV2 = true;
        } else if (uRes.statusCode == 404 || uRes.statusCode == 410) {
          if (classId.isNotEmpty) {
            throw const SyncError('所选班级不存在或已归档，请重新选择班级', classMissing: true);
          }
        } else if (uRes.statusCode == 401 || uRes.statusCode == 403) {
          throw const SyncError('班级只读码或编辑码不正确，请核对后重试');
        } else if (uRes.statusCode == 429) {
          throw const SyncError('验证失败次数过多，请稍后再试');
        }
      }
      if (useCentralV2 && classId.isNotEmpty) {
        if (cleanCode.isNotEmpty && sessionToken.isEmpty)
          throw const SyncError('班级授权失败，请检查班级码');
        final BoardSnapshot? snap = await fetchV2Board(
          force: true,
          retry: !renewing,
        );
        if (snap != null) return snap;
        throw const SyncError('未能获取班级看板');
      }
    }

    // Legacy v1 compatibility path
    useCentralV2 = false;
    role = 'edit';
    final Board legacy = await fetch();
    return BoardSnapshot(
      board: legacy,
      orgName: orgName,
      classId: 'default',
      className: className.isNotEmpty ? className : '默认班级',
      role: 'edit',
      editable: true,
    );
  }

  /// Fetches Central Control v2 board with ETag 304 support (returns null on 304 Not Modified!).
  Future<BoardSnapshot?> fetchV2Board({
    bool force = false,
    bool retry = true,
  }) async {
    final Uri base = parseServerAddress(address);
    if (classId.isEmpty) throw const SyncError('请先选择班级');
    final Map<String, String> headers = <String, String>{};
    if (sessionToken.isNotEmpty)
      headers['Authorization'] = 'Bearer $sessionToken';
    if (!force && etag.isNotEmpty) headers['If-None-Match'] = etag;

    try {
      final http.Response res = await client
          .get(
            Uri.parse(
              '$base/api/v1/public/classes/${Uri.encodeComponent(classId)}/board',
            ),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 304) return null;
      // H17: Explicit error on archived / deleted class (NEVER silently jump to another class!)
      if (res.statusCode == 404 || res.statusCode == 410) {
        throw const SyncError(
          '该班级不存在或已被管理员归档，请重新绑定班级',
          kind: SyncErrorKind.classMissing,
          classMissing: true,
        );
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        if (retry && code.trim().isNotEmpty) return await _renew();
        throw const SyncError('班级授权已失效或需输入只读码/编辑码', kind: SyncErrorKind.auth);
      }
      if (res.statusCode != 200) {
        throw SyncError(
          '服务端返回 ${res.statusCode}，请稍后重试',
          kind: SyncErrorKind.server,
        );
      }
      final Json raw = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<dynamic, dynamic>,
      );
      if ((sessionToken.isNotEmpty || code.trim().isNotEmpty) &&
          raw['role'] == 'public') {
        if (retry) return await _renew();
        throw const SyncError('班级授权已过期，拒绝切换到公开看板', kind: SyncErrorKind.auth);
      }
      final Json boardJson = Map<String, dynamic>.from(
        raw['board'] as Map<dynamic, dynamic>,
      );
      _validateBoardJson(boardJson);
      final nextPolicy = raw['policy'] is Map
          ? Json.from(raw['policy'] as Map)
          : <String, dynamic>{};
      if (nextPolicy['scale'] != null && nextPolicy['scale'] is! num)
        throw const SyncError('无效字号');
      policy = nextPolicy;
      etag = res.headers['etag'] ?? '';
      final Json orgJson = raw['org'] is Map<dynamic, dynamic>
          ? Map<String, dynamic>.from(raw['org'] as Map<dynamic, dynamic>)
          : const <String, dynamic>{};
      final Json clsJson = raw['class'] is Map<dynamic, dynamic>
          ? Map<String, dynamic>.from(raw['class'] as Map<dynamic, dynamic>)
          : const <String, dynamic>{};
      final List<AnnouncementItem> anns = <AnnouncementItem>[];
      if (raw['announcements'] is List<dynamic>) {
        for (final dynamic a in raw['announcements'] as List<dynamic>) {
          if (a is Map<dynamic, dynamic>) {
            anns.add(AnnouncementItem.fromJson(Map<String, dynamic>.from(a)));
          }
        }
      }
      orgName = (orgJson['name'] ?? orgName).toString();
      className = (clsJson['name'] ?? className).toString();
      role = raw['role'] == 'edit' && raw['editable'] == false
          ? 'read'
          : (raw['role'] ?? (raw['editable'] == true ? 'edit' : 'public'))
                .toString();
      return BoardSnapshot(
        board: Board(boardJson),
        orgName: orgName,
        classId: classId,
        className: className,
        announcements: anns,
        role: role,
        editable: raw['editable'] == true,
        serverTimeMs: (raw['serverTime'] as num?)?.toInt(),
      );
    } on SyncError {
      rethrow;
    } catch (_) {
      throw const SyncError('连接失败，请检查网络与集控服务端地址');
    }
  }

  /// Appends a single homework item (works for both v2 Central Control and legacy v1).
  Future<Board> appendItem(Json entry, {bool retry = true}) async {
    if (!useCentralV2 || classId.isEmpty) {
      return fetch(entry);
    }
    final Uri base = parseServerAddress(address);
    final http.Response res = await client
        .post(
          Uri.parse(
            '$base/api/v1/public/classes/${Uri.encodeComponent(classId)}/items',
          ),
          headers: <String, String>{
            'Content-Type': 'application/json',
            if (sessionToken.isNotEmpty)
              'Authorization': 'Bearer $sessionToken',
          },
          body: jsonEncode(entry),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 401 || res.statusCode == 403) {
      if (retry && code.isNotEmpty) {
        await _renew();
        return appendItem(entry, retry: false);
      }
      throw const SyncError('需要本班编辑码才能新增作业');
    }
    if (res.statusCode == 404 || res.statusCode == 410) {
      throw const SyncError('班级不存在或已归档', classMissing: true);
    }
    if (res.statusCode != 200) throw SyncError('保存失败（HTTP ${res.statusCode}）');
    etag = '';
    final Json raw = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<dynamic, dynamic>,
    );
    _validateBoardJson(raw);
    return Board(raw);
  }

  /// Commits full board mutation (edit/delete homework or register check-in seats).
  Future<Board> putBoard(Json nextBoard, {bool retry = true}) async {
    final Uri base = parseServerAddress(address);
    final String url = useCentralV2 && classId.isNotEmpty
        ? '$base/api/v1/public/classes/${Uri.encodeComponent(classId)}/board'
        : '$base/v1/homework';
    final String authVal = useCentralV2 ? sessionToken : code.trim();
    final http.Response res = await client
        .put(
          Uri.parse(url),
          headers: <String, String>{
            'Content-Type': 'application/json',
            if (authVal.isNotEmpty) 'Authorization': 'Bearer $authVal',
          },
          body: jsonEncode(nextBoard),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 409) throw const SyncError('其他设备刚修改了作业，请下拉刷新后重试');
    if (res.statusCode == 401 || res.statusCode == 403) {
      if (useCentralV2 && retry && code.isNotEmpty) {
        await _renew();
        return putBoard(nextBoard, retry: false);
      }
      throw const SyncError('需要本班编辑码才能保存修改');
    }
    if (res.statusCode != 200) throw SyncError('保存失败（HTTP ${res.statusCode}）');
    etag = '';
    final Json raw = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<dynamic, dynamic>,
    );
    _validateBoardJson(raw);
    return Board(raw);
  }

  /// Legacy v1 API (`GET /v1/homework` / `POST /v1/items`) — now allows both LAN HTTP & HTTPS (H16).
  Future<Board> fetch([Json? entry]) async {
    final Uri url = parseServerAddress(address);
    if (code.trim().isEmpty) throw const SyncError('请输入授权码');
    final http.Request req =
        http.Request(
            entry == null ? 'GET' : 'POST',
            Uri.parse('$url/v1/${entry == null ? "homework" : "items"}'),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer ${code.trim()}';
    if (entry != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(entry));
    }
    try {
      final http.Response res = await client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 404 || res.statusCode == 410) {
        throw const SyncError(
          '默认班级不存在或已归档，请改用集控多班模式接入',
          kind: SyncErrorKind.classMissing,
          classMissing: true,
        );
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw const SyncError('授权码无效，请重新连接', kind: SyncErrorKind.auth);
      }
      if (res.statusCode != 200) {
        throw SyncError('服务端返回 ${res.statusCode}，请核对地址或重试');
      }
      final dynamic raw = jsonDecode(utf8.decode(res.bodyBytes));
      if (raw is! Json) throw const SyncError('服务端数据格式不兼容');
      _validateBoardJson(raw);
      return Board(raw);
    } on SyncError {
      rethrow;
    } catch (_) {
      throw const SyncError('连接失败，请检查网络与服务端地址');
    }
  }

  /// Opens a real-time SSE stream for Central Control v2 class events (M14: eliminates 30s full pulls).
  Stream<String> openSseEvents() async* {
    if (!useCentralV2 || classId.isEmpty) return;
    final Uri base = parseServerAddress(address);
    final Uri uri = Uri.parse(
      '$base/api/v1/public/classes/${Uri.encodeComponent(classId)}/events',
    );
    final http.Request req = http.Request('GET', uri)
      ..headers['Accept'] = 'text/event-stream';
    if (sessionToken.isNotEmpty)
      req.headers['Authorization'] = 'Bearer $sessionToken';
    final http.StreamedResponse resp = await client
        .send(req)
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) return;
    await for (final String line
        in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.startsWith('event:')) {
        yield line.substring(6).trim();
      }
    }
  }

  static void _validateBoardJson(Json raw) {
    if (raw['revision'] is! int ||
        raw['days'] is! Map ||
        raw['subjects'] is! List ||
        raw['archivedSubjects'] is! List) {
      throw const SyncError('服务端数据格式不兼容');
    }
  }

  static String id() {
    final Random random = Random.secure();
    return base64UrlEncode(List<int>.generate(18, (_) => random.nextInt(256)));
  }
}

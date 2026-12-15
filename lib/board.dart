import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

const subjects = {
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
String keyFor(DateTime date) => date.toIso8601String().split('T').first;

class Board {
  Board(this.data);
  final Json data;
  int get revision => data['revision'];
  Map<String, String> get names => {
    ...subjects,
    for (final p in data['subjects']) p['id'] as String: p['name'] as String,
  };
  Map<String, String> get active =>
      names..removeWhere((k, v) => data['archivedSubjects'].contains(k));
  Map<String, List<Json>> day(DateTime date) => {
    for (final entry in (data['days'][keyFor(date)] as Map? ?? {}).entries)
      entry.key: List<Json>.from(entry.value),
  };

  Json get _checkin => data['checkin'] is Map
      ? Map<String, dynamic>.from(data['checkin'] as Map)
      : const <String, dynamic>{};

  int get seatCount {
    final raw = _checkin['seatCount'];
    final n = raw is num ? raw.toInt() : 50;
    return n.clamp(1, 200);
  }

  List<int> get excludedSeats => _cleanSeats(_checkin['excludedSeats'], seatCount);

  int get activeSeatCount => (seatCount - excludedSeats.length).clamp(0, seatCount);

  Json _checkinDay(DateTime date) {
    final days = _checkin['days'];
    if (days is! Map) return const <String, dynamic>{};
    final raw = days[keyFor(date)];
    return raw is Map
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
  }

  List<int> leaveSeatsFor(DateTime date) {
    final excluded = excludedSeats.toSet();
    return _cleanSeats(_checkinDay(date)['leaveSeats'], seatCount)
        .where((s) => !excluded.contains(s))
        .toList();
  }

  List<int> missingSeatsFor(DateTime date, String itemId) {
    final rawMissing = _checkinDay(date)['missing'];
    if (rawMissing is! Map) return const <int>[];
    final excluded = excludedSeats.toSet();
    final leave = leaveSeatsFor(date).toSet();
    return _cleanSeats(rawMissing[itemId], seatCount)
        .where((s) => !excluded.contains(s) && !leave.contains(s))
        .toList();
  }

  bool hasCheckinFor(DateTime date) {
    if (leaveSeatsFor(date).isNotEmpty) return true;
    final lists = day(date);
    for (final items in lists.values) {
      for (final item in items) {
        final id = (item['id'] ?? '').toString();
        if (id.isNotEmpty && missingSeatsFor(date, id).isNotEmpty) return true;
      }
    }
    return false;
  }

  static List<int> _cleanSeats(dynamic raw, int maxSeat) {
    if (raw is! List) return const <int>[];
    final out = <int>{};
    for (final v in raw) {
      final n = v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
      if (n != null && n >= 1 && n <= maxSeat) out.add(n);
    }
    return out.toList()..sort();
  }
}

class SyncError implements Exception {
  const SyncError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Classroom {
  Classroom(this.address, this.code, {http.Client? client})
    : client = client ?? http.Client();
  final String address, code;
  final http.Client client;
  Future<Board> fetch([Json? entry]) async {
    final url = Uri.tryParse(address.trim().replaceAll(RegExp(r'/+$'), ''));
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        url.userInfo.isNotEmpty) {
      throw const SyncError('请填写完整的 HTTPS 服务端地址');
    }
    if (code.trim().isEmpty) throw const SyncError('请输入授权码');
    final req =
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
      final res = await client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 401 || res.statusCode == 403)
        throw const SyncError('授权码无效，请重新连接');
      if (res.statusCode != 200)
        throw SyncError('服务端返回 ${res.statusCode}，请核对地址或重试');
      final raw = jsonDecode(utf8.decode(res.bodyBytes));
      if (raw is! Json ||
          raw['revision'] is! int ||
          raw['days'] is! Map ||
          raw['subjects'] is! List ||
          raw['archivedSubjects'] is! List) {
        throw const SyncError('服务端数据格式不兼容');
      }
      return Board(raw);
    } on SyncError {
      rethrow;
    } catch (_) {
      throw const SyncError('连接失败，请检查网络与服务端地址');
    }
  }

  static String id() {
    final random = Random.secure();
    return base64UrlEncode(List.generate(18, (_) => random.nextInt(256)));
  }
}

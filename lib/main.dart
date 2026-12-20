import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'board.dart';
import 'christmas_tree.dart';
import 'splash_overlay.dart';
import 'updates.dart';

void main() => runApp(const App());

const subjectPalette = <Color>[
  Color(0xFFB3261E),
  Color(0xFF0B57D0),
  Color(0xFF8F5000),
  Color(0xFF6A3BC4),
  Color(0xFF00695C),
  Color(0xFF2E6B32),
  Color(0xFFA61B4A),
  Color(0xFF6D4C41),
  Color(0xFF00618A),
  Color(0xFF58665F),
];
const darkSubjectPalette = <Color>[
  Color(0xFFFF8A80),
  Color(0xFF82B1FF),
  Color(0xFFFFD180),
  Color(0xFFB388FF),
  Color(0xFF80CBC4),
  Color(0xFFA5D6A7),
  Color(0xFFF48FB1),
  Color(0xFFBCAAA4),
  Color(0xFF81D4FA),
  Color(0xFFB0BCB6),
];
Color subjectColorFor(Object? index, int fallback, {bool dark = false}) {
  final palette = dark ? darkSubjectPalette : subjectPalette;
  return palette[index is int && index >= 0 && index < palette.length
      ? index
      : fallback.abs() % palette.length];
}

const Color green = Color(0xff176552);
const Color ink = Color(0xff143831);
const Color paper = Color(0xfff4f7f5);
const FlutterSecureStorage store = FlutterSecureStorage();

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '作业帖',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const <Locale>[Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: green, primary: green),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({
    super.key,
    this.initialBoard,
    this.initialDate,
    this.initialTab = 0,
    this.skipSplash,
  });

  final Board? initialBoard;
  final DateTime? initialDate;
  final int initialTab;
  final bool? skipSplash;

  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> with WidgetsBindingObserver {
  final TextEditingController address = TextEditingController();
  final TextEditingController code = TextEditingController();
  Classroom? room;
  Board? board;
  String orgName = '作业帖';
  String className = '';
  List<AnnouncementItem> announcements = const <AnnouncementItem>[];
  List<ClassSummary> discoveredClasses = const <ClassSummary>[];
  String? selectedClassId;
  bool discovering = false;
  String role = 'public';

  late DateTime _homeworkDate =
      widget.initialDate ?? DateUtils.dateOnly(DateTime.now());
  DateTime? _checkinDate;
  DateTime get date => viewTab == 0
      ? _homeworkDate
      : (_checkinDate ??=
            widget.initialDate ??
            board?.defaultCheckinDate(DateTime.now()) ??
            _homeworkDate);
  set date(DateTime value) {
    if (viewTab == 0) {
      _homeworkDate = value;
    } else {
      _checkinDate = value;
    }
  }

  late DateTime _lastToday = DateUtils.dateOnly(DateTime.now());
  late int viewTab = widget.initialTab;
  late bool _showSplash = !(widget.skipSplash ?? (widget.initialBoard != null));

  Timer? _midnightTimer;
  Timer? _fallbackSyncTimer;
  StreamSubscription<String>? _sseSub;
  bool _sseActive = false;
  bool busy = false, loading = true, visible = true, adding = false;
  String? warning;
  bool _classMissing = false;
  String updated = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialBoard != null) {
      board = widget.initialBoard;
      loading = false;
      role = 'edit';
      updated = '刚刚';
    } else {
      unawaited(restore());
    }
    // M9: Midnight auto-rollover check every 30s
    _midnightTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final DateTime nowDay = DateUtils.dateOnly(DateTime.now());
      if (!DateUtils.isSameDay(nowDay, _lastToday)) {
        if (mounted) {
          setState(() {
            if (DateUtils.isSameDay(_homeworkDate, _lastToday))
              _homeworkDate = nowDay;
            _checkinDate = null;
          });
        }
        _lastToday = nowDay;
      }
    });
    // M14: Lightweight ETag 304 fallback ONLY when SSE stream is disconnected (60s + jitter)
    final int fallbackSec = 60 + Random().nextInt(15);
    _fallbackSyncTimer = Timer.periodic(Duration(seconds: fallbackSec), (_) {
      if (visible && room != null && !adding && !_sseActive) {
        unawaited(refresh(silent: true));
      }
    });
  }

  Future<void> restore() async {
    try {
      final String? rawV2 = await store.read(key: 'room_v2');
      if (rawV2 != null && mounted) {
        final Json cfg = Map<String, dynamic>.from(
          jsonDecode(rawV2) as Map<dynamic, dynamic>,
        );
        address.text = (cfg['address'] ?? '').toString();
        code.text = (cfg['code'] ?? '').toString();
        selectedClassId = (cfg['classId'] ?? '').toString().isEmpty
            ? null
            : cfg['classId'].toString();
        room = Classroom(
          address.text.trim(),
          code.text.trim(),
          classId: selectedClassId ?? '',
          className: (cfg['className'] ?? '').toString(),
          orgName: (cfg['orgName'] ?? '作业帖').toString(),
          sessionToken: (cfg['sessionToken'] ?? '').toString(),
          role: (cfg['role'] ?? 'public').toString(),
          useCentralV2: cfg['useCentralV2'] == true,
        );
        orgName = room!.orgName;
        className = room!.className;
        role = room!.role;
        try {
          final String? cached = await store.read(key: 'cached_board_v2');
          if (cached != null && cached.isNotEmpty) {
            final dynamic parsed = jsonDecode(cached);
            if (parsed is Map &&
                parsed['classId'] == room!.classId &&
                parsed['address'] == room!.address &&
                parsed['board'] is Map) {
              board = Board(Map<String, dynamic>.from(parsed['board'] as Map));
              if (parsed['policy'] is Map) {
                room!.policy = Map<String, dynamic>.from(
                  parsed['policy'] as Map,
                );
              }
              if (parsed['announcements'] is List) {
                announcements = (parsed['announcements'] as List<dynamic>)
                    .whereType<Map<dynamic, dynamic>>()
                    .map(
                      (m) => AnnouncementItem.fromJson(
                        Map<String, dynamic>.from(m),
                      ),
                    )
                    .toList();
              }
              final cachedAt = parsed['cachedAt'];
              if (cachedAt is num && cachedAt > 0) {
                final dt = DateTime.fromMillisecondsSinceEpoch(
                  cachedAt.toInt(),
                );
                updated =
                    '离线缓存 ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
              }
            }
          }
        } catch (_) {}
        await refresh();
      } else {
        final String? raw = await store.read(key: 'room');
        if (raw != null && mounted) {
          final List<dynamic> pair = jsonDecode(raw) as List<dynamic>;
          address.text = pair[0].toString();
          code.text = pair[1].toString();
          await refresh();
        }
      }
    } catch (_) {
      warning = '无法读取连接信息，请重新输入';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    if (visible && room != null && !adding) {
      unawaited(refresh(silent: true));
      _startSse();
    } else if (!visible) {
      _stopSse();
    }
  }

  Timer? _reconnect;
  int _backoff = 1;
  void _scheduleReconnect() {
    _sseActive = false;
    if (!mounted || !visible || room == null || _reconnect?.isActive == true)
      return;
    _reconnect = Timer(Duration(seconds: _backoff), () {
      if (!mounted || !visible || room == null) return;
      _startSse();
      unawaited(refresh(silent: true));
    });
    _backoff = (_backoff * 2).clamp(1, 60);
  }

  void _stopSse() {
    _reconnect?.cancel();
    unawaited(_sseSub?.cancel());
    _sseSub = null;
    _sseActive = false;
  }

  void _startSse() {
    _stopSse();
    final Classroom? r = room;
    if (r == null || !r.useCentralV2 || r.classId.isEmpty || !visible) return;
    _sseActive = true;
    _sseSub = r.openSseEvents().listen(
      (String ev) {
        _backoff = 1;
        if (ev == 'homework' || ev == 'announcements' || ev == 'policy') {
          if (!adding && mounted) unawaited(refresh(silent: true));
        }
      },
      onError: (_) => _scheduleReconnect(),
      onDone: _scheduleReconnect,
      cancelOnError: true,
    );
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _fallbackSyncTimer?.cancel();
    _stopSse();
    room?.client.close();
    address.dispose();
    code.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // L9: Always accept fresh server board (handles backup restores & class switches even if revision decreased!),
  // while guarding against an empty-days snapshot overwriting non-empty memory on equal/stale revision.
  void accept(Board data) {
    final prevDays = board?.data['days'];
    final nextDays = data.data['days'];
    final prevNonEmpty = prevDays is Map && prevDays.isNotEmpty;
    final nextEmpty = nextDays is Map && nextDays.isEmpty;
    if (prevNonEmpty && nextEmpty && data.revision <= (board?.revision ?? 0)) {
      warning = '忽略异常空作业快照，保留当前看板数据';
      return;
    }
    board = data;
    warning = null;
    _classMissing = false;
    updated = TimeOfDay.now().format(context);
    final Classroom? r = room;
    if (r != null) {
      unawaited(_cacheBoardSnapshot(r, data));
    }
  }

  Future<void> _cacheBoardSnapshot(Classroom r, Board data) async {
    try {
      final String encoded = jsonEncode(<String, dynamic>{
        'address': r.address,
        'classId': r.classId,
        'cachedAt': DateTime.now().millisecondsSinceEpoch,
        'policy': r.policy,
        'announcements': <Map<String, dynamic>>[
          for (final a in announcements)
            <String, dynamic>{
              'id': a.id,
              'text': a.text,
              'detail': a.detail,
              'tone': a.tone,
            },
        ],
        'board': data.data,
      });
      if (encoded.length <= 262144) {
        await store.write(key: 'cached_board_v2', value: encoded);
      } else {
        // Delete stale cache rather than keeping outdated data pretending to be fresh!
        await store.delete(key: 'cached_board_v2');
      }
    } catch (_) {}
  }

  Future<void> discoverServer() async {
    if (discovering || address.text.trim().isEmpty) return;
    setState(() {
      discovering = true;
      warning = null;
    });
    try {
      final DiscoveryResult info = await Classroom.discover(
        address.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        orgName = info.orgName;
        discoveredClasses = info.classes;
        // Never blindly pre-select a class if user hasn't chosen one
        if (selectedClassId != null &&
            !info.classes.any((ClassSummary c) => c.id == selectedClassId)) {
          selectedClassId = null;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => warning = e is SyncError ? e.message : '无法探测集控服务器');
      }
    } finally {
      if (mounted) setState(() => discovering = false);
    }
  }

  Future<void> persistRoom(Classroom r) async {
    await store.write(
      key: 'room_v2',
      value: jsonEncode(<String, dynamic>{
        'address': r.address,
        'code': r.code,
        'classId': r.classId,
        'className': r.className,
        'orgName': r.orgName,
        'sessionToken': r.sessionToken,
        'role': r.role,
        'useCentralV2': r.useCentralV2,
      }),
    );
  }

  Future<void> refresh({bool silent = false}) async {
    if (busy) return;
    final bool isInitialConnect = room == null;
    final Classroom target =
        room ??
        Classroom(
          address.text.trim(),
          code.text.trim(),
          classId: selectedClassId ?? '',
          useCentralV2: true,
        );
    final oldToken = target.sessionToken;
    if (!silent) setState(() => busy = true);
    busy = true;
    try {
      BoardSnapshot? snap;
      if (isInitialConnect ||
          (target.useCentralV2 &&
              target.sessionToken.isEmpty &&
              target.code.trim().isNotEmpty)) {
        snap = await target.connectAndFetch();
      } else if (target.useCentralV2 && target.classId.isNotEmpty) {
        snap = await target.fetchV2Board(force: !silent);
      } else {
        final Board legacy = await target.fetch();
        snap = BoardSnapshot(
          board: legacy,
          orgName: target.orgName,
          className: target.className,
          role: 'edit',
          editable: true,
        );
      }
      if (!mounted || (!isInitialConnect && room != target)) return;
      if (isInitialConnect || target.sessionToken != oldToken) {
        _stopSse();
        await persistRoom(target);
      }
      if (!mounted) return;
      room = target;
      if (snap != null) {
        orgName = snap.orgName;
        className = snap.className;
        announcements = snap.announcements;
        role = snap.role;
        accept(snap.board);
      } else {
        warning = null;
        updated = TimeOfDay.now().format(context);
      }
      if (!_sseActive && target.useCentralV2) _startSse();
    } catch (e) {
      if (isInitialConnect) target.client.close();
      if (e is SyncError) {
        warning = e.message;
        _classMissing = e.classMissing || e.kind == SyncErrorKind.classMissing;
        if (e.isAuth || _classMissing) {
          _stopSse();
          board = null;
          announcements = const <AnnouncementItem>[];
          role = 'public';
          unawaited(store.delete(key: 'cached_board_v2').catchError((_) {}));
        }
      } else {
        warning = '无法保存或同步连接，请检查网络与存储权限';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addOrEditHomework({
    String? editSubjectId,
    Json? editItem,
  }) async {
    final Classroom? r = room;
    final Board? b = board;
    if (r == null || b == null) return;
    if (!r.canEdit) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('当前为只读模式，请断开后使用班级编辑码连接')));
      return;
    }
    adding = true;
    // L9: Guard empty board.active when all subjects are archived
    final Map<String, String> subjectMap = b.active.isNotEmpty
        ? b.active
        : subjects;
    final Board? result = await showModalBottomSheet<Board>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: paper,
      builder: (_) => Entry(
        r,
        date,
        subjectMap,
        currentBoard: b,
        editSubjectId: editSubjectId,
        editItem: editItem,
      ),
    );
    adding = false;
    if (result != null && mounted) {
      setState(() => accept(result));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(editItem != null ? '作业修改已同步' : '作业已同步到班级')),
      );
    }
  }

  Future<void> deleteHomework(String subjectId, String itemId) async {
    final Classroom? r = room;
    final Board? b = board;
    if (r == null || b == null || !r.canEdit) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除这条作业？'),
        content: const Text('删除将同步到本班所有设备。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || room != r) return;
    final Json next = jsonDecode(jsonEncode(b.data)) as Json;
    final String dk = keyFor(date);
    final Json? days = next['days'] as Json?;
    final Json? dayMap = days?[dk] as Json?;
    final List<dynamic>? list = dayMap?[subjectId] as List<dynamic>?;
    if (list == null) return;
    list.removeWhere(
      (dynamic it) =>
          it is Map<dynamic, dynamic> && it['id']?.toString() == itemId,
    );
    final record = next['checkin']?['days']?[dk];
    if (record is Map<dynamic, dynamic>) {
      if (record['registered'] is List<dynamic>)
        (record['registered'] as List<dynamic>).remove(itemId);
      if (record['missing'] is Map<dynamic, dynamic>)
        (record['missing'] as Map<dynamic, dynamic>).remove(itemId);
    }
    if (list.isEmpty) dayMap!.remove(subjectId);
    if (dayMap!.isEmpty) days!.remove(dk);
    setState(() => busy = true);
    try {
      final Board saved = await r.putBoard(next);
      if (mounted) {
        setState(() => accept(saved));
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已删除作业')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openCheckinEditor(String targetKey, String titleLabel) async {
    final Classroom? r = room;
    final Board? b = board;
    if (r == null || b == null || !r.canEdit) return;
    final bool isLeave = targetKey == '__leave__';
    final Set<int> excluded = b.excludedSeats.toSet();
    final Set<int> leaves = b.leaveSeatsFor(date).toSet();
    final Set<int> selected = isLeave
        ? <int>{...leaves}
        : <int>{...b.missingSeatsFor(date, targetKey)};

    final bool? confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: paper,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                titleLabel,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isLeave ? '点选请假座号（请假自动不计入缺交）' : '点选缺交座号；若全员交齐直接点「保存登记」',
                style: const TextStyle(fontSize: 13, color: Color(0xff526b64)),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (int s = 1; s <= b.seatCount; s++)
                        if (!excluded.contains(s))
                          FilterChip(
                            label: Text(
                              '$s号${!isLeave && leaves.contains(s) ? ' 假' : ''}',
                            ),
                            selected: selected.contains(s),
                            onSelected: (!isLeave && leaves.contains(s))
                                ? null
                                : (bool on) => setLocal(() {
                                    if (on) {
                                      selected.add(s);
                                    } else {
                                      selected.remove(s);
                                    }
                                  }),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => setLocal(selected.clear),
                    child: Text(isLeave ? '清空请假' : '全员已交'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('保存登记'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    final Json next = jsonDecode(jsonEncode(b.data)) as Json;
    final Json checkin = next['checkin'] is Map<dynamic, dynamic>
        ? Map<String, dynamic>.from(next['checkin'] as Map<dynamic, dynamic>)
        : <String, dynamic>{
            'seatCount': b.seatCount,
            'excludedSeats': b.excludedSeats,
            'days': <String, dynamic>{},
          };
    final Json cDays = checkin['days'] is Map<dynamic, dynamic>
        ? Map<String, dynamic>.from(checkin['days'] as Map<dynamic, dynamic>)
        : <String, dynamic>{};
    final String dk = keyFor(date);
    final Json dayRec = cDays[dk] is Map<dynamic, dynamic>
        ? Map<String, dynamic>.from(cDays[dk] as Map<dynamic, dynamic>)
        : <String, dynamic>{
            'leaveSeats': <int>[],
            'missing': <String, dynamic>{},
            'registered': <String>[],
          };
    final Json missing = dayRec['missing'] is Map<dynamic, dynamic>
        ? Map<String, dynamic>.from(dayRec['missing'] as Map<dynamic, dynamic>)
        : <String, dynamic>{};
    final List<String> registered = dayRec['registered'] is List<dynamic>
        ? (dayRec['registered'] as List<dynamic>)
              .map((dynamic v) => v.toString())
              .toList()
        : <String>[];
    final List<int> sorted = selected.toList()..sort();

    if (isLeave) {
      dayRec['leaveSeats'] = sorted;
      for (final String k in missing.keys.toList()) {
        final List<int> cleaned = Board.cleanSeats(
          missing[k],
          b.seatCount,
        ).where((int s) => !selected.contains(s)).toList();
        if (cleaned.isEmpty) {
          missing.remove(k);
        } else {
          missing[k] = cleaned;
        }
      }
    } else {
      if (!registered.contains(targetKey)) registered.add(targetKey);
      if (sorted.isEmpty) {
        missing.remove(targetKey);
      } else {
        missing[targetKey] = sorted;
      }
    }
    dayRec['missing'] = missing;
    dayRec['registered'] = registered;
    cDays[dk] = dayRec;
    checkin['days'] = cDays;
    next['checkin'] = checkin;

    setState(() => busy = true);
    try {
      final Board saved = await r.putBoard(next);
      if (mounted) {
        setState(() => accept(saved));
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已同步缺交登记')));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> disconnect() async {
    setState(() => busy = true);
    try {
      _stopSse();
      await store.delete(key: 'room_v2');
      await store.delete(key: 'room');
      await store.delete(key: 'cached_board_v2');
      room?.client.close();
      room = null;
      board = null;
      announcements = const <AnnouncementItem>[];
      code.clear();
      selectedClassId = null;
      warning = null;
      _classMissing = false;
    } catch (_) {
      warning = '未能清除连接信息，请重试';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> menu(String choice) async {
    if (choice == 'update') {
      await checkUpdates(context);
      return;
    }
    if (choice == 'about') {
      final String gpl = await rootBundle.loadString('assets/LICENSE');
      final String exc = await rootBundle.loadString(
        'assets/PLUGIN-EXCEPTION.md',
      );
      if (mounted) {
        showAboutDialog(
          context: context,
          applicationName: '作业帖 Android',
          applicationVersion: 'v$currentVersion (GNU GPL-3.0)',
          children: <Widget>[
            const Text(
              'v1.x 历史版本永久保持 MIT 协议；自 v2.0.0 起采用 GNU GPL-3.0 协议并附带第三方插件例外条款。',
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              title: const Text('GNU GPL-3.0 许可证全文'),
              children: <Widget>[SelectableText(gpl)],
            ),
            ExpansionTile(
              title: const Text('插件例外条款（GPLv3 §7）'),
              children: <Widget>[SelectableText(exc)],
            ),
          ],
        );
      }
      return;
    }
    await disconnect();
  }

  Widget _wrapWithSplash(Widget child) {
    if (!_showSplash) return child;
    return Stack(
      children: <Widget>[
        child,
        Positioned.fill(
          child: ZuoyetieSplashOverlay(
            ready: !loading,
            imageUrl: room == null
                ? ''
                : '${room!.address.trim().replaceFirst(RegExp(r'/+$'), '')}/api/v1/public/splash',
            onFinished: () {
              if (mounted) setState(() => _showSplash = false);
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading && !_showSplash) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final Board? data = board;
    if (data == null) {
      return _wrapWithSplash(_buildConnectPage());
    }
    final policy = room?.policy;
    final theme = policy?['theme'];
    final seed = theme == 'christmas' ? const Color(0xffa63335) : green;
    final scale = (policy?['scale'] as num?)?.toDouble().clamp(.8, 1.5) ?? 1.0;
    return _wrapWithSplash(
      Theme(
        data: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: seed,
          brightness: theme == 'dark' ? Brightness.dark : Brightness.light,
        ),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              (MediaQuery.textScalerOf(context).scale(16) /
                      16 *
                      scale.clamp(0.8, 1.5))
                  .clamp(0.8, 2.0),
            ),
          ),
          child: Builder(
            builder: (ctx) =>
                _buildBoardScaffold(data, Theme.of(ctx).colorScheme),
          ),
        ),
      ),
    );
  }

  Widget _buildConnectPage() => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset('assets/logo.png', width: 68),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    orgName != '作业帖' ? orgName : '连接作业帖集控中心',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '支持校园局域网 HTTP 与公网 HTTPS 地址；输入班级只读码可查作业/缺交，输入编辑码可在线编辑。',
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: address,
                          enabled: !busy,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: '集控服务器地址（HTTP / HTTPS）',
                            hintText: 'http://192.168.1.10:8080',
                            prefixIcon: Icon(Icons.dns_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: '探测服务器公开班级',
                        onPressed: discovering || busy ? null : discoverServer,
                        icon: discovering
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.radar_rounded),
                      ),
                    ],
                  ),
                  if (discoveredClasses.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedClassId,
                      decoration: const InputDecoration(
                        labelText: '选择公开班级（私有班可直接留空并输入班级码）',
                        prefixIcon: Icon(Icons.school_outlined),
                      ),
                      items: <DropdownMenuItem<String>>[
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text('留空，使用班级码'),
                        ),
                        for (final ClassSummary c in discoveredClasses)
                          DropdownMenuItem<String>(
                            value: c.id,
                            child: Text(c.name),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (String? v) => setState(
                              () => selectedClassId = v == '' ? null : v,
                            ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: code,
                    enabled: !busy,
                    obscureText: true,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: '班级只读码 / 编辑码（公开只读班可留空）',
                      prefixIcon: Icon(Icons.key),
                    ),
                    onSubmitted: (_) => unawaited(refresh()),
                  ),
                  if (warning != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      warning!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: busy ? null : () => unawaited(refresh()),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(busy ? '连接中…' : '连接并实时同步'),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: busy ? null : () => checkUpdates(context),
                    icon: const Icon(Icons.system_update_rounded),
                    label: const Text('检查更新'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Color _subjectColor(Board data, String id) {
    final custom = (data.data['subjects'] as List)
        .whereType<Map<dynamic, dynamic>>()
        .where((e) => e['id'] == id)
        .firstOrNull?['color'];
    final isDark = room?.policy['theme'] == 'dark';
    return subjectColorFor(
      custom,
      data.names.keys.toList().indexOf(id),
      dark: isDark,
    );
  }

  Widget _buildBoardScaffold(Board data, ColorScheme scheme) {
    final winter = room?.policy['theme'] == 'christmas' && viewTab == 0;
    Widget branch(int index, Widget card) =>
        winter ? ChristmasBranch(index: index, child: card) : card;
    final bool today = DateUtils.isSameDay(date, DateTime.now());
    final Map<String, List<Json>> lists = data.day(date);
    final int count = lists.values.fold<int>(
      0,
      (int n, List<Json> l) => n + l.length,
    );
    final List<int> leaveSeats = data.leaveSeatsFor(date);
    int missingCount = 0;
    for (final List<Json> items in lists.values) {
      for (final Json item in items) {
        final String id = (item['id'] ?? '').toString();
        if (id.isNotEmpty)
          missingCount += data.missingSeatsFor(date, id).length;
      }
    }
    final int expectedCount = (data.activeSeatCount - leaveSeats.length).clamp(
      0,
      data.activeSeatCount,
    );
    final bool editable = room?.canEdit ?? (role == 'edit');

    return Scaffold(
      backgroundColor: winter ? const Color(0xff112f48) : null,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              [
                orgName,
                className,
                (room?.policy['customTitleBadge'] ?? '').toString(),
              ].where((s) => s.isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
            Text(
              editable
                  ? '编辑模式 · $updated'
                  : role == 'read'
                  ? '本班只读 · $updated'
                  : '公开只读 · $updated',
              style: const TextStyle(fontSize: 11.5, color: Color(0xff526b64)),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '手动同步',
            onPressed: busy ? null : () => unawaited(refresh()),
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
          PopupMenuButton<String>(
            enabled: !busy,
            onSelected: (String c) => unawaited(menu(c)),
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(value: 'update', child: Text('检查更新')),
              PopupMenuItem<String>(value: 'about', child: Text('关于与许可证')),
              PopupMenuItem<String>(value: 'exit', child: Text('切换班级 / 断开连接')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 112),
            physics: const AlwaysScrollableScrollPhysics(),
            children: <Widget>[
              if (announcements.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: announcements.first.tone == 'urgent'
                        ? const Color(0xffffebee)
                        : announcements.first.tone == 'warning'
                        ? const Color(0xfffff8e1)
                        : const Color(0xffe8f5e9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.campaign_rounded,
                        size: 18,
                        color: green,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          announcements
                              .map(
                                (AnnouncementItem a) => a.detail.isEmpty
                                    ? a.text
                                    : '${a.text}\n${a.detail}',
                              )
                              .join('  ·  '),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (warning != null)
                Card(
                  color: const Color(0xffffebee),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const Icon(Icons.error_outline, color: Colors.red),
                    title: Text(
                      warning!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    trailing: _classMissing
                        ? TextButton(
                            onPressed: disconnect,
                            child: const Text('重选班级'),
                          )
                        : TextButton(
                            onPressed: () => unawaited(refresh()),
                            child: const Text('重试'),
                          ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 6,
                  ),
                  child: Column(
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          IconButton(
                            color: Colors.white,
                            tooltip: '前一天',
                            onPressed: () => shift(-1),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          Expanded(
                            child: TextButton(
                              onPressed: pickDate,
                              child: Text(
                                '${date.month}月${date.day}日  周${"一二三四五六日"[date.weekday - 1]}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            color: Colors.white,
                            tooltip: '后一天',
                            onPressed: () => shift(1),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      Text(
                        viewTab == 0
                            ? '${today ? "今天" : "${date.year} 年"}  ·  ${lists.length} 科  $count 项作业'
                            : '应交 $expectedCount 人  ·  请假 ${leaveSeats.length} 人  ·  缺交 $missingCount 人次',
                        style: const TextStyle(color: Color(0xffb9e4c8)),
                      ),
                      if (!today)
                        TextButton(
                          onPressed: () => setState(
                            () => date = DateUtils.dateOnly(DateTime.now()),
                          ),
                          child: const Text(
                            '回到今天',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (viewTab == 1) ...<Widget>[
                _buildCheckinView(
                  data: data,
                  lists: lists,
                  leaveSeats: leaveSeats,
                  expectedCount: expectedCount,
                  editable: editable,
                ),
              ] else ...<Widget>[
                if (count == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 60),
                    child: Column(
                      children: <Widget>[
                        Icon(
                          Icons.task_alt,
                          size: 44,
                          color: winter ? Colors.amber : green,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '这一天还没有作业',
                          style: winter
                              ? const TextStyle(color: Colors.white)
                              : null,
                        ),
                      ],
                    ),
                  ),
                for (final (index, group) in lists.entries.indexed)
                  branch(
                    index,
                    Container(
                      margin: EdgeInsets.only(top: winter ? 0 : 14),
                      padding: EdgeInsets.all(winter ? 14 : 20),
                      decoration: BoxDecoration(
                        color: winter
                            ? const Color(0xfffffaea)
                            : scheme.surfaceContainerLow,
                        border: winter
                            ? Border.all(
                                color: const Color(0xffffd992),
                                width: 2,
                              )
                            : null,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            data.names[group.key] ?? group.key,
                            style: TextStyle(
                              color: winter
                                  ? const Color(0xff993041)
                                  : _subjectColor(data, group.key),
                              fontWeight: FontWeight.w800,
                              fontSize: 19,
                            ),
                          ),
                          for (final Json item in group.value) ...<Widget>[
                            const Divider(height: 24, color: paper),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        <dynamic>[
                                              item['book'],
                                              item['detail'],
                                              item['lessonTitle'],
                                            ]
                                            .whereType<String>()
                                            .where((String v) => v.isNotEmpty)
                                            .join('  '),
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                          color:
                                              scheme.brightness ==
                                                  Brightness.dark
                                              ? scheme.onSurface
                                              : ink,
                                        ),
                                      ),
                                      if ((item['due'] ?? '') != '')
                                        Text(
                                          item['due'].toString(),
                                          style: TextStyle(
                                            color:
                                                scheme.brightness ==
                                                    Brightness.dark
                                                ? const Color(0xffffc190)
                                                : const Color(0xffad4e11),
                                          ),
                                        ),
                                      if ((item['note'] ?? '') != '')
                                        Text(item['note'].toString()),
                                    ],
                                  ),
                                ),
                                if (editable &&
                                    room != null &&
                                    (item['id'] ?? '')
                                        .toString()
                                        .isNotEmpty) ...<Widget>[
                                  IconButton(
                                    tooltip: '编辑',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: Color(0xff526b64),
                                    ),
                                    onPressed: () => unawaited(
                                      addOrEditHomework(
                                        editSubjectId: group.key,
                                        editItem: item,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '删除',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: Colors.redAccent,
                                    ),
                                    onPressed: () => unawaited(
                                      deleteHomework(
                                        group.key,
                                        item['id'].toString(),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if ((item['id'] ?? '').toString().isNotEmpty &&
                                data
                                    .missingSeatsFor(
                                      date,
                                      item['id'].toString(),
                                    )
                                    .isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: _missingStrip(
                                  data.missingSeatsFor(
                                    date,
                                    item['id'].toString(),
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: viewTab,
        onDestinationSelected: (i) => setState(() => viewTab = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.menu_book_rounded),
            label: '作业列表',
          ),
          NavigationDestination(
            icon: const Icon(Icons.fact_check_rounded),
            label: missingCount > 0 ? '缺交登记 ($missingCount)' : '缺交登记',
          ),
        ],
      ),
      floatingActionButton: viewTab == 0 && editable && room != null
          ? FloatingActionButton.extended(
              backgroundColor: green,
              foregroundColor: Colors.white,
              onPressed: () => unawaited(addOrEditHomework()),
              icon: const Icon(Icons.add),
              label: const Text('新增作业'),
            )
          : null,
    );
  }

  Widget _missingStrip(List<int> seats) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xfffff0ee),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      '缺交 ${seats.length} 人：${seats.map((int s) => '$s号').join('、')}',
      style: const TextStyle(
        color: Color(0xffc0392b),
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _buildCheckinView({
    required Board data,
    required Map<String, List<Json>> lists,
    required List<int> leaveSeats,
    required int expectedCount,
    required bool editable,
  }) {
    if (role == 'public' && !data.hasCheckinPayload) {
      return Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          children: <Widget>[
            const Icon(Icons.lock_outline_rounded, size: 40, color: green),
            const SizedBox(height: 10),
            const Text(
              '缺交登记仅限本班访问',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '为保护学生隐私，公开只读不返回缺交座号。请断开后输入本班只读码或编辑码连接。',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: disconnect, child: const Text('输入班级码重连')),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.event_busy_rounded,
                    color: Color(0xffc97a00),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '当日请假人员',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '参与 ${data.activeSeatCount} · 应交 $expectedCount',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xff526b64),
                      ),
                    ),
                  ),
                  if (editable && room != null)
                    TextButton(
                      onPressed: () =>
                          unawaited(openCheckinEditor('__leave__', '登记请假座号')),
                      child: const Text('登记'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (leaveSeats.isEmpty)
                const Text('当日无人请假', style: TextStyle(color: Color(0xff526b64)))
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final int seat in leaveSeats)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xfffff4dc),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$seat号',
                          style: const TextStyle(
                            color: Color(0xff9a5b00),
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (lists.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: <Widget>[
                Icon(Icons.assignment_outlined, size: 42, color: green),
                SizedBox(height: 10),
                Text('这一天没有可查看的作业登记'),
              ],
            ),
          ),
        for (final MapEntry<String, List<Json>> group in lists.entries)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  data.names[group.key] ?? group.key,
                  style: const TextStyle(
                    color: green,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                for (final Json item in group.value) ...<Widget>[
                  const Divider(height: 22, color: paper),
                  Builder(
                    builder: (BuildContext context) {
                      final String id = (item['id'] ?? '').toString();
                      final List<int> missing = id.isEmpty
                          ? const <int>[]
                          : data.missingSeatsFor(date, id);
                      // H11: Properly distinguish 未登记 vs 全员已交 vs 缺交 N 人
                      final bool registered =
                          id.isNotEmpty && data.isRegisteredFor(date, id);
                      final String badgeText = !registered
                          ? '未登记'
                          : missing.isEmpty
                          ? '全员已交'
                          : '缺交 ${missing.length} 人';
                      final Color badgeBg = !registered
                          ? const Color(0xffedf2ef)
                          : missing.isEmpty
                          ? const Color(0xffe7f7ee)
                          : const Color(0xffffecea);
                      final Color badgeFg = !registered
                          ? const Color(0xff526b64)
                          : missing.isEmpty
                          ? const Color(0xff1e8449)
                          : const Color(0xffc0392b);

                      return InkWell(
                        onTap: editable && room != null && id.isNotEmpty
                            ? () => unawaited(
                                openCheckinEditor(
                                  id,
                                  '${data.names[group.key] ?? group.key} · ${item['book'] ?? ''}',
                                ),
                              )
                            : null,
                        borderRadius: BorderRadius.circular(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    <dynamic>[item['book'], item['detail']]
                                        .whereType<String>()
                                        .where((String v) => v.isNotEmpty)
                                        .join('  '),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: ink,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    badgeText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: badgeFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (missing.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: <Widget>[
                                  for (final int seat in missing)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xffffecea),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        '$seat号',
                                        style: const TextStyle(
                                          color: Color(0xffc0392b),
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  void shift(int n) =>
      setState(() => date = DateTime(date.year, date.month, date.day + n));

  Future<void> pickDate() async {
    final DateTime? choice = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (choice != null && mounted) setState(() => date = choice);
  }
}

class Entry extends StatefulWidget {
  const Entry(
    this.room,
    this.date,
    this.names, {
    super.key,
    this.currentBoard,
    this.editSubjectId,
    this.editItem,
  });
  final Classroom room;
  final DateTime date;
  final Map<String, String> names;
  final Board? currentBoard;
  final String? editSubjectId;
  final Json? editItem;

  @override
  State<Entry> createState() => _Entry();
}

class _Entry extends State<Entry> {
  late String subject =
      widget.editSubjectId ??
      (widget.names.isNotEmpty ? widget.names.keys.first : 'other');
  String? error;
  bool busy = false;
  late final Map<String, String> values = <String, String>{
    'book': (widget.editItem?['book'] ?? '').toString(),
    'detail': (widget.editItem?['detail'] ?? '').toString(),
    'due': (widget.editItem?['due'] ?? '').toString(),
    'note': (widget.editItem?['note'] ?? '').toString(),
  };
  late final String id = (widget.editItem?['id'] ?? '').toString().isNotEmpty
      ? widget.editItem!['id'].toString()
      : Classroom.id();
  late final int ts =
      (widget.editItem?['ts'] as num?)?.toInt() ??
      DateTime.now().millisecondsSinceEpoch;

  Future<void> save() async {
    if (busy) return;
    if (values['book']!.trim().isEmpty) {
      setState(() => error = '请填写作业名称');
      return;
    }
    setState(() => busy = true);
    try {
      Board result;
      if (widget.editItem != null && widget.currentBoard != null) {
        final Json next =
            jsonDecode(jsonEncode(widget.currentBoard!.data)) as Json;
        final String dk = keyFor(widget.date);
        final Json days = next['days'] is Map<dynamic, dynamic>
            ? Map<String, dynamic>.from(next['days'] as Map<dynamic, dynamic>)
            : <String, dynamic>{};
        final Json dayMap = days[dk] is Map<dynamic, dynamic>
            ? Map<String, dynamic>.from(days[dk] as Map<dynamic, dynamic>)
            : <String, dynamic>{};
        final String origSub = widget.editSubjectId ?? subject;
        final List<dynamic> origList = List<dynamic>.from(
          (dayMap[origSub] as List<dynamic>?) ?? const <dynamic>[],
        );
        final originalIndex = origList.indexWhere(
          (dynamic it) =>
              it is Map<dynamic, dynamic> && it['id']?.toString() == id,
        );
        if (originalIndex < 0) throw const SyncError('作业已变更，请刷新');
        origList.removeWhere(
          (dynamic it) =>
              it is Map<dynamic, dynamic> && it['id']?.toString() == id,
        );
        if (origList.isEmpty) {
          dayMap.remove(origSub);
        } else {
          dayMap[origSub] = origList;
        }
        final List<dynamic> dstList = List<dynamic>.from(
          (dayMap[subject] as List<dynamic>?) ?? const <dynamic>[],
        );
        dstList.insert(
          origSub == subject ? originalIndex : dstList.length,
          editFields(widget.editItem!, values),
        );
        dayMap[subject] = dstList;
        days[dk] = dayMap;
        next['days'] = days;
        result = await widget.room.putBoard(next);
      } else {
        result = await widget.room.appendItem(<String, dynamic>{
          'date': keyFor(widget.date),
          'subject': subject,
          'item': <String, dynamic>{
            'id': id,
            'ts': ts,
            'manual': true,
            'book': values['book']!.trim(),
            'detail': values['detail']!.trim(),
            'due': values['due']!.trim(),
            'note': values['note']!.trim(),
            'lessonTitle': '',
          },
        });
      }
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, String> subjectChoices = widget.names.isNotEmpty
        ? widget.names
        : subjects;
    return PopScope(
      canPop: !busy,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          20,
          22,
          22 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '${widget.editItem != null ? "编辑" : "新增"} ${widget.date.month}月${widget.date.day}日 作业',
              style: const TextStyle(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final MapEntry<String, String> entry
                    in subjectChoices.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: subject == entry.key,
                    onSelected: busy
                        ? null
                        : (_) => setState(() => subject = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            for (final (String key, String label, String hint)
                in const <(String, String, String)>[
                  ('book', '作业名称', '如 练习册、试卷、背诵'),
                  ('detail', '具体内容', '如 第 12 页 1-5 题'),
                  ('due', '截止时间', '如 明早交、晚修前'),
                  ('note', '备注', '选填'),
                ]) ...<Widget>[
              TextFormField(
                enabled: !busy,
                initialValue: values[key],
                decoration: InputDecoration(labelText: label, hintText: hint),
                onChanged: (String v) => values[key] = v,
              ),
              const SizedBox(height: 10),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            FilledButton(
              onPressed: busy ? null : () => unawaited(save()),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(busy ? '同步中…' : '保存并同步'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

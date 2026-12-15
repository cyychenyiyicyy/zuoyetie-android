import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'board.dart';
import 'updates.dart';

void main() => runApp(const App());
const green = Color(0xff176552);
const ink = Color(0xff143831);
const paper = Color(0xfff4f7f5);
const store = FlutterSecureStorage();

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: '作业帖',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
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
  });

  final Board? initialBoard;
  final DateTime? initialDate;
  final int initialTab;

  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> with WidgetsBindingObserver {
  final address = TextEditingController(), code = TextEditingController();
  Classroom? room;
  Board? board;
  late DateTime date = widget.initialDate ?? DateUtils.dateOnly(DateTime.now());
  late int viewTab = widget.initialTab; // 0 = 作业看板, 1 = 缺交登记
  Timer? timer;
  bool busy = false, loading = true, visible = true, adding = false;
  String? warning;
  String updated = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialBoard != null) {
      board = widget.initialBoard;
      loading = false;
      updated = '刚刚';
    } else {
      restore();
    }
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (visible && room != null && !adding) refresh();
    });
  }

  Future<void> restore() async {
    try {
      final raw = await store.read(key: 'room');
      if (raw != null && mounted) {
        final pair = jsonDecode(raw);
        address.text = pair[0];
        code.text = pair[1];
        await refresh();
      }
    } catch (_) {
      warning = '无法读取连接信息，请重新输入';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    if (visible && room != null && !adding) refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    room?.client.close();
    address.dispose();
    code.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void accept(Board data) {
    if (board == null || data.revision >= board!.revision) board = data;
    warning = null;
    updated = TimeOfDay.now().format(context);
  }

  Future<void> refresh() async {
    if (busy) return;
    final target = room ?? Classroom(address.text.trim(), code.text.trim());
    setState(() => busy = true);
    try {
      final data = await target.fetch();
      if (room == null)
        await store.write(
          key: 'room',
          value: jsonEncode([target.address, target.code]),
        );
      if (!mounted) return;
      room = target;
      accept(data);
    } catch (e) {
      if (room == null) target.client.close();
      warning = e is SyncError ? e.message : '无法保存连接，请检查设备安全存储';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add() async {
    adding = true;
    final result = await showModalBottomSheet<Board>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: paper,
      builder: (_) => Entry(room!, date, board!.active),
    );
    adding = false;
    if (result != null && mounted) {
      setState(() => accept(result));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('作业已同步到班级')));
    }
  }

  Future<void> menu(String choice) async {
    if (choice == 'update') {
      await checkUpdates(context);
      return;
    }
    if (choice == 'about') {
      final mit = await rootBundle.loadString('assets/LICENSE');
      if (mounted)
        showAboutDialog(
          context: context,
          applicationName: '作业帖',
          applicationVersion: 'Android $currentVersion',
          children: [
            ExpansionTile(
              title: const Text('MIT 许可证'),
              children: [SelectableText(mit)],
            ),
          ],
        );
      return;
    }
    setState(() => busy = true);
    try {
      await store.delete(key: 'room');
      room?.client.close();
      room = null;
      board = null;
      code.clear();
      warning = null;
    } catch (_) {
      warning = '未能清除连接信息，请重试';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final data = board;
    if (data == null)
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Image.asset('assets/logo.png', width: 70),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        '连接班级作业帖',
                        style: TextStyle(
                          color: ink,
                          fontSize: 29,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('使用教室电脑上的服务端地址和授权码。'),
                      const SizedBox(height: 34),
                      TextField(
                        controller: address,
                        enabled: !busy,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: '服务端地址',
                          hintText: 'https://homework.example.org',
                          prefixIcon: Icon(Icons.dns_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: code,
                        enabled: !busy,
                        obscureText: true,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: '授权码',
                          prefixIcon: Icon(Icons.key),
                        ),
                        onSubmitted: (_) => refresh(),
                      ),
                      if (warning != null)
                        Text(
                          warning!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: busy ? null : refresh,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(busy ? '连接中…' : '连接并同步'),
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
    final today = DateUtils.isSameDay(date, DateTime.now());
    final lists = data.day(date);
    final count = lists.values.fold(0, (n, l) => n + l.length);
    final leaveSeats = data.leaveSeatsFor(date);
    var missingCount = 0;
    for (final items in lists.values) {
      for (final item in items) {
        final id = (item['id'] ?? '').toString();
        if (id.isNotEmpty) {
          missingCount += data.missingSeatsFor(date, id).length;
        }
      }
    }
    final expectedCount = (data.activeSeatCount - leaveSeats.length).clamp(
      0,
      data.activeSeatCount,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('作业帖', style: TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          TextButton.icon(
            onPressed: busy ? null : refresh,
            icon: const Icon(Icons.sync, size: 18),
            label: Text(busy ? '同步中' : '$updated 已同步'),
          ),
          PopupMenuButton<String>(
            enabled: !busy,
            onSelected: menu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'update', child: Text('检查更新')),
              PopupMenuItem(value: 'about', child: Text('关于与许可证')),
              PopupMenuItem(value: 'exit', child: Text('断开连接')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (warning != null)
                ListTile(
                  title: Text(warning!),
                  textColor: Colors.red,
                  onTap: refresh,
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 18,
                    horizontal: 6,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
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
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: <ButtonSegment<int>>[
                  const ButtonSegment<int>(
                    value: 0,
                    icon: Icon(Icons.menu_book_rounded, size: 18),
                    label: Text('作业列表'),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: const Icon(Icons.fact_check_rounded, size: 18),
                    label: Text(
                      missingCount > 0 || leaveSeats.isNotEmpty
                          ? '缺交登记 ($missingCount)'
                          : '缺交登记',
                    ),
                  ),
                ],
                selected: <int>{viewTab},
                onSelectionChanged: (v) => setState(() => viewTab = v.first),
              ),
              if (viewTab == 1) ...[
                _buildCheckinView(
                  data: data,
                  lists: lists,
                  leaveSeats: leaveSeats,
                  expectedCount: expectedCount,
                  missingCount: missingCount,
                ),
              ] else ...[
                if (count == 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Column(
                      children: [
                        Icon(Icons.task_alt, size: 44, color: green),
                        SizedBox(height: 12),
                        Text('这一天还没有作业'),
                      ],
                    ),
                  ),
                for (final group in lists.entries)
                  Container(
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          data.names[group.key] ?? group.key,
                          style: const TextStyle(
                            color: green,
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                          ),
                        ),
                        for (final item in group.value) ...[
                          const Divider(height: 24, color: paper),
                          Text(
                            [item['book'], item['detail'], item['lessonTitle']]
                                .whereType<String>()
                                .where((v) => v.isNotEmpty)
                                .join('  '),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                          if ((item['due'] ?? '') != '')
                            Text(
                              item['due'],
                              style: const TextStyle(color: Color(0xffad4e11)),
                            ),
                          if ((item['note'] ?? '') != '') Text(item['note']),
                          if ((item['id'] ?? '').toString().isNotEmpty &&
                              data
                                  .missingSeatsFor(date, item['id'].toString())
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
              ],
            ],
          ),
        ),
      ),
      floatingActionButton: viewTab == 0
          ? FloatingActionButton.extended(
              backgroundColor: green,
              foregroundColor: Colors.white,
              onPressed: add,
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
      '缺交 ${seats.length} 人：${seats.map((s) => '$s号').join('、')}',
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
    required int missingCount,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Leave & Class Summary Card
        Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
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
                ],
              ),
              const SizedBox(height: 10),
              if (leaveSeats.isEmpty)
                const Text(
                  '当日无人请假',
                  style: TextStyle(color: Color(0xff526b64)),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final seat in leaveSeats)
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
              children: [
                Icon(Icons.assignment_outlined, size: 42, color: green),
                SizedBox(height: 10),
                Text('这一天没有可查看的作业登记'),
              ],
            ),
          ),
        for (final group in lists.entries)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  data.names[group.key] ?? group.key,
                  style: const TextStyle(
                    color: green,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                for (final item in group.value) ...[
                  const Divider(height: 22, color: paper),
                  Builder(
                    builder: (context) {
                      final id = (item['id'] ?? '').toString();
                      final missing = id.isEmpty
                          ? const <int>[]
                          : data.missingSeatsFor(date, id);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  [item['book'], item['detail']]
                                      .whereType<String>()
                                      .where((v) => v.isNotEmpty)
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
                                  color: missing.isEmpty
                                      ? const Color(0xffe7f7ee)
                                      : const Color(0xffffecea),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  missing.isEmpty
                                      ? '全员已交'
                                      : '缺交 ${missing.length} 人',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: missing.isEmpty
                                        ? const Color(0xff1e8449)
                                        : const Color(0xffc0392b),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (missing.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final seat in missing)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xffffecea),
                                      borderRadius: BorderRadius.circular(999),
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
    final choice = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (choice != null && mounted) setState(() => date = choice);
  }
}

class Entry extends StatefulWidget {
  const Entry(this.room, this.date, this.names, {super.key});
  final Classroom room;
  final DateTime date;
  final Map<String, String> names;
  @override
  State<Entry> createState() => _Entry();
}

class _Entry extends State<Entry> {
  late String subject = widget.names.keys.first;
  String? error;
  bool busy = false;
  final values = {'book': '', 'detail': '', 'due': '', 'note': ''};
  final id = Classroom.id(), ts = DateTime.now().millisecondsSinceEpoch;
  Future<void> save() async {
    if (busy) return;
    if (values['book']!.isEmpty) {
      setState(() => error = '请填写作业名称');
      return;
    }
    setState(() => busy = true);
    try {
      final result = await widget.room.fetch({
        'date': keyFor(widget.date),
        'subject': subject,
        'item': {
          'id': id,
          'ts': ts,
          'manual': true,
          ...values,
          'lessonTitle': '',
        },
      });
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = e.toString();
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        20,
        22,
        MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.date.month}月${widget.date.day}日 · 新增作业',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: subject,
            decoration: const InputDecoration(labelText: '科目'),
            items: [
              for (final v in widget.names.entries)
                DropdownMenuItem(value: v.key, child: Text(v.value)),
            ],
            onChanged: busy ? null : (v) => setState(() => subject = v!),
          ),
          for (final field in const {
            'book': '作业名称（必填）',
            'detail': '内容或页码',
            'due': '截止时间',
            'note': '备注',
          }.entries) ...[
            const SizedBox(height: 12),
            TextField(
              enabled: !busy,
              decoration: InputDecoration(labelText: field.value),
              maxLines: field.key == 'detail' ? 3 : 1,
              onChanged: (v) => values[field.key] = v.trim(),
            ),
          ],
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? '同步中…' : '保存并同步'),
          ),
        ],
      ),
    ),
  );
}

import 'dart:async';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/app.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/unified_class_session.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/data/repositories/theme_pack_store.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';

import 'board.dart';
import 'updates.dart';

const Color green = Color(0xFF006D40);
const Color ink = Color(0xFF143831);
const Color paper = Color(0xFFF4F7F5);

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

const FlutterSecureStorage _secureStore = FlutterSecureStorage();
const String _kServerUrlKey = 'zyt_unified_server_url';
const String _kClassIdKey = 'zyt_unified_class_id';
const String _kClassSlugKey = 'zyt_unified_class_slug';
const String _kTokenKey = 'zyt_unified_token';
const String _kRoleKey = 'zyt_unified_role';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await ThemePack.loadBundled(rootBundle);
  } catch (_) {}
  ThemePackStore? store;
  var installed = const <ThemePack>[];
  try {
    final repo = LocalHomeworkRepository();
    final dir = await repo.getDataDirectoryPath();
    store = ThemePackStore(dir);
    installed = await store.load();
  } catch (_) {}
  runApp(App(themeStore: store, initialThemes: installed));
}

/// Unified Android entry rendering the exact same Flutter desktop interface
/// (`ZuoyetieApp` + `MainBoardScreen`) with Android secure session persistence
/// and Central Control v2 server / QR link connection.
class App extends StatelessWidget {
  const App({
    super.key,
    this.enableSplash = true,
    this.initialLocalMode = false,
    this.themeStore,
    this.initialThemes = const <ThemePack>[],
  });

  final bool enableSplash;
  final bool initialLocalMode;
  final ThemePackStore? themeStore;
  final List<ThemePack> initialThemes;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        if (themeStore != null)
          themeStoreProvider.overrideWithValue(themeStore),
        if (initialThemes.isNotEmpty)
          initialThemesProvider.overrideWithValue(initialThemes),
        unifiedSessionPersistProvider.overrideWithValue(
          ({
            required String serverUrl,
            required String classId,
            required String classSlug,
            required String token,
            required String role,
          }) async {
            try {
              if (serverUrl.isEmpty) {
                await _secureStore.delete(key: _kServerUrlKey);
                await _secureStore.delete(key: _kClassIdKey);
                await _secureStore.delete(key: _kClassSlugKey);
                await _secureStore.delete(key: _kTokenKey);
                await _secureStore.delete(key: _kRoleKey);
              } else {
                await _secureStore.write(key: _kServerUrlKey, value: serverUrl);
                await _secureStore.write(key: _kClassIdKey, value: classId);
                await _secureStore.write(key: _kClassSlugKey, value: classSlug);
                await _secureStore.write(key: _kTokenKey, value: token);
                await _secureStore.write(key: _kRoleKey, value: role);
              }
            } catch (_) {}
          },
        ),
        externalSyncHookProvider.overrideWith((ref) {
          return ExternalBoardSyncHook(
            isReadOnly: () {
              final sess = ref.read(unifiedClassSessionProvider);
              if (sess.serverUrl.isEmpty) return false; // Local offline mode
              return !sess.editable;
            },
            onBoardEdited: (HomeworkDb nextDb) {
              final sess = ref.read(unifiedClassSessionProvider);
              if (sess.serverUrl.isNotEmpty) {
                ref
                    .read(unifiedClassSessionProvider.notifier)
                    .schedulePushBoard(nextDb);
              }
            },
            onRequestAccess: (ctx) =>
                showUnifiedUnlockDialog(ctx as BuildContext),
          );
        }),
        unifiedTopBarOverrideProvider.overrideWithValue(
          (ctx) => _AndroidUnifiedTopBar(),
        ),
      ],
      child: _AndroidUnifiedRoot(
        enableSplash: enableSplash,
        initialLocalMode: initialLocalMode,
      ),
    );
  }
}

class _AndroidUnifiedTopBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sess = ref.watch(unifiedClassSessionProvider);
    if (sess.serverUrl.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: <Widget>[
            Image.asset('assets/icons/icon64.png', width: 22, height: 22),
            const SizedBox(width: 8),
            const Text(
              '作业帖 · 本地模式',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _openAndroidServerDialog(context),
              icon: const Icon(Icons.dns_rounded, size: 16),
              label: const Text('连接学校集控'),
            ),
          ],
        ),
      );
    }
    return UnifiedClassTopBar(
      showServerButton: true,
      onOpenServerSettings: () => _openAndroidServerDialog(context),
    );
  }
}

class _AndroidUnifiedRoot extends ConsumerStatefulWidget {
  const _AndroidUnifiedRoot({
    required this.enableSplash,
    required this.initialLocalMode,
  });

  final bool enableSplash;
  final bool initialLocalMode;

  @override
  ConsumerState<_AndroidUnifiedRoot> createState() =>
      _AndroidUnifiedRootState();
}

class _AndroidUnifiedRootState extends ConsumerState<_AndroidUnifiedRoot> {
  bool _bootstrapped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _bootstrapped) return;
      _bootstrapped = true;
      if (!widget.initialLocalMode) {
        unawaited(_restoreSavedConnection());
      }
    });
  }

  Future<void> _restoreSavedConnection() async {
    try {
      final serverUrl = (await _secureStore.read(key: _kServerUrlKey)) ?? '';
      final classId = (await _secureStore.read(key: _kClassIdKey)) ?? '';
      final token = (await _secureStore.read(key: _kTokenKey)) ?? '';
      final role = (await _secureStore.read(key: _kRoleKey)) ?? 'public';
      if (serverUrl.trim().isNotEmpty && mounted) {
        await ref
            .read(unifiedClassSessionProvider.notifier)
            .connect(
              serverUrl: serverUrl.trim(),
              preferredClass: classId.trim(),
              savedToken: token.trim(),
              savedRole: role.trim().isEmpty ? 'public' : role.trim(),
            );
      }
    } catch (_) {
      // Fall back cleanly to local mode if secure storage is unavailable in test environments
    }
  }

  @override
  Widget build(BuildContext context) {
    final sess = ref.watch(unifiedClassSessionProvider);
    return ZuoyetieApp(
      enableSplash: widget.enableSplash,
      overlayBuilder: (sess.serverUrl.isNotEmpty && sess.needsAuth && !sess.loading)
          ? (ctx) => Material(
              color: const Color(0xD8111A15),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Card(
                    margin: const EdgeInsets.all(20),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Image.asset('assets/icons/icon128.png', width: 56),
                          const SizedBox(height: 12),
                          Text(
                            sess.orgName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            sess.error.isNotEmpty
                                ? sess.error
                                : '请输入班级通行码解锁作业看板',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: <Widget>[
                              FilledButton.icon(
                                onPressed: () => showUnifiedUnlockDialog(ctx),
                                icon: const Icon(Icons.lock_open_rounded),
                                label: const Text('输入通行码'),
                              ),
                              OutlinedButton(
                                onPressed: () => _openAndroidServerDialog(ctx),
                                child: const Text('更换服务器'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}

Future<void> _openAndroidServerDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _AndroidServerConnectDialog(),
  );
}

class _AndroidServerConnectDialog extends ConsumerStatefulWidget {
  const _AndroidServerConnectDialog();

  @override
  ConsumerState<_AndroidServerConnectDialog> createState() =>
      _AndroidServerConnectDialogState();
}

class _AndroidServerConnectDialogState
    extends ConsumerState<_AndroidServerConnectDialog> {
  late final TextEditingController _urlCtrl;
  final TextEditingController _codeCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = ref.read(unifiedClassSessionProvider).serverUrl;
    _urlCtrl = TextEditingController(text: current);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy) return;
    final rawInput = _urlCtrl.text.trim();
    if (rawInput.isEmpty) {
      setState(() => _error = '请输入学校集控服务器地址，或直接粘贴扫码链接');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      String baseUrl = rawInput;
      String preferredClass = '';
      String qrTicket = '';
      final parsed = Uri.tryParse(rawInput);
      if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
        parseServerAddress(rawInput);
        final pathSegs = parsed.pathSegments;
        final mIdx = pathSegs.indexOf('m');
        final cIdx = pathSegs.indexOf('c');
        if (parsed.queryParameters['class']?.isNotEmpty == true) {
          preferredClass = parsed.queryParameters['class']!.trim();
        } else if (cIdx >= 0 && cIdx + 1 < pathSegs.length) {
          preferredClass = Uri.decodeComponent(pathSegs[cIdx + 1]);
        }
        final frag = Uri.splitQueryString(parsed.fragment);
        if ((frag['qr'] ?? '').isNotEmpty) {
          qrTicket = frag['qr']!.trim();
        }
        if (mIdx >= 0 || cIdx >= 0) {
          final prefixSegs = mIdx >= 0
              ? pathSegs.take(mIdx)
              : pathSegs.take(cIdx);
          final prefixPath = prefixSegs.isEmpty
              ? ''
              : '/${prefixSegs.join('/')}';
          baseUrl = '${parsed.origin}$prefixPath';
        } else {
          baseUrl = '${parsed.origin}${parsed.path}'.replaceAll(
            RegExp(r'/+$'),
            '',
          );
        }
      } else {
        throw const SyncError('服务器地址格式无效，请以 http:// 或 https:// 开头');
      }

      final ctrl = ref.read(unifiedClassSessionProvider.notifier);
      await ctrl.connect(
        serverUrl: baseUrl,
        preferredClass: preferredClass,
        qrTicket: qrTicket,
      );
      if (_codeCtrl.text.trim().isNotEmpty) {
        final unlockErr = await ctrl.unlockWithCode(_codeCtrl.text.trim());
        if (unlockErr != null && mounted) {
          setState(() {
            _busy = false;
            _error = unlockErr;
          });
          return;
        }
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _checkAppUpdate() async {
    await checkUpdates(context);
  }

  @override
  Widget build(BuildContext context) {
    final currentUrl = ref.watch(unifiedClassSessionProvider).serverUrl;
    return AlertDialog(
      title: Row(
        children: <Widget>[
          Image.asset('assets/icons/icon64.png', width: 24, height: 24),
          const SizedBox(width: 8),
          const Text('连接学校集控服务器'),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _urlCtrl,
                decoration: InputDecoration(
                  labelText: '服务器地址或教室二维码链接',
                  hintText: 'http://192.168.1.10:8080',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: '班级通行码 / 编辑码（选填）',
                  hintText: '公开班级可留空',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : _checkAppUpdate,
          child: const Text('检查更新'),
        ),
        if (currentUrl.isNotEmpty)
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    await ref
                        .read(unifiedClassSessionProvider.notifier)
                        .disconnectToLocalMode();
                    if (context.mounted) Navigator.of(context).pop();
                  },
            child: const Text('切回本地'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _busy ? null : _connect,
          child: Text(_busy ? '连接中…' : '立即连接'),
        ),
      ],
    );
  }
}

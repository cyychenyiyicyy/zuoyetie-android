import 'dart:async';
import 'dart:convert';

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
const _sessionKey = 'zyt_session_v2';
const _preferencesKey = 'zyt_board_prefs';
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
        unifiedSessionPersistProvider.overrideWithValue(({
          required String serverUrl,
          required String classId,
          required String classSlug,
          required String token,
          required String role,
        }) async {
          try {
            // One encrypted record keeps an old credential from being
            // paired with a new host after a partial write.
            await _secureStore.write(
              key: _sessionKey,
              value: jsonEncode({
                'server': serverUrl,
                'class': classId,
                'token': token,
                'role': role,
              }),
            );
            for (final key in [
              _kServerUrlKey,
              _kClassIdKey,
              _kClassSlugKey,
              _kTokenKey,
              _kRoleKey,
            ]) {
              await _secureStore.delete(key: key);
            }
          } catch (_) {}
        }),
        externalSyncHookProvider.overrideWith((ref) {
          return ExternalBoardSyncHook(
            savePreferences: (prefs) async {
              try {
                await _secureStore.write(
                  key: _preferencesKey,
                  value: jsonEncode(prefs.toJson()),
                );
              } catch (_) {}
            },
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
      return Container(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                '作业帖',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () => _openAndroidServerDialog(context),
              child: const Text('连接学校集控'),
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
      final record = await _secureStore.read(key: _sessionKey);
      final saved = record == null ? null : jsonDecode(record) as Map;
      final serverUrl =
          saved?['server'] as String? ??
          await _secureStore.read(key: _kServerUrlKey) ??
          '';
      final classId =
          saved?['class'] as String? ??
          await _secureStore.read(key: _kClassIdKey) ??
          '';
      final token =
          saved?['token'] as String? ??
          await _secureStore.read(key: _kTokenKey) ??
          '';
      final role =
          saved?['role'] as String? ??
          await _secureStore.read(key: _kRoleKey) ??
          'public';
      final preferences = await _secureStore.read(key: _preferencesKey);
      if (serverUrl.trim().isNotEmpty &&
          mounted &&
          ref.read(unifiedClassSessionProvider).serverUrl.isEmpty) {
        parseServerAddress(serverUrl);
        if (preferences != null) {
          final hw = ref.read(homeworkControllerProvider);
          ref
              .read(homeworkControllerProvider.notifier)
              .applyExternalSnapshot(
                db: hw.db.copyWith(
                  prefs: UserPrefs.fromJson(jsonDecode(preferences)),
                ),
              );
        }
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
      overlayBuilder:
          (sess.serverUrl.isNotEmpty && sess.needsAuth && !sess.loading)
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
                            sess.error.isNotEmpty ? sess.error : '输入通行码查看作业',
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
      final (baseUrl, preferredClass, qrTicket) = parseClassLink(rawInput);
      final ctrl = ref.read(unifiedClassSessionProvider.notifier);
      await ctrl.connect(
        serverUrl: baseUrl,
        preferredClass: preferredClass,
        qrTicket: qrTicket,
      );
      if (!mounted) return;
      final session = ref.read(unifiedClassSessionProvider);
      if (session.error.isNotEmpty &&
          (!session.needsAuth || qrTicket.isNotEmpty)) {
        throw SyncError(session.error);
      }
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
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: const Text(
        '连接学校',
        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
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
                  labelText: '服务器地址或扫码链接',
                  hintText: 'http://192.168.1.10:8080',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _codeCtrl,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: '通行码（选填）',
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
          child: Text(_busy ? '连接中…' : '连接'),
        ),
      ],
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

const String currentVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '2.0.2',
);
const String project = 'cyychenyiyicyy/zuoyetie-android';
const String apkName = 'Zuoyetie-Android.apk';
const MethodChannel _storage = MethodChannel('zuoyetie/download');
const Duration _deadline = Duration(seconds: 30);

List<int> parts(String value) {
  final String clean = value.split('+').first.split('-').first.trim();
  if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(clean)) {
    throw const FormatException('版本号无效');
  }
  return clean.split('.').map(int.parse).toList();
}

class Upgrade {
  const Upgrade(this.version, this.url, this.hash, this.size);
  final String version, hash;
  final Uri url;
  final int size;

  static Upgrade? parse(Map<String, dynamic> release, String current) {
    if (release['draft'] == true || release['prerelease'] == true) return null;
    final String tag = release['tag_name'] as String;
    final String version = tag.replaceFirst(RegExp('^v'), '');
    final List<int> target = parts(version), local = parts(current);
    for (int i = 0; i < 3; i++) {
      if (target[i] > local[i]) break;
      if (target[i] < local[i] || i == 2) return null;
    }
    final dynamic apk = (release['assets'] as List<dynamic>).singleWhere(
      (dynamic v) => v is Map<dynamic, dynamic> && v['name'] == apkName,
    );
    final String link = apk['browser_download_url'] as String;
    final String digest = apk['digest'] as String;
    final int size = apk['size'] as int;
    if (link != 'https://github.com/$project/releases/download/$tag/$apkName' ||
        !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
        size <= 0 ||
        size > 250 * 1024 * 1024) {
      throw const FormatException('安装包来源或校验信息无效');
    }
    return Upgrade(version, Uri.parse(link), digest.substring(7), size);
  }

  Future<void> download(
    http.Client client,
    File file,
    void Function(double) progress,
  ) async {
    final http.StreamedResponse response = await client
        .send(http.Request('GET', url))
        .timeout(_deadline);
    if (response.statusCode != 200) throw const HttpException('下载失败');
    int total = 0;
    final IOSink sink = file.openWrite();
    try {
      await sink.addStream(
        response.stream.timeout(_deadline).map((List<int> chunk) {
          total += chunk.length;
          if (total > size) throw const FormatException('安装包大小异常');
          progress(total / size);
          return chunk;
        }),
      );
    } finally {
      await sink.close();
    }
    // Mandatory SHA-256 verification before saving APK (F3)
    if (total != size ||
        (await sha256.bind(file.openRead()).first).toString() != hash) {
      throw const FormatException('SHA-256 校验失败，未保存安装包');
    }
  }
}

Future<void> checkUpdates(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const _UpdateDialog(),
);

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog();
  @override
  State<_UpdateDialog> createState() => _UpdateState();
}

class _UpdateState extends State<_UpdateDialog> {
  final http.Client client = http.Client();
  Upgrade? update;
  bool busy = true, retry = false;
  double? progress;
  String message = '正在检查更新…';

  @override
  void initState() {
    super.initState();
    unawaited(check());
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  Future<void> check() async {
    setState(() {
      busy = true;
      retry = false;
      message = '正在检查更新…';
    });
    try {
      final http.Response res = await client
          .get(
            Uri.https('api.github.com', '/repos/$project/releases/latest'),
            headers: const <String, String>{
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Zuoyetie-Android/$currentVersion',
            },
          )
          .timeout(_deadline);
      if (res.statusCode != 200) throw const HttpException('GitHub 暂不可用');
      update = Upgrade.parse(
        Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map<dynamic, dynamic>),
        currentVersion,
      );
      message = update == null
          ? '已是最新版本。'
          : '发现新版本 ${update!.version}（${(update!.size / 1048576).toStringAsFixed(1)} MB）。下载并校验 SHA-256 后可选择保存位置。';
    } catch (_) {
      retry = true;
      message = '暂时无法检查更新，请稍后重试。';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> save() async {
    final Upgrade target = update!;
    setState(() {
      busy = true;
      progress = 0;
      message = '正在下载并校验…';
    });
    Directory? dir;
    try {
      dir = await Directory.systemTemp.createTemp('zyt-');
      final File file = File('${dir.path}/$apkName');
      await target.download(client, file, (double value) {
        if (mounted && (value - (progress ?? 0) >= 0.01 || value == 1)) {
          setState(() => progress = value);
        }
      });
      if (!mounted) return;
      setState(() {
        message = 'SHA-256 校验通过，请选择保存位置。';
        progress = null;
      });
      final bool? saved = await _storage.invokeMethod<bool>('save', <String, String>{
        'path': file.path,
        'name': 'Zuoyetie-${target.version}.apk',
      });
      if (saved == true) {
        update = null;
        message = '安装包已保存。请在文件管理器中打开 APK 完成更新。';
      } else {
        message = '已取消保存，可以重新下载。';
      }
    } on FormatException catch (e) {
      message = e.message;
    } catch (_) {
      message = '下载或保存失败，请检查网络和存储空间。';
    } finally {
      if (dir != null) {
        try {
          await dir.delete(recursive: true);
        } on FileSystemException {
          // Android clears private cache automatically.
        }
      }
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('检查更新'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text('当前版本 $currentVersion'),
        const SizedBox(height: 12),
        Text(message),
        if (busy) ...<Widget>[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: progress),
        ],
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(busy ? '取消' : '关闭'),
      ),
      if (!busy && retry) TextButton(onPressed: check, child: const Text('重试')),
      if (!busy && update != null)
        FilledButton(onPressed: save, child: const Text('下载安装包')),
    ],
  );
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

const currentVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.1.0',
);
const project = 'cyychenyiyicyy/zuoyetie-android';
const apkName = 'Zuoyetie-Android.apk';
const _storage = MethodChannel('zuoyetie/download');
const _deadline = Duration(seconds: 30);

List<int> parts(String value) {
  if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(value))
    throw const FormatException('版本号无效');
  return value.split('.').map(int.parse).toList();
}

class Upgrade {
  const Upgrade(this.version, this.url, this.hash, this.size);
  final String version, hash;
  final Uri url;
  final int size;
  static Upgrade? parse(Map<String, dynamic> release, String current) {
    if (release['draft'] == true || release['prerelease'] == true) return null;
    final tag = release['tag_name'] as String;
    final version = tag.replaceFirst(RegExp('^v'), '');
    final target = parts(version), local = parts(current);
    for (int i = 0; i < 3; i++) {
      if (target[i] > local[i]) break;
      if (target[i] < local[i] || i == 2) return null;
    }
    final apk = (release['assets'] as List).singleWhere(
      (v) => v['name'] == apkName,
    );
    final link = apk['browser_download_url'];
    final digest = apk['digest'] as String;
    final size = apk['size'] as int;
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
    final response = await client
        .send(http.Request('GET', url))
        .timeout(_deadline);
    if (response.statusCode != 200) throw HttpException('下载失败');
    var total = 0;
    final sink = file.openWrite();
    try {
      await sink.addStream(
        response.stream.timeout(_deadline).map((chunk) {
          total += chunk.length;
          if (total > size) throw const FormatException('安装包大小异常');
          progress(total / size);
          return chunk;
        }),
      );
    } finally {
      await sink.close();
    }
    if (total != size ||
        (await sha256.bind(file.openRead()).first).toString() != hash) {
      throw const FormatException('校验失败，未保存安装包');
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
  final client = http.Client();
  Upgrade? update;
  bool busy = true, retry = false;
  double? progress;
  String message = '正在检查更新…';
  @override
  void initState() {
    super.initState();
    check();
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
      final res = await client
          .get(
            Uri.https('api.github.com', '/repos/$project/releases/latest'),
            headers: {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Zuoyetie-Android',
            },
          )
          .timeout(_deadline);
      if (res.statusCode != 200) throw HttpException('GitHub 暂不可用');
      update = Upgrade.parse(
        jsonDecode(utf8.decode(res.bodyBytes)),
        currentVersion,
      );
      message = update == null
          ? '已是最新版本。'
          : '发现新版本 ${update!.version}（${(update!.size / 1048576).toStringAsFixed(1)} MB）。下载并校验后可选择保存位置。';
    } catch (_) {
      retry = true;
      message = '暂时无法检查更新，请稍后重试。';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> save() async {
    final target = update!;
    setState(() {
      busy = true;
      progress = 0;
      message = '正在下载…';
    });
    Directory? dir;
    try {
      dir = await Directory.systemTemp.createTemp('zyt-');
      final file = File('${dir.path}/$apkName');
      await target.download(client, file, (value) {
        if (mounted && (value - (progress ?? 0) >= 0.01 || value == 1))
          setState(() => progress = value);
      });
      if (!mounted) return;
      setState(() {
        message = '校验通过，请选择保存位置。';
        progress = null;
      });
      final saved = await _storage.invokeMethod<bool>('save', {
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
          /* Android also clears this private cache. */
        }
      }
      if (mounted)
        setState(() {
          busy = false;
          progress = null;
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('检查更新'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('当前版本 $currentVersion'),
        const SizedBox(height: 12),
        Text(message),
        if (busy) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(value: progress),
        ],
      ],
    ),
    actions: [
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

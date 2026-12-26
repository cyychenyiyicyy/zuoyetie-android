import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zuoyetie_android/updates.dart';

void main() {
  final bytes = [1, 2, 3, 4];
  final asset = {
    'name': apkName,
    'size': 4,
    'digest': 'sha256:${sha256.convert(bytes)}',
    'browser_download_url':
        'https://github.com/$project/releases/download/v1.10.0/$apkName',
  };
  final data = {
    'tag_name': 'v1.10.0',
    'assets': [asset],
  };
  test('stable upgrade ordering, same version and untrusted URL', () {
    expect(Upgrade.parse(data, '1.9.9')?.version, '1.10.0');
    expect(Upgrade.parse(data, '1.10.0'), isNull);
    expect(Upgrade.parse(data, '2.0.0'), isNull);
    expect(Upgrade.parse({...data, 'prerelease': true}, '1.0.0'), isNull);
    expect(
      () => Upgrade.parse({
        ...data,
        'assets': [
          {...asset, 'browser_download_url': 'https://example.org/app.apk'},
        ],
      }, '1.0.0'),
      throwsFormatException,
    );
  });
  test('stream and verify before saving to user storage', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/app.apk');
    final update = Upgrade.parse(data, '1.0.0')!;
    final client = MockClient((_) async => http.Response.bytes(bytes, 200));
    await update.download(client, file, (_) {});
    expect(await file.readAsBytes(), bytes);
    final bad = MockClient((_) async => http.Response.bytes([4, 3, 2, 1], 200));
    await expectLater(
      update.download(bad, file, (_) {}),
      throwsFormatException,
    );
  });
}

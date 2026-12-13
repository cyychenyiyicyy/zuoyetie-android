import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zuoyetie/board.dart';
import 'package:zuoyetie/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final data = {
    'revision': 1,
    'subjects': [
      {'id': 'custom-art', 'name': '美术'},
    ],
    'archivedSubjects': ['physics'],
    'days': {
      '2026-12-13': {
        'math': [
          {'book': '练习册'},
        ],
      },
    },
  };
  test('authenticated read and append use same class', () async {
    final room = Classroom(
      'https://example.org/',
      'code',
      client: MockClient((req) async {
        expect(req.headers['Authorization'], 'Bearer code');
        expect(
          req.url.path,
          req.method == 'POST' ? '/v1/items' : '/v1/homework',
        );
        expect(req.url.query, isEmpty);
        return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
      }),
    );
    final board = await room.fetch();
    expect(board.active['custom-art'], '美术');
    expect(board.active.containsKey('physics'), isFalse);
    expect(board.day(DateTime(2026, 12, 13))['math']!.first['book'], '练习册');
    expect((await room.fetch({'item': {}})).revision, 1);
    await expectLater(
      Classroom('http://example.org', 'code').fetch(),
      throwsA(isA<SyncError>()),
    );
  });
  testWidgets('add sheet keeps draft and retries same id', (tester) async {
    final requests = <String>[];
    final room = Classroom(
      'https://example.org',
      'code',
      client: MockClient((req) async {
        requests.add(utf8.decode(req.bodyBytes));
        return http.Response('', 503);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Entry(room, DateTime(2026, 12, 13), subjects)),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '背诵');
    for (int i = 0; i < 2; i++) {
      await tester.ensureVisible(find.text('保存并同步'));
      await tester.tap(find.text('保存并同步'));
      await tester.pumpAndSettle();
    }
    expect(requests.length, 2);
    expect(requests.first, requests.last);
    expect(find.text('背诵'), findsOneWidget);
  });
}

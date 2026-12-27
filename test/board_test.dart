import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie_android/board.dart';
import 'package:zuoyetie_android/christmas_tree.dart';
import 'package:zuoyetie_android/main.dart';
import 'package:zuoyetie_android/splash_overlay.dart';

void main() {
  test('QR fragments retain a validated deployment prefix', () {
    expect(
      parseClassLink('https://example.org/school/m/?class=one#qr=zt_qr_123'),
      ('https://example.org/school', 'one', 'zt_qr_123'),
    );
    expect(parseClassLink('https://example.org/c/%E4%B8%80/'), (
      'https://example.org',
      '一',
      '',
    ));
    for (final bad in [
      'http://example.org/m/#qr=t',
      'https://name@host/m/',
      'file:///school',
    ]) {
      expect(() => parseClassLink(bad), throwsA(isA<SyncError>()));
    }
  });
  test('indexed light/dark subject palette and private network addresses', () {
    expect(subjectColorFor(0, 1), const Color(0xFFB3261E));
    expect(subjectColorFor(0, 1, dark: true), const Color(0xFFFF8A80));
    expect(subjectColorFor(1, 2), const Color(0xFF0B57D0));
    expect(subjectColorFor(1, 2, dark: true), const Color(0xFF82B1FF));
    expect(subjectColorFor(9, 2).a, 1);
    expect(parseServerAddress('http://classroom:8080').host, 'classroom');
    expect(parseServerAddress('http://101room:8080').host, '101room');
    expect(parseServerAddress('http://100.96.1.10').host, '100.96.1.10');
    expect(parseServerAddress('http://board.ts.net:8080').host, 'board.ts.net');
    expect(parseServerAddress('http://school.lan').host, 'school.lan');
    expect(parseServerAddress('http://home-srv.home').host, 'home-srv.home');
    expect(parseServerAddress('http://[fd00::1]:8080').host, 'fd00::1');
  });

  testWidgets('Christmas branches grow for narrow phones and long notes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              for (int i = 0; i < 4; i++)
                ChristmasBranch(index: i, child: Text('第$i科 ${'长备注' * 40}')),
            ],
          ),
        ),
      ),
    );
    await tester.fling(find.byType(ListView), const Offset(0, -560), 1500);
    await tester.pumpAndSettle();
    expect(find.byType(ChristmasBranch), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  final Json data = <String, dynamic>{
    'revision': 1,
    'subjects': <dynamic>[
      <String, dynamic>{'id': 'custom-art', 'name': '美术'},
    ],
    'archivedSubjects': <dynamic>['physics'],
    'days': <String, dynamic>{
      '2026-12-13': <String, dynamic>{
        'math': <dynamic>[
          <String, dynamic>{'id': 'm1', 'book': '练习册'},
        ],
      },
    },
  };

  test(
    'supports both HTTPS and LAN HTTP servers and rejects invalid schemes',
    () async {
      for (final String url in <String>[
        'https://example.org/',
        'http://192.168.1.10:8080',
      ]) {
        final Classroom room = Classroom(
          url,
          'code',
          client: MockClient((http.Request req) async {
            expect(req.headers['Authorization'], 'Bearer code');
            expect(
              req.url.path,
              req.method == 'POST' ? '/v1/items' : '/v1/homework',
            );
            return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
          }),
        );
        final Board board = await room.fetch();
        expect(board.active['custom-art'], '美术');
        expect(board.active.containsKey('physics'), isFalse);
        expect(board.day(DateTime(2026, 12, 13))['math']!.first['book'], '练习册');
        expect(
          (await room.fetch(<String, dynamic>{'item': <String, dynamic>{}}))
              .revision,
          1,
        );
      }

      await expectLater(
        Classroom('ftp://example.org', 'code').fetch(),
        throwsA(isA<SyncError>()),
      );
    },
  );

  test(
    'checkin distinguishes unregistered vs all-submitted vs missing (H11)',
    () {
      final Board withCheckin = Board(<String, dynamic>{
        ...data,
        'checkin': <String, dynamic>{
          'seatCount': 45,
          'excludedSeats': <int>[12, 30],
          'days': <String, dynamic>{
            '2026-12-13': <String, dynamic>{
              'leaveSeats': <int>[7, 12],
              'missing': <String, dynamic>{
                'm1': <int>[5, 7, 12, 18],
              },
              'registered': <String>['m1', 'm2'],
            },
          },
        },
      });
      expect(withCheckin.seatCount, 45);
      expect(withCheckin.activeSeatCount, 43);
      expect(withCheckin.leaveSeatsFor(DateTime(2026, 12, 13)), <int>[7]);
      expect(withCheckin.missingSeatsFor(DateTime(2026, 12, 13), 'm1'), <int>[
        5,
        18,
      ]);
      expect(withCheckin.isRegisteredFor(DateTime(2026, 12, 13), 'm1'), isTrue);
      expect(withCheckin.isRegisteredFor(DateTime(2026, 12, 13), 'm2'), isTrue);
      expect(
        withCheckin.isRegisteredFor(DateTime(2026, 12, 13), 'm3_unregistered'),
        isFalse,
      );
    },
  );

  testWidgets('unified desktop Flutter UI renders cleanly on 390x844 phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const App(enableSplash: false, initialLocalMode: true),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('连接学校集控'), findsOneWidget);
    expect(find.byKey(const ValueKey('dock-mode-board')), findsOneWidget);
    expect(find.byKey(const ValueKey('dock-mode-checkin')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash overlay plays a fixed title and finishes when ready', (
    WidgetTester tester,
  ) async {
    bool finished = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ZuoyetieSplashOverlay(
          ready: true,
          onFinished: () => finished = true,
        ),
      ),
    );
    expect(find.text('HidaTerm'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('通知帖'), findsNothing);
    expect(find.text('作业帖'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('课表帖'), findsNothing);
    expect(find.text('作业帖'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('公告帖'), findsNothing);
    expect(find.text('作业帖'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('作业帖'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 450));
    expect(finished, isTrue);
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/board.dart';
import 'package:zuoyetie/christmas_tree.dart';
import 'package:zuoyetie/main.dart';
import 'package:zuoyetie/splash_overlay.dart';

void main() {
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
                ChristmasBranch(index: i, child: Text('第$i科 ' + '长备注' * 40)),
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
    'an invalid snapshot cannot poison the next conditional fetch',
    () async {
      final room = Classroom(
        'http://10.0.0.5:8080',
        '',
        classId: 'test',
        useCentralV2: true,
        client: MockClient(
          (req) async => http.Response(
            '{"board":null}',
            200,
            headers: {'etag': '"invalid"'},
          ),
        ),
      );
      await expectLater(room.fetchV2Board(), throwsA(isA<SyncError>()));
      expect(room.etag, isEmpty);
      room.client.close();
    },
  );
  test('Central Control v2 multi-class unlock, ETag 304, announcements & missing class error', () async {
    int boardCalls = 0;
    final Classroom room = Classroom(
      'http://10.0.0.5:8080',
      'READ1234',
      useCentralV2: true,
      client: MockClient((http.Request req) async {
        if (req.url.path == '/api/v1/public/unlock-by-code') {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode(<String, dynamic>{
                'ok': true,
                'token': 'zt_web_tok',
                'role': 'read',
                'editable': false,
                'classId': 'cls_1',
                'className': '高一(1)班',
              }),
            ),
            200,
          );
        }
        if (req.url.path == '/api/v1/public/classes/cls_1/board') {
          boardCalls++;
          if (req.headers['If-None-Match'] == '"etag-1"') {
            return http.Response('', 304);
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode(<String, dynamic>{
                'org': <String, dynamic>{'name': '示例中学'},
                'class': <String, dynamic>{'id': 'cls_1', 'name': '高一(1)班'},
                'board': data,
                'announcements': <dynamic>[
                  <String, dynamic>{
                    'id': 'a1',
                    'text': '周五下午大扫除',
                    'tone': 'warning',
                  },
                ],
                'role': 'read',
                'editable': false,
              }),
            ),
            200,
            headers: <String, String>{'etag': '"etag-1"'},
          );
        }
        return http.Response('', 404);
      }),
    );

    final BoardSnapshot snap = await room.connectAndFetch();
    expect(snap.orgName, '示例中学');
    expect(snap.className, '高一(1)班');
    expect(snap.announcements.single.text, '周五下午大扫除');
    expect(snap.editable, isFalse);

    // Second fetch returns null on 304 Not Modified (M14!)
    final BoardSnapshot? unchanged = await room.fetchV2Board();
    expect(unchanged, isNull);
    expect(boardCalls, 2);

    // H17: Missing/archived class raises SyncError with classMissing=true
    final Classroom missingRoom = Classroom(
      'http://10.0.0.5:8080',
      '',
      classId: 'cls_archived',
      useCentralV2: true,
      client: MockClient(
        (_) async => http.Response('{"error":"not found"}', 404),
      ),
    );
    await expectLater(
      missingRoom.fetchV2Board(),
      throwsA(predicate<SyncError>((SyncError e) => e.classMissing)),
    );
  });

  test(
    'expired tokens renew once, including silent public projection',
    () async {
      for (final status in [200, 401, 403]) {
        int unlocked = 0;
        final room = Classroom(
          'http://10.1.2.3',
          'CODE',
          classId: 'cls',
          useCentralV2: true,
          sessionToken: 'old',
          client: MockClient((req) async {
            if (req.url.path.endsWith('/unlock')) {
              unlocked++;
              return http.Response(
                '{"token":"fresh","role":"read","classId":"cls"}',
                200,
              );
            }
            final fresh = req.headers['Authorization'] == 'Bearer fresh';
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({'role': fresh ? 'read' : 'public', 'board': data}),
              ),
              fresh ? 200 : status,
            );
          }),
        );
        expect((await room.fetchV2Board())?.role, 'read');
        expect(unlocked, 1);
      }
    },
  );

  test('edits preserve generated fields and public HTTP is rejected', () {
    final edited = editFields(
      {'id': '42', 'book': 'old', 'lessonTitle': '课时', 'source': 'ai'},
      {'book': 'new'},
    );
    expect(edited, {
      'id': '42',
      'book': 'new',
      'lessonTitle': '课时',
      'source': 'ai',
    });
    expect(
      () => parseServerAddress('http://example.org'),
      throwsA(isA<SyncError>()),
    );
  });

  testWidgets('add sheet keeps draft and retries same id', (
    WidgetTester tester,
  ) async {
    final List<String> requests = <String>[];
    final Classroom room = Classroom(
      'http://192.168.1.10:8080',
      'code',
      client: MockClient((http.Request req) async {
        requests.add(utf8.decode(req.bodyBytes));
        return http.Response('', 503);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Entry(room, DateTime(2026, 12, 13), subjects)),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, '背诵');
    for (int i = 0; i < 2; i++) {
      await tester.ensureVisible(find.text('保存并同步'));
      await tester.tap(find.text('保存并同步'));
      await tester.pumpAndSettle();
    }
    expect(requests.length, 2);
    expect(requests.first, requests.last);
    expect(find.text('背诵'), findsOneWidget);
  });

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

  testWidgets('mobile check-in tab distinguishes 未登记 vs 全员已交 vs 缺交 (H11)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final Board sampleBoard = Board(<String, dynamic>{
      'revision': 3,
      'subjects': <dynamic>[],
      'archivedSubjects': <dynamic>[],
      'days': <String, dynamic>{
        '2026-12-14': <String, dynamic>{
          'math': <dynamic>[
            <String, dynamic>{
              'id': 'ym1',
              'book': '导学案',
              'detail': '5.4.1',
              'due': '早读交',
              'ts': 1,
            },
          ],
          'chinese': <dynamic>[
            <String, dynamic>{
              'id': 'yc1',
              'book': '默写',
              'detail': '《登高》',
              'ts': 2,
            },
          ],
          'english': <dynamic>[
            <String, dynamic>{
              'id': 'ye1',
              'book': '阳光课堂',
              'detail': 'P28-29',
              'ts': 3,
            },
          ],
        },
        '2026-12-15': <String, dynamic>{
          'physics': <dynamic>[
            <String, dynamic>{
              'id': 'p1',
              'book': '优化学案',
              'detail': 'P55-56',
              'ts': 4,
            },
          ],
        },
      },
      'checkin': <String, dynamic>{
        'seatCount': 48,
        'excludedSeats': <int>[12, 30],
        'days': <String, dynamic>{
          '2026-12-14': <String, dynamic>{
            'leaveSeats': <int>[7, 23],
            'missing': <String, dynamic>{
              'ym1': <int>[5, 18, 32],
            },
            'registered': <String>['ym1', 'yc1'],
          },
          '2026-12-15': <String, dynamic>{
            'leaveSeats': <int>[11],
            'missing': <String, dynamic>{
              'p1': <int>[2],
            },
            'registered': <String>['p1'],
          },
        },
      },
    });

    final bool generateShots =
        Platform.environment['GENERATE_SCREENSHOTS'] == '1';
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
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
          ),
          home: Home(
            initialBoard: sampleBoard,
            initialDate: DateTime(2026, 12, 14),
            initialTab: 1,
            skipSplash: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当日请假人员'), findsOneWidget);
    expect(find.text('7号'), findsOneWidget);
    expect(find.text('23号'), findsOneWidget);
    expect(find.text('缺交 3 人'), findsOneWidget);
    expect(find.text('全员已交'), findsOneWidget);
    expect(find.text('未登记'), findsOneWidget);

    if (generateShots) {
      final Directory outDir = Directory(
        Platform.environment['SCREENSHOT_DIR'] ?? 'screenshots',
      );
      if (!outDir.existsSync()) outDir.createSync(recursive: true);
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      await File('${outDir.path}/42-mobile-checkin.png')
          .writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
      image.dispose();
    }

    await tester.tap(find.byTooltip('后一天'));
    await tester.pumpAndSettle();
    expect(find.text('11号'), findsOneWidget);
    expect(find.text('2号'), findsOneWidget);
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

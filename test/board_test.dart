import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  test('checkin data filters excluded seats and leave seats per date', () {
    final withCheckin = Board({
      ...data,
      'checkin': {
        'seatCount': 45,
        'excludedSeats': [12, 30],
        'days': {
          '2026-12-13': {
            'leaveSeats': [7, 12],
            'missing': {
              'm1': [5, 7, 12, 18],
            },
          },
          '2026-12-14': {
            'leaveSeats': [21],
            'missing': {
              'm2': [3, 9],
            },
          },
        },
      },
    });
    expect(withCheckin.seatCount, 45);
    expect(withCheckin.activeSeatCount, 43);
    expect(withCheckin.leaveSeatsFor(DateTime(2026, 12, 13)), [7]);
    expect(withCheckin.missingSeatsFor(DateTime(2026, 12, 13), 'm1'), [5, 18]);
    expect(withCheckin.leaveSeatsFor(DateTime(2026, 12, 14)), [21]);
    expect(withCheckin.missingSeatsFor(DateTime(2026, 12, 14), 'm2'), [3, 9]);
  });

  testWidgets('mobile check-in tab displays leave/missing and switches dates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sampleBoard = Board({
      'revision': 3,
      'subjects': <dynamic>[],
      'archivedSubjects': <dynamic>[],
      'days': {
        '2026-12-14': {
          'math': [
            {
              'id': 'ym1',
              'book': '导学案',
              'detail': '5.4.1',
              'due': '早读交',
              'ts': 1,
            },
          ],
          'chinese': [
            {'id': 'yc1', 'book': '默写', 'detail': '《登高》', 'ts': 2},
          ],
          'english': [
            {'id': 'ye1', 'book': '阳光课堂', 'detail': 'P28-29', 'ts': 3},
          ],
        },
        '2026-12-15': {
          'physics': [
            {'id': 'p1', 'book': '优化学案', 'detail': 'P55-56', 'ts': 4},
          ],
        },
      },
      'checkin': {
        'seatCount': 48,
        'excludedSeats': [12, 30],
        'days': {
          '2026-12-14': {
            'leaveSeats': [7, 23],
            'missing': {
              'ym1': [5, 18, 32],
              'yc1': [9],
            },
          },
          '2026-12-15': {
            'leaveSeats': [11],
            'missing': {
              'p1': [2],
            },
          },
        },
      },
    });

    final generateShots = Platform.environment['GENERATE_SCREENSHOTS'] == '1';
    String? fontFamily;
    if (generateShots) {
      await tester.runAsync(() async {
        final flutterRoot = Platform.environment['FLUTTER_ROOT'];
        if (flutterRoot != null && flutterRoot.isNotEmpty) {
          final iconFont = File(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          );
          if (iconFont.existsSync()) {
            final bytes = iconFont.readAsBytesSync();
            await (FontLoader('MaterialIcons')
                  ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes))))
                .load();
          }
        }
        final cjkPath = Platform.environment['ZUOYETIE_CJK_FONT'];
        if (cjkPath != null && cjkPath.isNotEmpty) {
          final f = File(cjkPath);
          if (f.existsSync()) {
            final bytes = f.readAsBytesSync();
            await (FontLoader('ZuoyetieCJK')
                  ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes))))
                .load();
            fontFamily = 'ZuoyetieCJK';
          }
        }
      });
    }

    final key = GlobalKey();
    final baseTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: green, primary: green),
      scaffoldBackgroundColor: paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: fontFamily == null
              ? baseTheme
              : baseTheme.copyWith(
                  textTheme: baseTheme.textTheme.apply(fontFamily: fontFamily),
                ),
          home: Home(
            initialBoard: sampleBoard,
            initialDate: DateTime(2026, 12, 14),
            initialTab: 1,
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

    if (generateShots) {
      final outDir = Directory(
        Platform.environment['SCREENSHOT_DIR'] ?? 'screenshots',
      );
      if (!outDir.existsSync()) outDir.createSync(recursive: true);
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2.0);
        final byteData = await image.toByteData(format: ImageByteFormat.png);
        await File('${outDir.path}/42-mobile-checkin.png')
            .writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
        image.dispose();
      });
    }

    // Switch to next day (2026-12-15) using existing date arrow
    await tester.tap(find.byTooltip('后一天'));
    await tester.pumpAndSettle();
    expect(find.text('11号'), findsOneWidget);
    expect(find.text('2号'), findsOneWidget);
  });
}

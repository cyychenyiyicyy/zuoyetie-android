import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie_android/main.dart';

void main() {
  final directory = Platform.environment['SCREENSHOT_DIR'];
  testWidgets('Android board, date navigation and connection dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey();
    if (directory != null) {
      await tester.runAsync(() async {
        Future<void> font(String name, String path) async {
          final bytes = File(path).readAsBytesSync();
          await (FontLoader(
            name,
          )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
        }

        for (final face in ['regular', 'medium']) {
          await font('Board Sans', 'assets/type/ui-$face.ttf');
        }
        await font(
          'MaterialIcons',
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        );
      });
    }
    Future<void> capture(String name) async {
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
      expect(tester.takeException(), isNull);
      if (directory == null) return;
      await tester.runAsync(() async {
        final node =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await node.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ImageByteFormat.png);
        image.dispose();
        await Directory(directory).create(recursive: true);
        await File('$directory/$name.png')
            .writeAsBytes(png!.buffer.asUint8List());
      });
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: const App(enableSplash: false, initialLocalMode: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    final container = ProviderScope.containerOf(
      tester.element(find.text('连接学校集控')),
      listen: false,
    );
    final hw = container.read(homeworkControllerProvider);
    container
        .read(homeworkControllerProvider.notifier)
        .applyExternalSnapshot(
          db: hw.db.copyWith(
            days: {
              hw.activeDate: const {
                'chinese': [
                  HomeworkItem(
                    id: 'a',
                    book: '语文课本',
                    detail: '背诵《岳阳楼记》第三段',
                    due: '明早',
                    ts: 1,
                  ),
                  HomeworkItem(id: 'b', book: '随笔', detail: '记录一件秋天的小事', ts: 2),
                ],
                'math': [
                  HomeworkItem(
                    id: 'c',
                    book: '练习册',
                    detail: '第 42–44 页，订正错题',
                    due: '周五交',
                    ts: 3,
                  ),
                ],
                'english': [
                  HomeworkItem(
                    id: 'd',
                    book: 'Unit 4',
                    detail: '完成两篇阅读练习',
                    ts: 4,
                  ),
                ],
              },
            },
          ),
        );
    await tester.pump();
    await capture('android-board');
    expect(find.text('练习册'), findsWidgets);
    await tester.tap(find.text('连接学校集控'));
    await tester.pump();
    await capture('android-connect');
    expect(find.text('连接学校'), findsOneWidget);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pump();
    await capture('android-small');
  });
}

# 作业帖第三方许可与素材来源

桌面端和安卓版采用 GPL-3.0 与仓库内的插件例外条款。Flutter、flutter_localizations、flutter_test 和 sky_engine 来自 Flutter SDK，Dart SDK 与 Flutter 框架使用 BSD-3-Clause。运行时内置的第三方代码、引擎、字体及原生插件声明以各平台打包的 NOTICES 和 SDK 许可文件为准。

## 非代码素材

| 路径 | 内容 | 来源 |
| --- | --- | --- |
| `assets/icons/brand.svg` 及派生应用/托盘图标 (`icon*.png`, `tray*`) | 作业帖应用图标与托盘图标 | 项目作者 `yiyi (cyychenyiyicyy)` 原创绘制，随项目主许可证（GPL-3.0，v1.9.0 及以前为 MIT）发布。 |
| `assets/books/books-*.json` | 9 科 250 课时教材目录索引（课次序号、课题名称） | 由作者根据公开出版的高中教材目录手工整理的结构化索引数据，仅用于教室布置作业时快速点选课题；其中涉及的教材名称与课文标题著作权归原出版社与原作者所有，本仓库不含任何教材正文内容。 |
| 字体（Material Icons / 系统 CJK 与 Emoji 字体） | 图标字体与界面中文字体 | Material Icons 随 Flutter SDK（Apache-2.0）分发；运行界面中文字体与 Emoji 依赖操作系统本地字体（Linux `.deb` 声明依赖 `fonts-noto-cjk \| fonts-wqy-zenhei` 与推荐 `fonts-noto-color-emoji`，对应 SIL OFL-1.1 / Apache-2.0）。CI 预览截图临时下载的 Noto Sans CJK 字体（SIL OFL-1.1）不打包进安装包。 |
| 安卓 `assets/author_avatar.png`、桌面 `assets/icons/author_avatar.png` | 开屏底部署名头像 | 项目作者 `yiyi (cyychenyiyicyy)` 本人 GitHub 头像的离线静态副本，随项目分发。 |
| `assets/stickers/*.png` 与 `lib/core/constants/bubble_themes.dart` | 20 套气泡背景与透明背景 PNG 内置贴纸 | 20 张透明背景 PNG 贴纸为本项目原创绘制并随项目主许可证（GPL-3.0）分发，气泡底纹由 Flutter Canvas 绘制；原历史 `assets/bg-tex/` 目录中 40 张未查明授权的 WebP 文件已从仓库彻底移除。 |

<!-- inventory -->
## pub.dev 依赖明细

以下 95 个包版本来自两端 pubspec.lock。许可类型由 tool/license-inventory.cjs 根据对应版本 LICENSE 的文字识别。复合条款及版权声明以链接原文为准，应用内的开源许可页提供 Flutter 汇总的声明。

| 包名 | 版本 | 使用范围 | 许可原文 |
| --- | --- | --- | --- |
| args | 2.7.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/args/versions/2.7.0/license) |
| async | 2.13.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/async/versions/2.13.1/license) |
| boolean_selector | 2.1.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/boolean_selector/versions/2.1.2/license) |
| characters | 1.4.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/characters/versions/1.4.1/license) |
| clock | 1.1.3 | 桌面传递、安卓传递 | [Apache-2.0](https://pub.dev/packages/clock/versions/1.1.3/license) |
| cnativeapi | 0.6.3 | 桌面传递 | [MIT](https://pub.dev/packages/cnativeapi/versions/0.6.3/license) |
| code_assets | 2.2.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/code_assets/versions/2.2.0/license) |
| collection | 1.19.1 | 桌面直接、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/collection/versions/1.19.1/license) |
| cross_file | 0.3.5+5 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/cross_file/versions/0.3.5+5/license) |
| crypto | 3.0.8 | 桌面传递、安卓直接 | [BSD-3-Clause](https://pub.dev/packages/crypto/versions/3.0.8/license) |
| cryptography | 2.9.0 | 桌面直接 | [Apache-2.0](https://pub.dev/packages/cryptography/versions/2.9.0/license) |
| cupertino_ui | 1.1.8 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/cupertino_ui/versions/1.1.8/license) |
| fake_async | 1.3.3 | 桌面传递、安卓传递 | [Apache-2.0](https://pub.dev/packages/fake_async/versions/1.3.3/license) |
| ffi_leak_tracker | 0.1.2 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/ffi_leak_tracker/versions/0.1.2/license) |
| ffi | 2.2.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/ffi/versions/2.2.0/license) |
| file_selector_android | 0.5.2+11 | 桌面传递 | [Apache-2.0](https://pub.dev/packages/file_selector_android/versions/0.5.2+11/license) |
| file_selector_ios | 0.5.3+7 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file_selector_ios/versions/0.5.3+7/license) |
| file_selector_linux | 0.9.4+1 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file_selector_linux/versions/0.9.4+1/license) |
| file_selector_macos | 0.9.5+2 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file_selector_macos/versions/0.9.5+2/license) |
| file_selector_platform_interface | 2.7.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file_selector_platform_interface/versions/2.7.0/license) |
| file_selector_web | 0.9.5 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file_selector_web/versions/0.9.5/license) |
| file_selector_windows | 0.9.3+6 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file_selector_windows/versions/0.9.3+6/license) |
| file_selector | 1.1.0 | 桌面直接 | [BSD-3-Clause](https://pub.dev/packages/file_selector/versions/1.1.0/license) |
| file | 7.0.1 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/file/versions/7.0.1/license) |
| fixnum | 1.1.1 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/fixnum/versions/1.1.1/license) |
| flutter_lints | 6.0.0 | 桌面开发 | [BSD-3-Clause](https://pub.dev/packages/flutter_lints/versions/6.0.0/license) |
| flutter_riverpod | 3.5.0 | 桌面直接 | [MIT](https://pub.dev/packages/flutter_riverpod/versions/3.5.0/license) |
| flutter_secure_storage_darwin | 0.3.2 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_darwin/versions/0.3.2/license) |
| flutter_secure_storage_linux | 3.0.3 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_linux/versions/3.0.3/license) |
| flutter_secure_storage_platform_interface | 2.1.1 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_platform_interface/versions/2.1.1/license) |
| flutter_secure_storage_web | 2.1.1 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_web/versions/2.1.1/license) |
| flutter_secure_storage_windows | 4.2.2 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage_windows/versions/4.2.2/license) |
| flutter_secure_storage | 10.3.4 | 安卓直接 | [BSD-3-Clause](https://pub.dev/packages/flutter_secure_storage/versions/10.3.4/license) |
| glob | 2.2.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/glob/versions/2.2.0/license) |
| hooks | 2.2.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/hooks/versions/2.2.0/license) |
| http_parser | 4.1.3 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/http_parser/versions/4.1.3/license) |
| http | 1.7.0 | 桌面直接、安卓直接 | [BSD-3-Clause](https://pub.dev/packages/http/versions/1.7.0/license) |
| intl | 0.20.3 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/intl/versions/0.20.3/license) |
| jni_flutter | 1.1.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/jni_flutter/versions/1.1.0/license) |
| jni_util | 1.0.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/jni_util/versions/1.0.0/license) |
| jni | 1.2.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/jni/versions/1.2.1/license) |
| leak_tracker_flutter_testing | 3.0.10 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/leak_tracker_flutter_testing/versions/3.0.10/license) |
| leak_tracker_testing | 3.0.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/leak_tracker_testing/versions/3.0.2/license) |
| leak_tracker | 11.0.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/leak_tracker/versions/11.0.2/license) |
| lints | 6.1.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/lints/versions/6.1.0/license) |
| listen | 1.0.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/listen/versions/1.0.1/license) |
| logging | 1.3.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/logging/versions/1.3.0/license) |
| matcher | 0.12.20 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/matcher/versions/0.12.20/license) |
| material_color_utilities | 0.13.0 | 桌面传递、安卓传递 | [Apache-2.0](https://pub.dev/packages/material_color_utilities/versions/0.13.0/license) |
| material_ui | 1.13.0 | 桌面直接 | [BSD-3-Clause](https://pub.dev/packages/material_ui/versions/1.13.0/license) |
| material_ui | 1.14.0 | 安卓直接 | [BSD-3-Clause](https://pub.dev/packages/material_ui/versions/1.14.0/license) |
| meta | 1.19.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/meta/versions/1.19.0/license) |
| native_toolchain_c | 0.19.6 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/native_toolchain_c/versions/0.19.6/license) |
| nativeapi_flutter | 0.6.3 | 桌面传递 | [MIT](https://pub.dev/packages/nativeapi_flutter/versions/0.6.3/license) |
| nativeapi | 0.6.3 | 桌面传递 | [MIT](https://pub.dev/packages/nativeapi/versions/0.6.3/license) |
| objective_c | 9.6.4 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/objective_c/versions/9.6.4/license) |
| package_config | 3.0.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/package_config/versions/3.0.0/license) |
| path_parsing | 1.1.0 | 桌面直接 | [MIT](https://pub.dev/packages/path_parsing/versions/1.1.0/license) |
| path_provider_android | 2.3.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path_provider_android/versions/2.3.1/license) |
| path_provider_foundation | 2.6.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path_provider_foundation/versions/2.6.0/license) |
| path_provider_linux | 2.2.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path_provider_linux/versions/2.2.2/license) |
| path_provider_platform_interface | 2.1.3 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path_provider_platform_interface/versions/2.1.3/license) |
| path_provider_windows | 2.3.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path_provider_windows/versions/2.3.0/license) |
| path_provider | 2.1.6 | 桌面直接、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path_provider/versions/2.1.6/license) |
| path | 1.9.1 | 桌面直接、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/path/versions/1.9.1/license) |
| platform | 3.2.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/platform/versions/3.2.0/license) |
| plugin_platform_interface | 2.1.8 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/plugin_platform_interface/versions/2.1.8/license) |
| process | 5.0.6 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/process/versions/5.0.6/license) |
| pub_semver | 2.2.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/pub_semver/versions/2.2.1/license) |
| record_android | 2.3.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/record_android/versions/2.3.0/license) |
| record_darwin | 2.0.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/record_darwin/versions/2.0.0/license) |
| record_linux | 2.2.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/record_linux/versions/2.2.0/license) |
| record_platform_interface | 2.2.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/record_platform_interface/versions/2.2.0/license) |
| record_use | 1.1.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/record_use/versions/1.1.1/license) |
| record_web | 2.2.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/record_web/versions/2.2.0/license) |
| record_windows | 2.4.0 | 桌面传递 | [BSD-3-Clause](https://pub.dev/packages/record_windows/versions/2.4.0/license) |
| record | 7.2.0 | 桌面直接 | [BSD-3-Clause](https://pub.dev/packages/record/versions/7.2.0/license) |
| riverpod | 3.5.0 | 桌面传递 | [MIT](https://pub.dev/packages/riverpod/versions/3.5.0/license) |
| source_span | 1.10.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/source_span/versions/1.10.2/license) |
| stack_trace | 1.12.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/stack_trace/versions/1.12.2/license) |
| state_notifier | 1.0.0 | 桌面传递 | [MIT](https://pub.dev/packages/state_notifier/versions/1.0.0/license) |
| stream_channel | 2.1.4 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/stream_channel/versions/2.1.4/license) |
| string_scanner | 1.4.1 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/string_scanner/versions/1.4.1/license) |
| term_glyph | 1.2.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/term_glyph/versions/1.2.2/license) |
| test_api | 0.7.14 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/test_api/versions/0.7.14/license) |
| tray_manager | 0.9.2 | 桌面直接 | [MIT](https://pub.dev/packages/tray_manager/versions/0.9.2/license) |
| typed_data | 1.4.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/typed_data/versions/1.4.0/license) |
| uuid | 4.7.0 | 桌面传递 | [MIT](https://pub.dev/packages/uuid/versions/4.7.0/license) |
| vector_math | 2.4.4 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/vector_math/versions/2.4.4/license) |
| vm_service | 15.4.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/vm_service/versions/15.4.0/license) |
| web | 1.1.2 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/web/versions/1.1.2/license) |
| win32 | 6.4.0 | 安卓传递 | [BSD-3-Clause](https://pub.dev/packages/win32/versions/6.4.0/license) |
| window_manager | 0.7.2 | 桌面直接 | [MIT](https://pub.dev/packages/window_manager/versions/0.7.2/license) |
| xdg_directories | 1.1.0 | 桌面传递、安卓传递 | [BSD-3-Clause](https://pub.dev/packages/xdg_directories/versions/1.1.0/license) |
| yaml | 3.1.4 | 桌面传递、安卓传递 | [MIT](https://pub.dev/packages/yaml/versions/3.1.4/license) |

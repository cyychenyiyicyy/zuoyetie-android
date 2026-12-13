# 作业帖 Android

[桌面主项目](https://github.com/cyychenyiyicyy/zuoyetie) 的独立 Flutter 客户端。安装后输入与教室电脑相同的 [服务端](https://github.com/cyychenyiyicyy/zuoyetie-server) HTTPS 地址及授权码即可按日期查看、新增作业。需要网络，不使用 Git 仓库储存数据。

地址和授权码由 Android 安全存储保管。切换班级请先断开连接。前台每 30 秒刷新，支持下拉刷新。网络失败时保留已加载的页面和未提交的表单，保存成功后才关闭。重复提交同一个请求不会生成副本。

GitHub Actions 使用 Flutter 3.50.1 构建并上传 APK 和 SHA256SUMS。[下载最新版 APK](https://github.com/cyychenyiyicyy/zuoyetie-android/releases/latest/download/Zuoyetie-Android.apk)。应用在连接页和首页菜单均支持「检查更新」。下载安装包时核对 GitHub 提供的 SHA-256，再由系统文件选择器保存，打开 APK 即可更新。正式版采用固定签名，首次从旧调试签名预览版切换时需要先卸载，卸载会清除本机连接信息，请先记下地址与授权码。MIT 许可证和依赖许可在应用菜单中可查。

# PU-Lite · app

Flutter 客户端源码。仓库根目录的 [README](../README.md) 有完整说明。

```bash
flutter pub get
flutter analyze
flutter build apk --debug
```

产物：`build/app/outputs/flutter-apk/app-debug.apk`

## lib 速查

| 文件 | 职责 |
|---|---|
| `main.dart` | 入口、主题、三 Tab 壳、启动时恢复登录态 |
| `lib_api.dart` | 全部 HTTP 接口（LUT `apis/*` + legacy 表单接口）、X-Sign 签名、上传 |
| `lib_session.dart` | 登录态与本地持久化 |
| `lib_web.dart` | 原生桥：WebView、保存图片、legacy 登录 |
| `lib_msg_read.dart` | 消息已读（本地） |
| `lib_des.dart` | 用户二维码 / 扫码的 DES |
| `ui_home/ui_second/ui_campus` | 首页 / 二课 / 校园 |
| `ui_activity*.dart` | 活动列表·详情·成员·公告·签到·签到记录 |
| `ui_evaluate.dart`、`ui_my_evaluate.dart` | 评价表单 / 我的评价 |
| `ui_tribe*.dart` | 部落发现·详情·成员·部门·相册·我的部落 |
| `ui_notice.dart`、`ui_message.dart` | 通知时间线 / 校内通知详情 |
| `ui_mine.dart`、`ui_settings.dart` | 我的 / 设置 |

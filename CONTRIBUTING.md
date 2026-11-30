# 贡献指南

## 环境

- Flutter ≥ 3.35（本仓库在 3.47 / Dart 3.13 上验证）
- JDK 17、Android SDK 35、Android Build-Tools 35
- Python 3.10+（仅逆向工具链需要，零第三方依赖）

## 提交前自检

```bash
cd app
flutter analyze          # 必须 0 error
flutter build apk --debug
```

## 代码约定

- **接口层只放 `lib_api.dart`**：页面不直接拼 URL、不直接解析 code。
- 每个接口方法上方写清楚「官方对应页面 + 实际字段名」，字段以**真实响应**为准，
  反编译代码只作线索（历史上 `url`→`picUrl`、`list`→`msgList` 都踩过）。
- 页面文件名 `ui_<模块>.dart`，一个文件内不超过 3 个公开 Widget。
- 新页面必须处理三态：加载中 / 空（带原因）/ 错误（可重试）。
- 不要提交任何账号、token、抓包文件、反编译产物。

## 提交信息

`<type>(<scope>): <subject>`，type 取 `feat|fix|docs|refactor|chore`。
例：`feat(activity): server-driven bottom buttons`

## 逆向相关

工具在 `packages/reverse-toolkit`，方法论见 `docs/REVERSE_PLAYBOOK.md`。
新增接口请先在本地跑通再把字段写进文档，避免「照着反编译字段猜」。

# PU-Lite

<p align="center">
  <img src="assets/pu-lite-logo-256.png" width="120" alt="PU-Lite">
</p>

<p align="center">
  轻量、无广告、可自托管的「第二课堂」客户端复刻 · v1.2.0
</p>

---

## 这是什么

PU-Lite 是对某高校「第二课堂 / 口袋校园」Android 客户端（PocketUni 7.1.39，
`com.xyhui`）的**功能复刻**实践。原 App 是 360 加固 + 广告 SDK 全家桶，
本项目用 Flutter 重写了一个干净、轻量的客户端：登录、活动、部落、消息、
签到、评价、我的，一条链路走通，界面与官方逐屏对齐。

图标是把官方 PU 标志**反色**后得到（橙盘白字 → 蓝盘黑字），用于区分复刻版；
项目与官方无任何隶属关系。

> **性质**：个人学习项目，用于研究移动端协议、Flutter 工程化与逆向工程方法。
> 仓库不包含任何官方闭源代码、dex、资源或数据。请自行准备测试账号，
> 不要用于任何商业或批量用途。

## 功能

| 模块 | 能力 |
|---|---|
| 登录 | 学校选择（sid）、账号密码、短信二次验证、登录态持久化 |
| 首页 | 服务端驱动的九宫格入口、活动推荐、搜索 |
| 活动 | 列表 / 筛选 / 详情 / 报名 / **取消报名二次确认** / 收藏 / 评价（新增+编辑+删除）/ 成员 / 公告 / 签到记录 |
| 签到 | 定位签到、扫码签到（`xyhui://activity/{id}/{ts}`）、签到员扫学生码核销 |
| 我的活动 | 5 个状态页签（待审核/未开始/进行中/已结束/已完结） |
| 我的评价 | 待评价 / 已评价，支持编辑与删除 |
| 部落 | 发现、详情、成员（搜索）、部门、加入审核、公告、相册、我的部落 |
| 消息 | 系统通知 + 校内通知合并时间线，本地已读标记、全部已读 |
| 我的 | 资料、学时/诚信度/银豆、签到员工作台、我的收藏、二维码（可存相册）、设置、自定义壁纸（相册选择、预览、恢复默认） |

## 技术栈

- **Flutter 3.47 / Dart 3.13**，Material 3，单 Activity
- **原生桥**：`MethodChannel("pulite/web")` —— 原生 WebView、下载/存图、
  MediaStore 写入、旧版（legacy）登录签名
- **HTTP**：`package:http`，自实现 `X-Sign`（AES-128-CBC + PKCS#7 + 随机 IV）
- **本地存储**：`shared_preferences`

## 目录结构

```
app/                          Flutter 客户端
  lib/
    main.dart                 入口 + 主题 + 三 Tab 壳
    lib_api.dart              全部接口封装（LUT 新协议 + legacy 老协议）
    lib_session.dart          登录态
    lib_web.dart              原生桥（WebView / 存图 / legacy 登录）
    lib_msg_read.dart         消息已读本地存储
    lib_des.dart              二维码/扫码用的 DES
    ui_*.dart                 逐屏页面（活动/部落/消息/我的/签到…）
  android/                    Android 壳（MainActivity.kt 里是存图与 WebView）
packages/reverse-toolkit/     逆向工具链（纯标准库 Python）
docs/                         协议对照、页面清单、逆向手册
assets/                       品牌资源
```

## 编译

前置：Flutter ≥ 3.35、JDK 17、Android SDK 35。

```bash
cd app
flutter pub get
flutter build apk --debug      # 产物 build/app/outputs/flutter-apk/app-debug.apk
```

首次运行需要在「选择学校」里挑对自己学校 —— 学校 id（sid）参与登录签名，
选错会直接登录失败。

## 协议速记

- 新网关：`https://apis.pocketuni.net/`
  请求头 `Authorization: Bearer <token>:<goId>`，`X-Sign` 为
  `AES-128-CBC(compact-json{echo,client,timestamp})`，随机 IV 前置后 base64。
- 老网关：`https://pocketuni.net`（`Themes/*`、`Event/*` 等表单接口）。
- 关键坑（都写在 `docs/API_MAP.txt` 与 `docs/PARITY.md` 里）：
  - 列表字段不统一：消息列表是 `data.msgList`，其它多是 `data.list`
  - `apis/activity/collect/list` 只认 GET 查询串，POST body 会 404
  - `apis/tribe/myList` 的 `type` 必须是 JSON number
  - 相册字段是 `picUrl`，不是 `url`
  - 活动底部按钮完全由服务端 `buttonInfo[].event` 驱动
    （`join/cancel/cancel_apply/signIn/signOut/evaluate/collect`）

## 路线图

- [ ] 活动管理台（发起活动、审核、核销看板）
- [ ] 投票式评价、他人评价列表
- [ ] 部落公告发布 / 相册上传
- [ ] 中途签到（`apis/activity/midWay/sign`）
- [x] 免责声明与隐私说明页（设置 → 隐私与使用说明）

## 贡献

见 `CONTRIBUTING.md`。所有提交请先跑 `flutter analyze` 保持零 error。

## 许可

MIT，见 `LICENSE`。

---

### English summary

PU-Lite is an educational, ad-free Flutter re-implementation of a Chinese
campus "second classroom" Android app. It ships no proprietary assets; the
launcher icon is the original mark with inverted colors. Interface behavior is
reproduced from observed HTTP traffic and decompiled **structure** only. Use it
with your own account, for learning.

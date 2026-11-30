# Changelog

## 1.2.0 — 2026-10-20

品牌与开源
- 反色官方启动图标（`mipmap-xxxhdpi/ic_launcher_round.png`，橙底白 pu + 第二课堂），
  得到蓝底白 pu 的新标识；含 adaptive icon、各密度启动图标与登录页头部
- 应用名统一为 **PU-Lite**，版本 1.2.0（versionCode 10200）
- 仓库开源化：README / LICENSE(MIT) / CONTRIBUTING / docs

功能
- 活动详情底部按钮改为**服务端 buttonInfo 驱动**：文案、可点状态、事件全部来自接口
  （`join / cancel / cancel_apply / signIn / signOut / evaluate / collect`）
- 报名可取消时点「已报名」弹二次确认，附服务端取消规则；待审核申请可填理由撤回
- 新增活动签到页：定位签到 / 扫码签到（`xyhui://activity/{id}/{ts}`）
- 新增签到记录、活动公告、活动成员（搜索+分页）
- 部落子页补齐：成员、部门、加入审核、公告、相册；新增「我的部落」
- 消息中心取消分类，合并为单条时间线；本地已读标记 + 全部已读
- 「我的」新增签到员工作台：可签到的活动、我管理的活动一目了然
- 我的二维码支持保存到相册

修复
- 我的评价页 TabBar 缺少 controller 导致红屏
- 相册保存失败（Android 11+ 对集合 URI 更新 IS_PENDING 被拒）：
  改为对行 URI 落盘，API 21–28 走公共 Pictures + MediaScanner
- 消息角标取 `msg/all` 与实际列表不符，改按本地未读计算
- 部落成员 level 是 int（1 负责人 / 2 管理员），活动成员 level 是中文串，分开渲染

## 1.0.3 — 2026-09-23

- 修复部落详情崩溃、相册 `picUrl` 字段、评价功能上线

## 1.0.0 — 2026-09-14

- 首个可用版本：登录、活动列表/详情/报名、我的、二维码

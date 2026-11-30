# PU Lite ↔ 官方 7.1.39 页面对照表

> 目标：功能完全一致。左列是 `decompiled-app/sources/com/lut/**/*Act.java`（57 个
> Activity，360 加固脱壳后还原），右列是 `pu_lite/lib/ui_*.dart` 中对应实现。
> 状态：✅ 已实现并对照过真实接口 / 🟡 部分实现 / ⬜ 未做

## 一、活动（activity/act，18 个）

| 官方 Activity | 克隆实现 | 接口 | 状态 |
|---|---|---|---|
| ActivityDetailAct | ui_activity.dart `ActivityDetailPage` | apis/activity/info + member + news | ✅ |
| ActivityMemberAct | ui_activity_member.dart | apis/activity/member | ✅ |
| AllPlayerAct | ui_activity_member.dart（同一列表） | 同上 | ✅ |
| ActivityNoticesAct | ui_activity_notice.dart | apis/activity/news/list | ✅ |
| AddActivityNoticeAct | ⬜（主办方发布公告） | apis/activity/news/add | ⬜ |
| ActivitySignResultAct | ui_sign_result.dart | apis/activity/sign/result | ✅ |
| ActivitySignGpsAct | ui_sign.dart | apis/activity/signInGps / signOutGps | ✅ |
| CheckInHalfwayAct | 🟡 中途签到记录只读展示 | apis/activity/midWay/sign + record | 🟡 |
| MyActivityAct | ui_my_activity.dart（5 个 tab） | apis/activity/myList/new | ✅ |
| MyEvaluateAct | ui_my_evaluate.dart（2 个 tab） | apis/todo/evaluate + has-evaluate | ✅ |
| AddEvaluateAct | ui_evaluate.dart（含编辑） | apis/activity/evaluate/add | ✅ |
| AddVoteEvaluateAct | ⬜ 投票式评价 | apis/activity/evaluate/vote | ⬜ |
| AllActivityEvaluateAct | 🟡 活动评价列表（详情页内嵌） | apis/activity/evaluate/list | 🟡 |
| PlayerAllEvaluateAct | ⬜ 某人的全部评价（他人主页） | apis/activity/evaluate/user | ⬜ |
| PlayerDetailsAct | ui_profile_user.dart | apis/other/index/{uid} | ✅ |
| ActivityCalendarLutAct | ui_calendar.dart | apis/activity/calendar | ✅ |
| ActivityManageAct | ⬜ 主办方管理台（签到码/核销） | 多个 | ⬜ |
| ActivityApplyConfigAct / ActivityApplyFinishAct | ui_apply.dart | apis/activity/apply | 🟡 |
| CreateActivityAct | ⬜ 发起活动 | apis/activity/add | ⬜ |
| ChooseAllowTribeAct | ⬜ 选择可见部落 | — | ⬜ |

## 二、消息（msg/act，4 个）

| 官方 | 克隆 | 接口 | 状态 |
|---|---|---|---|
| MessageAct | ui_message.dart `MessageHubPage` | apis/msg/all + notify/count | ✅ |
| SchoolMsgAct | ui_message.dart `SchoolMsgPage`（4 tab） | apis/msg/list {type} | ✅ |
| SchoolMsgDetailAct | ui_message.dart `SchoolMsgDetailPage` | apis/msg/detail/{id} | ✅ |
| SysMsgAct | ui_message.dart `SysMsgPage` | apis/msg/notify/list | ✅ |

## 三、部落（tribe/act，13 个）

| 官方 | 克隆 | 接口 | 状态 |
|---|---|---|---|
| FindTribeAct | ui_tribe.dart | apis/tribe/list | ✅ |
| MyLutTribeAct | ui_tribe_mine.dart（已加入/我管理） | apis/tribe/myList {type:int} | ✅ |
| TribeDetailAct | ui_tribe_detail.dart | apis/tribe/info | ✅ |
| TribeMemberAct | ui_tribe_pages.dart `TribeMemberPage` | apis/tribe/memberList | ✅ |
| TribeDepartmentAct | ui_tribe_pages.dart `TribeDepartPage` | apis/tribe/depart/list | ✅ |
| DepartmentMemberAct | ui_tribe_pages.dart `TribeDepartMemberPage` | apis/tribe/depart/memberList | ✅ |
| TribeNoticesAct | ui_tribe_pages.dart `TribeNewsPage` | apis/tribe/news/list | ✅ |
| AddTribeNoticeAct | ⬜ 发布公告 | apis/tribe/news/add（已封装） | 🟡 |
| TribePhotoAlbumAct | ui_tribe_pages.dart `TribeGalleryPage` | apis/tribe/gallery/list | ✅ |
| PhotoAlbumUploadAct | ⬜ 上传相册 | apis/tribe/gallery/add（已封装） | 🟡 |
| JoinInLutTribeAct | 🟡 详情页直接申请加入 | apis/tribe/join | 🟡 |
| TribeJoinInfoAct | 🟡 审核成员列表 | apis/tribe/member/auditList | ✅ |
| TribeTeacherAct | ⬜ 指导老师 | apis/tribe/teacher/list | ⬜ |
| TodoTribeAct | ⬜ 部落待办 | apis/todo/TribeTodo（已封装） | 🟡 |

## 四、我的（mine/act，17 个）

| 官方 | 克隆 | 接口 | 状态 |
|---|---|---|---|
| LutSettingAct | ui_settings.dart | — | ✅ |
| AccountSecurityAct | ui_settings.dart | — | ✅ |
| ModificationPwdAct | ui_settings.dart `ChangePasswordPage` | apis/user/reset-passwd | ✅ |
| ModificationPhoneAct | ui_settings.dart `BindPhonePage` | apis/personal/bind/phone + send/code | ✅ |
| MyCollectAct | ui_collect.dart | apis/activity/collect/list | ✅ |
| MyQRCodeAct | ui_qr.dart | apis/other/qr | ✅ |
| UserInfoAct | ui_profile.dart | uc/user/infocurr | ✅ |
| ModificationInfoAct | 🟡 资料编辑（头像/昵称待接） | apis/user/update | 🟡 |
| UpdateDescriptionAct | ⬜ 个性签名 | apis/user/description | ⬜ |
| FriendAct | ⬜ 好友/关注 | apis/user/friend | ⬜ |
| AboutAct | ✅ 关于弹窗 | — | ✅ |
| LogOutAct | ✅ 退出登录 | — | ✅ |
| ResetPwdAct / ForgetPwdAct | ⬜ 找回密码 | uc/user/reset | ⬜ |
| LutRegisterAct / LutChooseCollegeAct | ⬜ 注册 | uc/user/register | ⬜ |
| LoginPrivacyLutAct | ⬜ 隐私协议页 | — | ⬜ |

## 五、其它

| 官方 | 克隆 | 状态 |
|---|---|---|
| ScanActivity（扫码签到/签到员） | ui_scan.dart | ✅ |
| 首页 LutHomeFrag / 广场 SquareMainFragment | ui_home.dart / ui_second.dart | 🟡 |
| 校园生活（legacy Themes/SchoolWeiboList） | ui_campus.dart + ui_post_* | ✅ |

---

## 对接口时踩过的坑（每一条都用真实响应验证过）

1. `apis/msg/list` 返回的是 `data.msgList`，不是 `data.list`。
2. `apis/activity/collect/list` 是 **GET + 查询串**，用 POST 传 body 会 404。
3. `apis/tribe/myList` 的 `type` 必须是 JSON **number**，传字符串返回
   `500 type mismatch for field "type"`。
4. 活动成员 `level` 是**中文串**（管理员/签到员），部落成员 `level` 是 **int**
   （1 负责人 / 2 管理员），两处不能共用一个渲染逻辑。
5. 相册字段是 `picUrl`，早期误用 `url` 导致整屏灰块。
6. `apis/activity/sign/result` 返回 `isSignIn/signInTime/signInAddress/
   isMidSign/midSignList/multiSignOkCount`，与官方实体一致。
7. 扫码签到码格式 `xyhui://activity/{activityId}/{timestamp}`，
   走 `GET apis/activity/signIn/activity/code`（query：activityId、timestamp、
   signInAddress、longitude、latitude）。
8. 定位签到只需 `signInAddress` 文本，不校验经纬度 —— 所以无高德 SDK 也能签。

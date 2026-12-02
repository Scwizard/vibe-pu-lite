import 'package:flutter/material.dart';

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('隐私与使用说明')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('关于 PU-Lite', style: heading),
            const Text('PU-Lite 是独立开发的学习项目，与 PocketUni 官方无隶属关系。'
                '登录、报名和签到会向 PocketUni 服务提交请求，活动结果以服务端记录为准。'),
            const SizedBox(height: 20),
            Text('保存在设备上的信息', style: heading),
            const Text('为了下次打开时恢复登录，应用会在本机的应用偏好设置中保存登录凭据、账号标识、'
                '姓名、学校和头像地址。部分内嵌业务网页也会使用登录信息识别当前账号。'),
            const SizedBox(height: 20),
            Text('扫码与相册', style: heading),
            const Text('打开扫码页面时，应用使用相机识别二维码，可用于活动签到或签到员核销。'
                '你可以在系统设置中管理相机权限。主动保存到相册的二维码图片可在系统相册中删除。'),
            const SizedBox(height: 20),
            Text('自定义壁纸', style: heading),
            const Text('从相册选择的壁纸会复制到本机应用私有目录，仅用于页面背景。'
                '退出账号后壁纸仍保留，可在设置中的“自定义壁纸”恢复默认背景并删除已保存的壁纸。'),
            const SizedBox(height: 20),
            Text('退出登录后', style: heading),
            const Text('退出会移除应用偏好设置中的登录凭据、账号资料和学校信息。'
                '按账号保存的消息已读记录和已存入相册的图片会保留。'
                '已经提交的报名、签到等服务端记录也会保留。'),
          ],
        ),
      ),
    );
  }
}

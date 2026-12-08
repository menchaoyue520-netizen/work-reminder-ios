# 智能工作提醒 iOS（WorkReminder）

面向科士达 UPS 售后的个人工作管理 App：纯本地存储、无需账号与网络。

## 功能

- **一句话新增**：输入「明天下午3点联系济南移动刘经理，确认 YMK3300 模块升级进度，周五之前完成」，自动识别日期、时间、客户、联系人、设备型号与紧急程度；确认后可一键建档。
- **持续提醒**：每天 09:00 / 15:00 / 20:00 滚动提醒未完成任务，即使错过一次也会在下一个时段继续；通知内可直接「已完成 / 稍后 30 分钟 / 稍后 1 小时 / 明天处理 / 关闭该任务提醒 / 查看详情」。
- **客户与联系人**：单位档案、联系人（姓+职位）、需求记录、沟通记录、关联任务/项目/设备；支持拨号、复制微信、Apple 地图导航。
- **UPS 设备档案**：型号、序列号、功率、电池组、安装位置、质保；多次维修记录（现象/处理/配件/结果/测试数据/现场照片）。
- **项目管理**：六阶段（勘察-方案-备货-施工-调试-验收）、任务进度自动汇总。
- **统计导出**：今日/本周/本月完成率、近 7 天柱状、客户跟进、设备异常、项目进度；任务/客户/设备/沟通/项目 CSV 与 PDF 导出，周总结可编辑后导 PDF。
- **附件**：文件导入、相簿照片、QuickLook 预览。
- **安全与隐私**：Face ID / Touch ID 应用锁；可选密码加密备份与恢复；数据只存本机沙盒。

## 技术说明

- SwiftUI，iOS 17.0+，iPhone 竖屏。
- 单一 JSON 原子持久化（Application Support/WorkReminder/store.json），附件存同目录 Attachments。
- `UNUserNotificationCenter` 滚动排程，最多保留最近 60 条待发通知，回前台或动作后自动重建。
- 语音输入使用 Speech + AVAudioEngine，优先设备端识别。

## 目录

```
WorkReminder/            应用源码与资源（16 个 Swift 文件 + Info.plist + Assets）
project.yml              XcodeGen 工程描述
codemagic.yaml           Codemagic 云端免签构建
.github/workflows/       GitHub Actions 免签构建（备选）
```

## 本地/云端构建

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project WorkReminder.xcodeproj -scheme WorkReminder \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/WorkReminder.app Payload/
zip -qr WorkReminder-unsigned.ipa Payload
```

## 安装到 iPhone（Windows 也可）

1. 电脑安装 [Sideloadly](https://sideloadly.io/) 与 iTunes（Apple 驱动）。
2. 数据线连接 iPhone，信任此电脑。
3. 将 `WorkReminder-unsigned.ipa` 拖入 Sideloadly，Apple ID 填自己的，勾选 Sideloadly 的 Anisette 认证，点击 Start。
4. iPhone 上「设置 > 通用 > VPN与设备管理」信任开发者证书。
5. 首次打开按提示允许通知、麦克风、语音识别、相册权限。

> 免费 Apple ID 签名有效期 7 天，到期用同样步骤重签即可；付费开发者账号为 1 年。

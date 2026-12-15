# v1.24.0 单机版 · 构建 436

首次运行默认中文，主菜单最下排的 English 和「简体中文」按钮用于切换语言。点选后会重新载入菜单。设置与当前档案同目录，文件名以 `-language.cfg` 结尾。语言不参与战斗配置指纹计算，通关记录、地图印章和单人远征继续点沿用旧档。

![英文主菜单](./menu-en.png)

## 文件与发布状态

| 文件 | 用途 |
| --- | --- |
| ShouDengRen-1.24.0-windows-x64.zip | 解压运行 Windows x64 Release，未做 Windows 代码签名 |
| ShouDengRen-1.24.0-android.apk | 可直接安装的调试包。签名与 1.23.0 测试包一致，仅供测试 |
| ShouDengRen-1.24.0-android-release-unsigned.apk | 正式构建，尚未签名。使用自己的发布密钥签名、验证并真机复测后再分发 |
| ShouDengRen-1.24.0-ios-xcode.zip | 在 Mac 上打开工程，配置签名并构建。见 [iPhone 试玩](../../iPhone试玩.md) |

三端都不创建联机大厅，不监听房间广播。导出预设排除局域网会话、合作远征和网络快照脚本，安卓关闭 INTERNET 权限，iOS 移除局域网用途说明。联机源码保留在仓库中。将来恢复时需一起调整 `game/app/app.gd` 的 `ENABLE_LAN`、导出排除项、平台网络设置，补上大厅翻译并复测网络用例。

## 维护与验证

英文措辞集中在 [english.gd](../../../game/ui/english.gd)。中文原文作为键，修改时同步更新两边。先翻译格式字符串再插入数值，保留占位符数量和顺序。场景静态文案由 [language.gd](../../../game/ui/language.gd) 在菜单初始化时处理，动态字符串通过 `Lang.t()` 获取。

- Godot 4.8 无界面测试 41 组通过。触控模拟 960×540 和 1200×540 通过。语言专项可用 `godot --headless --fixed-fps 60 --script res://tests/solo_language_smoke.gd` 运行。
- 在 Windows 上加载导出的 Windows、两份安卓资源和 iOS PCK，检查中文切英文、重载、地图及试用入口、升级、暂停、结算、同种子重开、切回中文，全部通过。
- 已检查四个导出文件不含联机模块，检查安卓权限和对齐、测试版签名及 iOS 工程配置。移动端尚未真机复测，尚未上传发行平台。

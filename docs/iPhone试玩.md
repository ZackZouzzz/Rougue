# 在自己的 iPhone 上试玩《守灯人》

《守灯人》1.23.0 的 iOS 试玩工程内置简体中文字体，包含 iPhone 触控界面。Windows 导出了 Xcode 工程，最后的编译、Apple 签名和真机安装在 Mac 上完成。[Godot 4.8 的 iOS 导出说明](https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_ios.html)

## 试玩 1.23.0 引火索与回声

主菜单点「回声试用」，选矿道或荒原。先放灯，等敌人进入四米内，回声术士就会自动铺线。让追兵走到旧灯位的紫色箭头前，提前约 0.7 秒点收灯。双火可触发留薪，换霜针可触发蒸汽爆发。回响冷却 8 秒，试用不写入正式解锁进度。

## 荒原高难度补给

选择荒原灯站的困难或噩梦难度。点灯时留在圈内，半血及以下可以回血。最后一座灯台点亮时，圈内存活角色还能获得短暂保护。

已安装旧版时，建议沿用此前的 Team 和 Bundle Identifier，保留现有存档。请用新版整套工程编译。进入「普通 → 守灯人」，选择闪电链作为副法术，到荒原灯站绕着追兵移动。每次闪电链命中后，靠近角色的追兵会受到追加电击。简单模式保留单体小火球。六张正式地图都已接入独立循环配乐。主菜单和三分钟试玩没有背景音乐，想试听请进入正式地图。

## 只修复 1.10.0 工程的中文方框

若 Mac 已有 1.10.0 的 Xcode 工程，保留原来的签名和 Bundle Identifier。先备份工程目录中的 `ShouDengRen.pck`，然后用 1.10.0 中文修复包里的同名文件覆盖它。文件与 `ShouDengRen.xcodeproj` 同级。连接 iPhone，选中原来的工程和设备，点击 **Run ▶**。不需要把字体单独安装到手机，也不必卸载游戏。

进入三分钟试玩，检查「生命」「击败」「暂停」「放灯」和灯台上方的中文，再升一级检查卡面。如果仍显示方框，确认替换的是这次打开的工程旁边的文件，在 Xcode 执行 **Product → Clean Build Folder** 后重新运行。

## 用 Mac 安装到自己的 iPhone

1. 把 `ShouDengRen-1.23.0-ios-xcode.zip` 整包复制到 Mac，解压后打开 `ShouDengRen.xcodeproj`。工程旁的 PCK 和框架目录需要留在原位。
2. 在 Xcode 的 **Settings → Accounts** 登录自己的 Apple 账户。在左侧点工程，再在 **TARGETS → ShouDengRen → Signing & Capabilities** 勾选 **Automatically manage signing**，选择自己的 **Personal Team** 或开发团队。如提示 Bundle Identifier 已被占用，可改为带有你自己的名字的反域名标识。
3. 用数据线连接并解锁 iPhone，按系统提示信任 Mac。在 Xcode 顶部选这台 iPhone，点击 **Run ▶**。如提示开发者模式，到 iPhone 的 **设置 → 隐私与安全性 → 开发者模式** 开启，重启确认后再次点击 **Run ▶**。[Apple 真机运行说明](https://help.apple.com/xcode/mac/current/en.lproj/dev5a825a1ca.html) · [Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
4. 安装后从桌面打开《守灯人》，横屏用左侧摇杆移动，点右侧按钮收放灯。可以先玩「简单 → 三分钟试玩」，或用「普通 → 巡夜人 → 熄风矿道」体验霜针穿透和折射。

免费 Personal Team 的设备签名配置有效期为 7 天。到期后再次连上 Xcode 运行即可续签。[Apple 开发者账户说明](https://developer.apple.com/help/account/basics/about-your-developer-account/)

如果要从 Godot 重新导出，在 `iOS` 预设内填入自己的 Team ID。若要让其他测试者从 TestFlight 安装，需要 Apple Developer Program 团队上传签名构建并发出测试邀请。[Apple TestFlight 说明](https://developer.apple.com/testflight/)

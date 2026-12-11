# 守灯人

当前版本是 Windows 单人 2.5D 灰盒原型，已实现 M3.2。从主菜单点击「开始」，在三分钟内点亮出生点右上方的灯台即可获胜。

用 WASD 移动到灯台旁，按空格放灯，留在金圈内累计充能 8 秒。离开金圈或按空格收灯会保留已完成的进度，再放灯或回到圈内可继续。第一次开始充能时，两侧各出现一组守卫。紫色冲锋怪瞄准后会画出红色斜纹路线，横向走出路线可以躲开冲锋。

寒环让敌人减速 30%，持续 2 秒。火矢点燃敌人，持续 2 秒，每秒伤害 1 点。火矢命中冰缓目标时消耗其冰缓，触发半径 0.64、伤害 8 点的蒸汽爆发。爆发溅射会保留旁边怪物的冰缓。

想直接试蒸汽反应，可以点击主菜单的「末段充能练习」。角色在灯台旁开局，装备火矢和寒环，按空格放灯后只需再充能 2 秒。重新开始会重复同一固定种子的练习。

走近绿色晶体即可拾取。初次升级需要 3 点经验，之后每级比上一级多 2 点。每轮从合法选项中抽三张卡。可习得近身范围伤害法术寒环、提升已装备法术，或选择活力、迅捷、拾荒。法术最多携带两种，每种最高 3 级。两种均满级后，每轮仍有三张通用卡。可以连升时，逐轮选择并保留溢出经验。

按 Esc 或点击「暂停」可以冻结战斗，再按 Esc 或点「继续」恢复。生命耗尽或时间用完会结束本局。暂停和结算界面均可点击「重新开始」。按 F3 可查看本局种子、存活敌人和当前战斗实体数量。

## 运行

使用 Godot 4.8 标准版。项目以 `4.8.stable.official.6b1d9928d` 验证，脚本使用 GDScript，渲染器为 Compatibility。[Godot 4.8 官方下载](https://godotengine.org/download/archive/4.8-stable/)

在 Godot 项目管理器中导入 [project.godot](./project.godot)，打开项目后按 F5。主场景入口是 [game/app/app.tscn](./game/app/app.tscn)。

也可以在项目目录打开 PowerShell，把下面的路径替换成实际解压路径来直接启动游戏。

```powershell
$godot = 'C:\path\to\Godot_v4.8-stable_win64_console.exe'
& $godot --path .
```

## 验收

在同一个 PowerShell 窗口运行以下命令。第一条检查默认入口和启动错误。第二条检查三次进局与返回、玩家数量、复位、XZ 平面上的直行与斜行速度和四边碰撞。

```powershell
& $godot --headless --path . --quit-after 3
& $godot --headless --path . --fixed-fps 60 --script res://tests/m0_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m1_1_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m1_2_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m1_3_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m2_1_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m2_2_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m3_1_smoke.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/m3_2_smoke.gd
```

M1.1 测试使用固定种子验证镜头外出生、追击、接触伤害、受伤保护时间和生命重置。
M1.2 测试验证火矢射程、选敌顺序与冷却、命中扣血、死亡事件去重和重开清理。
M1.3 测试验证暂停 5 秒后战斗状态保持、继续、战败结算和一键重开。
M2.1 测试验证死亡掉落、邻近拾取、连续升级逐轮扣除经验、选卡防重和重开清理。
M2.2 测试验证种子复现、刷怪随机源独立、满槽满级候选、火矢穿透和寒环范围与冷却。
M3.1 测试验证远距离收灯、有效放灯范围、离阵续充、守卫一次生成、冲锋锁定与命中，以及点亮和超时结算。
M3.2 测试验证冰缓减速、燃烧刷新与伤害节奏、同帧反应去重、溅射与燃烧结算，以及固定种子练习。

在游戏窗口确认地面、角色和墙体具备俯视角下的立体关系，WASD 按画面方向移动，HUD 始终留在屏幕上。

- [游戏设计与架构](./docs/游戏设计与架构.md)
- [开发计划与 AI 任务单](./docs/开发计划与AI任务单.md)

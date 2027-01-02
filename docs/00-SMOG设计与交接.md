# SMOG

**开发交接**　Windows x64 · Godot 4.5.1 · 键盘与鼠标

玩家指挥战斗群，班组在群命令下自行机动和交火。操作查 [README](../README.md)，修改系统先读下面的对应一行。此页描述当前源码，测试报告中的试验参数只适用于该次对照。

## 当前工程

- 从 [启动.cmd](../启动.cmd) 或 [Godot 工程](../godot/project.godot) 进入[简报室](../godot/view/briefing/menu.tscn)。在桌上选图、编辑 24 格战前编制册，进入[战场](../godot/main.tscn)后按带入的型号采购。战前目录、每群 24 格上限与整编一次购入 12 格是三个不同约束。
- 默认莫斯科，共 [8 张预设](../godot/assets/battlefields.json)。战场地面不标地名，据点保留字母代号，入口用方向符号。模拟每步 0.2 秒，1 个世界单位为 2 米。计时按模拟步计算。
- 单人可用 **P** 托管。局域网由房主模拟，双方独立操作，可各加一名 AI 队友。同阵营共享侦察、控制区和胜负。钱、补员、战术支援冷却和返还按指挥官分账。

## 战斗群与兵力

| 情况 | 当前行为 |
|---|---|
| 下令 | 移动、推进、穿插互相替换。推进按线分配正面，穿插按轴线分配梯队。单独指定驻楼的班按步速和距离保留预约。 |
| 运兵 | 装甲输送、顺路卡车和随班车有各自的下车条件和承伤规则。A 推进时区分载车主动远射和乘员受威胁。 |
| 夺点 | 只检查有效群牌的落点。单方从零累计 10 秒占领，争夺时冻结。后撤和裁撤中的群不能占点。最后一个据点被毁后进入死斗。 |
| 补员 | 残班用储备就地补给，整班损失留下空缺。已付款在途、已归队和后方待命车辆都占编制格。已归队与经费有保障的比例分开计算。 |
| 后撤和裁撤 | **R** 保留编制。单选后按 **L** 确认裁撤，订单按实付退回，活着进入本群入口的单位按剩余战力折价结算。中止只留下尚未离场的余部。死斗禁裁。 |
| AI | 满编率低于一半会下调任务权重。持续缺编且预计补不起才考虑裁撤，保护正在夺点、争点和最后一个仍有地面作战兵力的群。手动指挥不受自动裁撤影响。 |

## 修改入口

| 工作 | 先看 |
|---|---|
| 简报室、编制册、采购 | [菜单](../godot/view/briefing/menu.gd) · [采购栏](../godot/view/market_panel.gd) · [界面与字库](兵种侧栏与字库.md) |
| 指令、稳定编号、联机 | [指令校验](../godot/sim/player_commands.gd) · [局内对象与接口](33-局内对象与接口.md) · [网络](../godot/sim/lan_link.gd) |
| 兵力、经济、补给 | [战斗群](../godot/sim/battlegroup.gd) · [补员](../godot/sim/reinforcements.gd) · [卡车](../godot/sim/field_supply.gd) · [裁撤](../godot/sim/demobilization.gd) |
| 行军、运输、驻楼 | [机动](../godot/sim/unit_motion.gd) · [搭载](../godot/sim/transport.gd) · [班车](../godot/sim/squad_car.gd) · [驻楼](../godot/sim/garrison.gd) |
| 视野、索敌、交战 | [视野规则](44-地形视野与战争迷雾.md) · [武器与索敌](../godot/sim/weapons.gd) · [射线](../godot/sim/fire_geometry.gd) · [避险](../godot/sim/defilade.gd) |
| AI 与任务分配 | [出兵](../godot/sim/deployment.gd) · [目标分配](../godot/sim/objective_plan.gd) · [行军与复训数据](51-行军尺度与大战场复训.md) |
| 装备与战术支援 | [阵营与班车](52-北约装备与步兵配车.md) · [地面装备](地面战斗尺度核查.md) · [空战与天气](空战支援与天气尺度.md) · [DEFCON 与死斗](32-DEFCON与战术核打击.md) |
| 地图、渲染与声音 | [莫斯科](莫斯科地图.md) · [地表](30-近景地表.md) · [比例核查](建筑与单位比例核查.md) · [战斗音效](../godot/view/combat_audio.gd) |

## 混编推进

[接敌分工](../godot/sim/assault.gd)在运输调度前处理玩家与 AI 的 A 命令。各班分别判断搭乘、接近或短停，战车可以短时掩护。临时[接近路线](../godot/sim/assault_route.gd)只影响局部移动，保留原群牌、目标线、占点与撤销历史。停止、改令、撤退和裁撤优先。C 显示己方分工，悬停步兵可查看射程缺口。

[AI 指挥](../godot/sim/command_policy.gd)区分主攻、外围支援和最终追击。敌情闪断时保留有用的推进路线，公开警报和争点空缺可以提前打断。扩编和取消补员不再清空正在执行的步兵接敌动作。查反复改令时，分开统计 AI 任务变化、画线末点偏移和死斗追击，先跑[混编指挥检查](../godot/tests/infantry_orders.gd)。[混编模型](../godot/sim/infantry_policy.gd)处理续行、观察哨和入口选择。[自对战训练](../godot/sim/field_policy.gd)补充入口、任务与窗口评分。复现权重用[训练数据和脚本](../work/mixed_command/README.md)，无需启动游戏。

[进驻建筑](../godot/sim/garrison.gd)会检查门口与窗口。AI 可以在最后一段提前下车观察路口或据点。临时射位有时间上限，到达终点附近可以驻守。人员运动按[步幅和姿态时间](../godot/view/rhythm.gd)取帧，卧倒和起身还要同步倒地表现。排查无射击的班组时，用[逐班观察](../work/mixed_command/participation.gd)区分等待接载、行军、射程不足、遮挡和阵亡。

诊断时先查[发现和瞄准条件](44-地形视野与战争迷雾.md)，再查射手、弹种、射程和通路。用[受控接敌与正式地图对照](53-混编指挥与战斗群裁撤.md)区分实际射击、命中、占点和存活。两群拆分、固定延后第二批等旧试验仅保留在[实验目录](../work/mixed_command/README.md)。

## 验证

在仓库根目录用 PowerShell 按改动选一行。第三行对照两阵营的实际装备和尺度。

```powershell
.\godot\tests\verify.ps1 -Tests demobilization,demobilization_gates,demobilization_lan,deathmatch
.\godot\tests\verify.ps1 -Tests infantry_orders,infantry_actions,assault,combined,group_orders,squad_car,terrain_vision,visibility_parity,coordination
.\godot\tests\verify.ps1 -Tests eras,ground_scale,air_scale,support_ranges
```

联机回归只在同机回环地址运行，不能证明跨设备体验。修改原生代码后重编 [native/build.py](../native/build.py)，重启再对照纯脚本。交接页由当前文件生成，运行 `node work/handoff/build.cjs` 后用 `node work/handoff/check.cjs` 检查。生成需 Node.js 和 marked，离线核验另需 Playwright 与 Edge。

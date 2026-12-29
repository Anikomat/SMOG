# 河谷前线 · Godot 迁移 03

> 迁移阶段存档。现行三维入口、装备、训练权重、操作和验收见 [SMOG 设计与交接](00-SMOG设计与交接.md)。

[启动试玩](../启动.cmd) · [工程](../godot/project.godot) · [开局](../work/migration/opening.png) · [接敌](../work/migration/contact.png) · [近景](../work/migration/close.png) · [交火演示](../work/migration/volleys.webp) · [控制区](../work/migration/control_hex.png) · [双湖谷](../work/migration/generated.png)

项目使用本地 Godot 4.5.1 标准版，默认用 Vulkan 渲染。Windows 下双击根目录启动脚本，或在 Godot 导入 godot/project.godot 后按 F5。保留 [HTML v46](../outputs/河谷前线-双线分兵版.html) 对比玩法。默认对局由 Godot 独立运行。生成新地图会调用本机 Node、Playwright 和无界面 Edge，离线运行 v46 原有地图生成与地表绘制代码。

## 试玩

初始暂停，双方各有 $2160 和一个空群。右栏用下拉框切换型号，点击购买或拖入底部群牌。常用页同时显示 16 张单位卡，滚轮查看剩余型号。点战场上的北、中、南指定进场口。点群牌旁的加号新建空群。空格启停，P 托管，F3 查看性能。开局前使用右侧收入滑条选择 0 至 5 倍，步长 0.25。顶部控制模拟的 1、2、5 倍速。

中键拖动，滚轮缩放，F 全图。点击底部群牌定位，左键框选。右键单击移动，A 拖画展开线，D 沿绘制路径行军，Q 拖动指定轰炸区，Shift+Q 取消。手动画线接管蓝军。黄色为在场数与编制数之比，绿色为组织度。远景只显示群牌，放大后显示单位。界面使用 v46 的 Fusion Pixel 字形。S 停止，R 撤退，Z 撤销，Tab 放大雷达，V 控制区，H 简报，N 选择战场。

## 雪地战场

按 N 打开[战场预览](../work/migration/newMap.png)，选择地图后点右下角开始新局。默认平原和自定义地图仍可选。每张雪地图设五个中立据点、双方各两个后方据点和各三个边缘进场口。湖面禁止泅渡，山脊沿用现有山地移动和视线规则。

| 战场 | 范围 | 适合测试 |
| --- | --- | --- |
| [霜脊盆地](../work/migration/winter_basin.png) | 16 × 16 km 全图 | 跨高地展开、纵深穿插 |
| [西城街垒](../work/migration/winter_west_close.png) | 8 × 8 km 西侧街区 | 分路行军、路口交火与建筑遮挡 |
| [东湖林线](../work/migration/winter_lake_close.png) | 8 × 8 km 东南湖区 | 湖岸绕行、林间侦察 |

三张图共用本地随机遭遇战文件 RandMap.Map 的布局。地形类别、道路中心线、湖岸和建筑群按本项目比例重采样，渲染使用项目自己的像素素材。全图按原八个起点中的六个外围点映射进场方向，内侧两点转为争夺目标。局部图另设进场口和据点。

游戏运行只读 godot/assets/winter 下的预生成数据。修改布局可用 Python 和 lzokay 2.1.0 执行 `python work/migration/snow_map.py "<RandMap.Map 路径>"`，再在项目的 Node 环境执行 `node work/migration/art.cjs --winter godot/assets/winter/west west`。其余两个区域将命令中两处 west 同步改成 basin 或 lake。[转换脚本](../work/migration/winter.cjs) 仅针对这份随机地图。运行 [winter.gd](../godot/tests/winter.gd) 可检查换图、陆路连通性、近景分块和 AI 接敌。

## 资源与迁移

[美术导出工具](../work/migration/art.cjs) 按 v46 的材质绘制器生成远、中、近三档地表、地面高度与遮挡深度。近景分块按视口加载。雷达使用独立的低分辨率顶视图。单位沿用 45° 正交视角。步兵、车体和武器座使用三张 32 朝向图集。侧栏使用 chips.png，悬停与拖放使用 portraits.png。详见[单位美术与动画](14-单位美术与动画.md)和[导出工具](../work/miniatures/bake.cjs)。字体许可在 godot/assets 下。

默认平原的斜视地表与遮挡图已打包。地图生成器使用本机用户目录下已有的 Codex Node 运行时，依赖 work/v46 和 work/migration/art.cjs，缺失时保留当前战局。按 N 打开自定义地图页，选择地形、边长、种子和泅渡规则。原始雾川固定 8 km，旷野平原禁泅渡。地图缓存在 Godot 用户目录的 mapA、mapB 两个目录交替写入。

## 模块边界

| 层 | 职责与约束 |
| --- | --- |
| [场景数据](../godot/assets/scenario.json) | 16 km 平原、200×200 通行与高度采样、边缘入口、9 个据点、18 型装备、32 个槽和 9 套模板。一个世界单位为 10 米。 |
| [会话](../godot/sim/session.gd) | 一条长期工作线程持有可变战局。主线程发送指令批次，工作线程依序执行并发布只读快照。互斥锁只保护交接。最多一份在途请求，正常退出唤醒并回收线程。 |
| [模拟](../godot/sim/battle.gd) | 5 Hz 固定步长，结算资金、群命令、部署、移动、交火、恢复、占点。群和小组是数据对象，不创建独立场景或物理节点。随机数由模拟种子控制。 |
| [地形](../godot/sim/terrain.gd) | 陆地和两栖各有一张六邻接 AStar2D 通路图。相同起讫格共享路径，每步最多 24 次新搜索。移动前拉直开阔段，落点按单位编号分散。静态高程和投影供视图只读。 |
| [武器](../godot/sim/weapons.gd) | 阵营分桶，64 世界单位一格，分三批观察。可用的直射槽共享邻域扫描和目标射界判断。曲射单独调度，落点延迟结算。 |
| [战场](../godot/view/field.gd) | 预烘焙地面，单一斜视、32 朝向双阵营图集，视口裁剪、插值、MultiMeshInstance2D 批绘。着色器读取朝向、型号和生命。 |
| [交互](../godot/view/main.gd) | 主线程处理输入、HUD、效果和镜头，最多保留 0.6 秒时间欠账，过载时模拟降速。渲染不决定伤害与命中。 |

[初始数据提取工具](../work/migration/export.cjs) 从 work/v46/沙盘测试.html 导出静态资源，需要 Node 与 Playwright。重跑会覆盖导出的 PNG 和 JSON。正式调参前保留独立副本。发布导出包时需要包括 assets/scenario.json。

## 弹道与视觉计时

[特效播放](../godot/view/effects.gd) 使用发射点和落点的地图距离计算直射飞行时间。为适应沙盘节奏，显示速度经过时间压缩，不用于推算现实弹道。直射仍按开火时的判定结算，曲射的飞行时间由模拟给出，落地特效与预定爆炸同步。

普通弹只显示枪口与落点。每个武器槽分别记录弹序，跨点射延续。步枪每 10 发、机枪每 5 发、重机枪每 4 发、机炮每 3 发显示一次曳光。这些是可调整的游戏显示参数。动能炮弹显示短促反光，火箭和导弹有尾焰与烟迹。落地扬尘、金属火星和水花按命中结果与落点区分。

## 验证与性能基线

从项目根目录在 PowerShell 运行，下列脚本使用已有引擎。首次检出先导入资源。

```powershell
$engine = (Resolve-Path 'work/engine/*console.exe').Path
& $engine --headless --path godot --import
& $engine --headless --path godot --script tests/suite.gd
& $engine --path godot --resolution 1440x900 --script tests/play.gd
& $engine --path godot --resolution 1440x900 --script tests/hud.gd
& $engine --path godot --resolution 1440x900 --script tests/march.gd
& $engine --path godot --resolution 1440x900 --script tests/volleys.gd
```

[模拟测试](../godot/tests/suite.gd) 覆盖空场、支付、边缘部署、命令替换、多群分段、平行纵队、混合选敌、独立装填和曲射延迟。[窗口测试](../godot/tests/play.gd) 检查单位购买、托管和接敌。[面板测试](../godot/tests/hud.gd) 覆盖卡片滚动、拖放、创建群、进场方向及已生成地图。寻路回归包含窄桥、无桥河流、泅渡和格内分散。[交火演示](../godot/tests/volleys.gd) 使用固定站位和射击时序检验九种武器效果。

[个体与轮换专项测试](../godot/tests/rotation.gd) 验证个人射击、双武器切换、缺员停火、独立血量、队列、扣费、断补、失车和归队。详见[规则和训练对照](08-个体与轮换.md)。

下表为加入步兵个体后的[本机无渲染密集交火测试](../work/migration/rotation-live-final.log)。使用编辑器二进制，固定种子，每档 40 步，跳过前 5 步。含快照列统计模拟和生成交给前端的数据，排除构造、实际绘制和显示延迟。战损会减少场上数量。

| 初始班组 | 模拟中位数 | 模拟 P95 | 含快照中位数 | 含快照 P95 |
| ---: | ---: | ---: | ---: | ---: |
| 200 | 4.41 ms | 16.38 ms | 6.32 ms | 18.62 ms |
| 1,000 | 33.90 ms | 50.29 ms | 42.53 ms | 59.94 ms |
| 2,000 | 78.34 ms | 112.37 ms | 96.87 ms | 130.94 ms |

常速每步有 200 ms，五倍速只有 40 ms。在 2,000 班组测试中，预筛可开火的武器槽后，交火阶段平均约 60 ms。高倍率下仍可能降速。F3 中 SIM 包含指令和快照耗时，FPS 为实时显示帧率。

## 与 v46 的差异和下一步

1. 固定 45° 沙盘，战场图层仅保留控制区。旧版面板及其快捷键已移除。AI 仍可抽选九套模板，玩家可用右侧卡片逐组部署。
2. [控制区与补给](../godot/sim/front.gd) 使用与寻路相同的六边形坐标，按陆地可达边计算补给。迷雾逐格记录，射界和地表阻挡在连续线段上检测。
3. [软碰撞](../godot/sim/spacing.gd) 允许穿越友军。同一格内可以有多个不同落点。特效按独立的视觉时间播放，使用固定种子的像素贴片。
4. 自定义地图生成仍依赖开发环境。已跑过默认 16 km 平原和一张 8 km 双湖谷，其他边长和种子没有穷举。当前短测不能证明长局平衡、长时间内存稳定性或跨平台一致性。


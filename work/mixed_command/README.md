# 混编接敌对照

[玩家操作与试验结果](../../docs/53-混编指挥与战斗群裁撤.md) · [当前交接](../../docs/00-SMOG设计与交接.md)

从仓库根目录运行。需要导入资源的 Godot 4.5.1 工程和 Node.js 24。默认引擎路径见 [batch.cjs](batch.cjs)，可以通过环境变量 `GODOT` 指定。所有观察器都放在正式工程之外。完整批次约需数分钟至数十分钟，取决于机器性能。

## 如何重跑步兵交火复盘

从项目根目录执行。每条战局日志覆盖八张正式地图。保留地图默认的 30 分钟规则，只改变记录到哪一步。第 4,500 步和第 9,000 步对应 15 和 30 分钟。已经分出胜负的对局提前停止。最后据点被毁后进入死斗，30 分钟的记录仍按同一时刻截取。

```powershell
.\godot\tests\verify.ps1 -Tests infantry_actions,assault,combined,coordination,terrain_vision,visibility_parity
$engine = if ($env:GODOT) { $env:GODOT } else { 'work/engine/Godot_v4.5.1-stable_win64_console.exe' }
$maps = 'plains,crossing,basin,west,lake,freight,four_lakes,moscow'
$probe = (Resolve-Path 'work/mixed_command/participation.gd').Path
$audit = [IO.Directory]::CreateDirectory([IO.Path]::GetFullPath('work/mixed_command/audits')).FullName
foreach ($ticks in 4500,9000) {
    & $engine --headless --path godot --log-file "$audit/default-$ticks.log" --script $probe -- $maps -1 $ticks
    if ($LASTEXITCODE) { throw 'default seed' }
    & $engine --headless --path godot --log-file "$audit/second-$ticks.log" --script $probe -- $maps 270101 $ticks
    if ($LASTEXITCODE) { throw 'second seed' }
    node work/mixed_command/review.cjs "outputs/SMOG-步兵协同/复测-$ticks" "$audit/default-$ticks.log" "$audit/second-$ticks.log"
    if ($LASTEXITCODE) { throw 'invalid batch' }
}
node work/mixed_command/review.cjs 'outputs/SMOG-步兵协同/复测-4500' "$audit/default-4500.log" "$audit/second-4500.log" --follow "$audit/default-9000.log" "$audit/second-9000.log"
```

[participation.gd](participation.gd) 在 [live.gd](live.gd) 的战斗记录器上增加逐班观察。只在事后用真实阵位测量接近程度。可用武器、射程差和班中心射界只使用当时已报告的目标。抽样间隔为一个战局秒，时间短于这个间隔的机会可能遗漏。实际发射与命中直接取自火控事件。每个普通班号只计一次，含步枪班、机枪班和它们的反坦克武器。单独发射肩扛防空弹另记一列。

[review.cjs](review.cjs) 校验地图、种子、班号、开火、命中、幸存及阵亡数，再写出战局汇总与仍在场未开火的逐班 CSV。指定 `--follow` 可以给前 15 分钟的明细追加后半程去向、再等多少秒首发、未开火全灭的最后伤害。脚本核对同一战局的班号、出生时刻、阵营、编成、战斗群和首次开火时刻，不能把两个版本按班号硬配对。只复测当前版本即可生成当前数据。原始对照使用本轮改动前保留的模拟副本，旧 GitHub 发行版的规则与该副本有差异。

### 按动作和后续结果筛选

手头同时有两版的原始日志时，运行下列命令生成可离线打开的交互页。参数顺序是改动前 15 分钟、改动前 30 分钟、发布版 15 分钟、发布版 30 分钟，每组依次为地图默认种子和 270101。每份日志须包含全部八张地图。下例沿用这次复盘的本机文件名。另行复测时改成对应日志名。仓库不含本机战斗日志。

```powershell
node work/mixed_command/follow.cjs 'outputs/SMOG-步兵协同' `
    "$audit/control_official.log" "$audit/control_extra.log" `
    "$audit/prior30_official.log" "$audit/prior30_extra.log" `
    "$audit/bend15_official.log" "$audit/bend15_extra.log" `
    "$audit/bend30_official.log" "$audit/bend30_extra.log"
```

打开 `步兵交火复盘.html`，先选观察时长和地图。点击柱形图按动作或接敌阶段筛选。前 15 分钟的逐班记录可以按后续开火、命中、全灭或仍在场继续筛选。点击列头可排序。

### 固定起点和编成

下面三组测试分别复现 16 场搭车混编、24 场对重装、两批各 48 场坦克伴随徒步班推进。最后一组关闭随班车，保留一辆坦克。两种方向都要跑，不能把正反方向当作两个新种子。各组编成、守军和距离不同，结果分别统计。

```powershell
$attack = (Resolve-Path 'work/mixed_command/assault.gd').Path
$contact = (Resolve-Path 'work/mixed_command/contact.gd').Path
& $engine --headless --path godot --log-file "$audit/mounted.log" --script $attack -- 1 7601 8 540 4 01 1
& $engine --headless --path godot --log-file "$audit/armour.log" --script $contact -- 1 6401 6 480 23 01 0
& $engine --headless --path godot --log-file "$audit/foot.log" --script $attack -- 0 7601 8 540 014 01 1
& $engine --headless --path godot --log-file "$audit/second-foot.log" --script $attack -- 0 8811 8 540 014 01 1
& $engine --headless --path godot --script (Resolve-Path 'work/mixed_command/freight_examples.gd').Path
```

### 复查城市长路线

[urban_walk.gd](urban_walk.gd) 复现莫斯科两条走不出去的路线。每次只对一个班调用正式的命令进度与移动逻辑，关闭接载、战斗与上级改令，检查每一步能否通过。第 168 秒记录从起点量得的直线距离，随后走到终点。它是长距离寻路诊断，不计入双方 AI 的战果。

```powershell
& $engine --headless --path godot --log-file "$audit/urban-walk.log" --script (Resolve-Path 'work/mixed_command/urban_walk.gd').Path
```

### 复现演示镜头

[freight_examples.gd](freight_examples.gd) 设置河湾货场的固定阵位和种子 237，关闭增援与自动空援。包括乘车、林带、起点较后的对照、卧倒和驻楼。这些演示单独列出，不参与地图开火率。每个模拟步为 0.2 秒。

[capture_actions.gd](capture_actions.gd) 走正式游戏渲染和战斗音效。下例用 Godot 的录像模式录制下车片段。录像需要可用的桌面图形环境。输出目录沿用上面的 `$audit`。

```powershell
$capture = (Resolve-Path 'work/mixed_command/capture_actions.gd').Path
& $engine --path godot --script $capture --resolution 1920x1200 --disable-vsync --rendering-method gl_compatibility --rendering-driver opengl3 --write-movie "$audit/deploy.avi" --fixed-fps 25 -- 'ride,0,0,0,237' 160 232 32 5 deploy 162 5 1 --movie --world3d
```

`--` 后依次为场景与参数、跳过步数、结束步（不含）、缩放、每步帧数、输出名、相机横纵偏移和截图间隔。每步 5 帧对应 1 倍速，1 帧对应 5 倍速。去掉 `--movie`、`--write-movie` 及其路径可按间隔输出截图。日志的 `FRAME START` 和 `END` 标出画面起点与有效帧数，剪辑时排除加载和退出帧。

| 场景 | 记录步 | 缩放 | 每步帧数 | 偏移 |
|---|---|---|---|---|
| `ride,0,0,0,237` | 0–159 | 3.05 | 1 | 118, 4 |
| `ride,0,0,0,237` | 160–231 | 32 | 5 | 162, 5 |
| `woods,0,0,0,237` | 0–225 | 24 | 1 | 80, -22 |
| `walk,350,25,0,237` | 0–61 | 32 | 5 | 10, 3 |
| `room,7093,0,0,237,0` | 0–303 | 19 | 1 | 13, -1 |
| 同一驻楼场景的远景 | 103–173 | 6.6 | 1 | 46, 5 |

## 其他接敌试验

以下各行的方案号 0 表示实时规则。`assault` 的对应参数是进攻倾向，1 表示均衡。每行在两个方向各跑八个种子。每次写入指定组合，保留同目录的其他组合，勿把额外场景混入标准批次。

```powershell
.\godot\tests\verify.ps1 -Tests infantry_actions,assault,combined,coordination,squad_car,terrain_vision,visibility_parity
node work/mixed_command/batch.cjs active_engaged 6201 8 01234 23 0 180
node work/mixed_command/batch.cjs holdout_engaged 7101 8 234 23 0 180
node work/mixed_command/batch.cjs near_engaged 6301 8 01 012 0 60 contact
node work/mixed_command/batch.cjs near_full_engaged 6301 8 0 012 0 600 contact
node work/mixed_command/batch.cjs cover_engaged 6401 8 234 012 0 480 contact
node work/mixed_command/batch.cjs wings_engaged 7601 8 01234567 012 1 180 assault
node work/mixed_command/batch.cjs end_engaged 7601 8 014 012 1 540 assault
node work/mixed_command/batch.cjs patrol_engaged 7601 8 4 2 1 1200 assault
$engine = if ($env:GODOT) { $env:GODOT } else { 'work/engine/Godot_v4.5.1-stable_win64_console.exe' }
$maps = 'plains,crossing,basin,west,lake,freight,four_lakes,moscow'
& $engine --headless --path godot --script (Resolve-Path 'work/mixed_command/freight_examples.gd').Path
$probe = (Resolve-Path 'work/mixed_command/live.gd').Path
$audit = [IO.Directory]::CreateDirectory([IO.Path]::GetFullPath('work/mixed_command/audits')).FullName
& $engine --headless --path godot --log-file "$audit/official_engaged.log" --script $probe -- $maps -1 4500
& $engine --headless --path godot --log-file "$audit/extra_engaged.log" --script $probe -- $maps 270101 4500
node work/mixed_command/compare.cjs --current
```

- [study.gd](study.gd) 测两组 12 单位编制单群推进，每组一个专职导弹班。第二批只换种子，复测林带、街区和重装阻击。
- [contact.gd](contact.gd) 测四辆已载人的 BMP 和固定重装守军。距离参数 0、1、2 对应 400、700、1,000 米。场景 0 至 4 对应继续推进、第 2 秒停止、横向林带、建筑、侧面林带。受击后停留班秒统计受损后 3 秒内的采样步，要求攻击者尚存且在班组标称最长直射距离外，步兵在车外和楼外、未移动也未卧倒。包括导弹班和已经开过火的班。每步 0.2 秒。
- [assault.gd](assault.gd) 测一辆坦克与三班普通步兵的一次推进。编成 0 徒步、1 乘三辆步战车、2 乘随班车。障碍场景含左右镜像和不同林带。开火班、命中班分别要求至少一次实际发射、命中。经过掩护后开火要求该班在首发前通过至少 8 米有掩护的地形。到过点统计班标，控点仍按群标。180、540、1,200 秒三批有重复阵位，不能当成独立战局相加。
- [live.gd](live.gd) 使用正常经济、两个 AI、地图默认种子及复测种子，各图观察至第 4,500 步或分出胜负。每个班号在出现时登记一次。普通班含步枪和机枪班，计入班内各种武器的实际发射。未开火全灭还要求最后人数为零，不把调离、返场或裁撤当作阵亡。新旧战况会改变后续购买，比较比例时应同时列出实际班数。
- [compare.cjs](compare.cjs) 检查组合完整性、方向和种子，输出 `outputs/SMOG-混编接敌/混编接敌现状.csv`。留空表示该试验未采集。开发机保留了接敌改动前的模拟副本和同条件原始观察，受控目录以 `_before` 结尾，两个地图日志以 `_old` 结尾。具备这套配对数据时，省略 `--current` 即可生成《混编接敌对照.csv》。仅有当前版本时不可用新数据冒充旧样本。

正式地图的停留指标只跟踪首次开火前、已在本班最长直射距离外被直接命中的普通班。每次满足条件的命中开启或刷新 15 步观察。交火、阵亡、进入建筑、再次乘车或射手阵亡后结束。移动、卧倒或射手进入射程时，连续时间清零。停留总时长按各班累计，同一班同一步只计一次。这个指标不能与受控场景的停留列相加。

全班未开火阵亡时，记录最后一名成员阵亡时的乘车状态和伤害类型。紧急脱离单列，乘车包含随班车。曾乘车取自逐步观察，最后一击取自游戏伤害结算。最终伤害来源无法解释全班此前的全部损失。两种分类分别加总，均须等于未开火全灭的普通班数。

## 历史试验

下列 5,248 次早期比较和裁撤账本记录在 `outputs/SMOG-混编指挥研究/index.html`。这些指令记录了当时的参数，按当时版本才能复原旧数字。用今天的战斗逻辑重跑会覆盖旧样本。已保留原始数据时，仅运行 `node work/mixed_command/report.cjs` 重建历史报告即可。

```powershell
node work/mixed_command/batch.cjs study 6201 8 01234 23 0123456789 180
node work/mixed_command/batch.cjs commands 6201 4 03 23 012345 30 input
node work/mixed_command/batch.cjs contacts 6301 8 01 012 012345 60 contact
node work/mixed_command/batch.cjs playback 6201 1 23 23 012345689 180 trace
node work/mixed_command/batch.cjs controls 6201 8 01234 23 012345 180 control
node work/mixed_command/batch.cjs holdout 7101 8 234 23 012345 180 control
node work/mixed_command/batch.cjs layers 6201 8 234 23 6789 180 control
node work/mixed_command/batch.cjs repeat 7101 8 234 23 6789 180 control
node work/mixed_command/batch.cjs adaptive 8101 8 234567 23 012 180 adaptive
node work/mixed_command/finance.cjs audits
node work/mixed_command/finance.cjs verify lake,716,2160,0.2,15 basin,717,2160,0.05,15 crossing,718,2160,0.05,15 four_lakes,719,2160,0.1,15
node work/mixed_command/report.cjs
```

每次运行会重写本次指定组合的 JSONL 和引擎日志，保留同目录下其他组合。另做试验请换输出名，避免混入已固定的样本。在 `outputs/SMOG-混编指挥研究/` 生成可离线打开的 `index.html`、六份逐局 CSV 和 `metrics.json`。报告生成前检查配对、镜像数量、观察对照、回放一致性、裁撤触发和账本。部分数字与报告文字互相校验。改动规则后若结果改变，请先检查差异并同步解读。

如只需复查街区，运行以下汇总。要对照原版与实验规则，比较相同地形、种子、方向和编制的数据。

```powershell
node work/mixed_command/read.cjs study layout,mode "n own cap foot veh visited drop far rifles rifleHits rescue silent" layout=blocks
```

## 实验口径

`batch.cjs` 依次接收输出名、起始种子、种子数、场景编号串、编制或距离编号串、方案编号串、持续秒数或暂停时刻、可选的模式。每个组合再交换双方方向。图上距离已换算为米，战斗每秒 5 步。

- **study** 有 1,600 次，每次 180 秒。场景依次为空地无敌、开阔阻击、林带、街区和重装甲阻击。编制编号 2、3 取自 `FormationPolicy.pack`。方案 0 至 9 依次为原版、全队随徒步班限速、延迟远距下车、延迟并让原车等候、延迟前检查载车威胁、威胁检查叠加隐蔽、按步兵状态缩短发现距离、中性观察对照、侦察单位与徒步观察者豁免缩距、再给同群步兵的攻击者一次索敌优先。观察规则对双方生效。第 7 组用实验路径重算原观察，160 个场景与原版逐项相同。
- **commands** 有 192 次。第 30 秒进入测试，继续测到第 180 秒。依次为继续 A、第 32 秒重发 A、S 停两秒再 Z、S 停两秒再 A、实验短停再 Z、实验短停再 A。短停只在风险判断通过时保留乘员。命令走正式玩家解码路径。
- **contacts** 有 576 次，每次 60 秒。四个已乘车班组接敌，场景为 A 继续或第 2 秒 S 停。距离编号 0 至 2 为 400、700、1,000 米。方案为原版、步兵隐蔽、观察者豁免、按有效射程补查掩护、补查与隐蔽叠加、仅受击后补查。
- **playback** 重跑 study 里的 72 次，每秒取一帧，不额外计入样本数。核对全部指标后，报告展示种子 6201 从左向右的一侧。为便于复盘，图中保留未发现敌军的真实位置，这些数据不参与索敌。
- **controls、holdout** 共 1,536 次。原来五类场景用种子 6201 至 6208，林带、街区和重装甲另用 7101 至 7108 复验。每次按单群顺序生成相同阵位和装备，划分编制后用玩家指令解码器画线，保留正式的编队、搭乘和群标占点。六种方式依次为单群、前后六格分两个混编群并多选画一条线、步车拆开多选画线、步车分别画同一条线、车组在目标前 160 米展开且步兵照常进点、两个混编群先后相隔 12 秒各画同一条线。每局均用 180 秒。前五类场景的 160 次单群与原始推进重复，报告逐项核对共有指标。
- **layers、repeat** 共 768 次。仍在同一个群内，只发一次命令，使用一面群旗。方案 6 将步兵与车辆按各自的序号铺满同一线段。方案 7 将前后各六格分别铺满整条线，后六格晚 12 秒开始走。方案 8 只延后第二批的出发时机，保持正式版的目标队形。方案 9 在方案 6 基础上关掉进攻方装甲车接兵，保留随班车。延后行军只延后路线，不阻止射击、观察、回避和伤亡。代码见 [internal.gd](internal.gd)，未改动正式战斗的部署算法。这四种原型只在林带、街区和重装甲组运行。与前六种分组方式共同写入 `grouping.csv`。
- **adaptive** 共 576 次。用 8101 至 8108 的新种子，测试林带、街区、开阔重装甲、街区重装甲、林带重装甲和开阔轻守军六种场景。三组都在原地正常观察和交火 3 步（0.6 秒）后下达一次推进命令。第 0 组用原队形，第 1 组根据已知地形和当时可见的敌军一次选定原队形、步车分列或分批，第 2 组另叠加步兵隐蔽。选型见 [internal.gd](internal.gd) 的 `choose`，不读取场景编号。结果写入 `adaptive.csv`。
- **audits、verify** 共 16 场 15 分钟正式地图 AI 对局。每张图分别启用和停用自动裁撤，保留相同满编权重。参数为地图、种子、开局资金、收入倍率、分钟数。四张默认图见 [finance.cjs](finance.cjs)。每秒按账户记录待补缺口，两个阵营独立结算。时间上限会改变战局升级节奏，延长时限另开局不能作为一场短局的续跑。

## 怎样读数据

- `own` 为结束时占点，`capture` 为首次占领秒数，未成功时为 -1。汇总的 `cap` 仅取成功样本的中位数。`visited` 为至少一次以非乘车状态进入目标区的步兵班数，仍按群标判定正式占点。
- `alive / allies` 用人员数计算存活比例。`veh` 是按原价加权的战车残余生命比例。`rifles` 统计开过火的非导弹步兵班数，包含机枪班。`rifle_hits` 要求至少命中一次。`at_teams` 单列开过火的导弹班。`rescues` 是载车被毁后的紧急脱离次数。
- `first_hit_count` 只计乘车后首次在户外下车状态遭到直接命中的班。`not_moving` 记录该步未移动，包含卧倒。`outside_range` 使用全班最长直射距离，不保证武器当时能开火或能穿甲。命中后的观察窗持续 5 秒，死亡、位移满 2 米、进楼、登车或射击都会结束观察。活着且没有上述响应的班记入 `no_response`。临近终局观察不足 5 秒的不计为没有响应。
- `drops` 为下车时到目标中心的距离，以米计。`far / time_on_foot` 为徒步班比群标距目标多出 200 米以上的班秒占比。`dropped` 记录停下第一步车上班数的净减少，`car10` 和 `car20` 是恢复命令后 10、20 秒车上班数。
- 拆群表中 `orders` 计玩家发出的推进指令，未计创建和选群次数。`rode` 和 `cars` 分别统计至少搭过一次装甲车和随班车的班数，可能重叠。`last` 统计第 180 秒仍在点内的徒步班数。`solo` 是群标在点内、没有徒步班在点内的秒数，含先行占点和步兵退出后的时间。
- 财政表中 `tick`、`limit`、`grace`、`done` 和 `next_buy` 使用战斗步。`done`、`next_buy` 从下达裁撤起算，-1 表示终局前未观察到。`estimate` 是当时预估，`credit` 只计实际返场款。`mean_gap` 是待补费用减去余额与 30 秒预计收入后，负数置零再按时间求均值。

## 单独验证裁撤

```powershell
$engine = if ($env:GODOT) { $env:GODOT } else { 'work/engine/Godot_v4.5.1-stable_win64_console.exe' }
& $engine --headless --path godot --script res://tests/demobilization.gd
& $engine --headless --path godot --script res://tests/demobilization_gates.gd
& $engine --headless --path godot --script res://tests/demobilization_lan.gd
& $engine --headless --path godot --script res://tests/combined.gd
& $engine --headless --resolution 1440x900 --path godot --script res://tests/demobilization_ui.gd -- --world3d
& $engine --headless --resolution 1440x900 --path godot --script res://tests/field_orders.gd -- --world3d
& $engine --windowed --resolution 1440x900 --path godot --script res://tests/demobilization_ui.gd -- --world3d --shots
```

依次覆盖资金和撤回状态、全部地图入口、本机 TCP 联机、混编驻楼、裁撤界面和双群实战。联机测试只绑定本机回环地址，使用临时端口。最后一项为可选的渲染检查，需要图形环境，会打开窗口并把截图写入 `outputs/SMOG-Demobilization/`。

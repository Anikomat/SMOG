# 混编接敌对照

[玩家操作与试验结果](../../docs/53-混编指挥与战斗群裁撤.md) · [当前交接](../../docs/00-SMOG设计与交接.md)

只复现训练权重时，安装 Python 和 NumPy 即可。重新采样或跑实战时，使用导入过资源的 Godot 4.5.1 工程和 Node.js 24。可以通过环境变量 `GODOT` 指定引擎。所有命令都从仓库根目录运行。

## 训练混编指挥

### 不启动游戏，复现两套权重

[第一批](initial.jsonl.gz)有 524 组配对练习，[接敌批次](contact.jsonl.gz)补充 158 组。用它们学习是否续行、是否驻楼和入口偏好。[整局采样](field.jsonl.gz)来自八图各六个独立开局，训练混编群在哪个入口出发、往哪个目标推进，以及是否使用眼前的射击窗口。压缩数据只含模拟决策、结算结果和用于分组的对局信息。下面的命令只运行数值拟合和离线测试。

```powershell
$work = 'work/mixed_command'
$dest = "$work/audits/refit"
python "$work/fit.py" "$work/initial.jsonl.gz" $dest --contacts "$work/contact.jsonl.gz"
if ($LASTEXITCODE) { throw 'Pair fit failed' }
python "$work/field_test.py"
if ($LASTEXITCODE) { throw 'Field estimator failed' }
python "$work/field_fit.py" $dest "$work/field.jsonl.gz"
if ($LASTEXITCODE) { throw 'Field fit failed' }
foreach ($name in 'infantry_policy.json','infantry_field.json') {
    $actual = (Get-FileHash "$dest/$name").Hash
    $expected = (Get-FileHash "godot/assets/$name").Hash
    if ($actual -ne $expected) { throw "Different weights in $name" }
}
node "$work/runner_test.cjs"
```

日志里的估计增益只用于评估局部选择。整局的开火、命中、存活和改派要用下面的正式地图对照。

### 需要新对局时再采样

[串行脚本](serial.ps1)每次只启动一个游戏进程，同一进程依次收集各图，使用一个逻辑核心和最低进程优先级。脚本与历史试验共用排他锁，重复启动会报错。命令等待这一批结束。正常取消会同时结束当前采样。启动器每 5 秒更新一次本批的临时文件。若启动器被强行关闭，采样循环发现文件消失或连续 30 秒未更新，就停止本批并返回失败。用新目录保存日志。第一批在四湖平原第 5 轮结束后停止，完整保留了此前的每组记录。接敌批次独立采样，使用另一段种子。

```powershell
$run = 'work/mixed_command/audits/learn-01'
.\work\mixed_command\serial.ps1 -Mode learn -Output $run -Rounds 32 -First 7459011 -MaxGroups 524
.\work\mixed_command\serial.ps1 -Mode learn -Output "$run/contact" -Rounds 16 -First 7491299 -Contact
python work/mixed_command/fit.py "$run/train.jsonl" "$run/candidate" --contacts "$run/contact/train.jsonl"
```

- [训练场](learn.gd)沿用大图训练的正式地图、布兵、交火和占点逻辑。一个样本内固定地图、初始兵力、阵营、随机数与接触时机。让同一混编群分别保留原任务或接受改派，允许或放弃沿途观察哨。两条记录首次决策时必须来自同一战斗群且特征一致。没有发生相应决策的对局不成对。入口样本比较同一开局的三处入口。每轮换边，莫斯科和四湖平原各取四分之一轮数。第二批只训练续行和驻楼，前 20 步由正常的发现和武器系统建立接触，随后开放 AI 复查。两批之间没有更换策略。
- [拟合](fit.py)对成对结果做带正则的逻辑回归。比较首次开火、命中、楼内开火、存活、未射击全灭、抵达和控制，以及反复改派。一班连射不增加开火班数。入口单独按离开入口、存活、接近据点和命中评分。三处入口生成的三个比较平分权重。每八轮留出第 4、7 轮，不参与求解。报告的局部增益分别对比同一组合法动作的均值和训练集上得分最高的固定选项。固定选项只用于复核，未参与拟合。
- [后续开火估计](values.py)只用于短对局结束时给活着且未开火的班估算再走 90 秒的潜在收益。它从同一局前 15 分钟的快照和后续记录训练，270101 整组用于校验。已冻结的[参数](continuation.json)随训练脚本提供，重跑不依赖历史原始日志。若需用其他样本重新拟合，运行 `python work/mixed_command/values.py 目标文件.json 对局1.log 对局2.log`，并在训练命令加 `-Values 目标文件.json`。每份日志应有中途快照和终局数据。
- 训练产物 `candidate/infantry_policy.json` 和 `candidate/evaluation.json` 只写入试验目录。实战由[混编策略](../../godot/sim/infantry_policy.gd)加载[发布权重](../../godot/assets/infantry_policy.json)。模型只看到当前命令、本方状态、公开地形与已报告接触。玩家改令、警报、撤退、建筑预约、弹药和射界由游戏规则处理。无效权重整组放弃。复测新的权重时，先在独立工程副本中替换上述发布权重，使用 `-Project` 指定该工程。运行 `trained.gd` 时如果没有读到权重，复测直接报错。

```powershell
.\work\mixed_command\serial.ps1 -Mode review -Output "$run/check" -Maps 'freight,moscow' -Seeds '-1,270101'
```

`review.log` 每局会写一行 `CALLS`，依次记录实际询问是否保留任务的次数、保留次数、评分的房屋候选数、通过评分的候选数和入口评分次数。候选数和最终进楼班数分别统计。`-Mode observe` 使用普通观察器，可用于载入旧版逻辑的独立副本。用 `-Project` 指向对应工程。

### 自对战训练

[采样脚本](field_learn.gd)使用实际经济、战斗群编成、补给、飞机、支援和胜负判定。使用独立的随机数发生器在合法选择中采样，游戏本身的随机流保持独立。模型拿不到地图编号、种子、未来射击和未报告敌军的位置。训练保留每个候选的输入、原始分数、被选概率、实际选择和随后观察到的班组战果。只使用第一步的发布权重，旧的整局修正值不会参与新一轮采样。

```powershell
.\work\mixed_command\serial.ps1 -Mode field -Output "$run/field" -FieldStart 1 -Rounds 6
python work/mixed_command/field_fit.py "$run/candidate" "$run/field/field.jsonl"
```

每轮八场，每场上限 4,500 步。省略 `-Rounds` 时只采一轮。分批采样可用 `-FieldStart` 指定起始轮，合计覆盖 1 至 6 轮，按先后顺序把所有 JSONL 传给拟合脚本。训练前五轮，最后一轮只评估。后续整局对照另用独立种子。

- [拟合脚本](field_fit.py)按整轮交叉预测各局面的一般收益，扣除此项后计算动作的相对收益。采样时有 20% 概率在候选中均匀选取，其余情况按原分数的 softmax 分布抽取。用两种分布的概率比校正探索带来的偏差，再用带正则化的自然策略梯度更新三组权重。相对原首选的分差修正最多 2 分。局面评分只用于训练。
- 看首次射击、首次射击早晚、命中、楼内开火与命中、存活、接近、进点和净得分，扣掉没有开火的损失与改派。进楼或下车本身不加分。入口、目标、射位的观察期分别为 480、380、90 个战局秒，每秒结算一次，最多多看 4 步。剩余时间不足 170、170、43 秒的决策不进入拟合。
- **入口以实付款为准。** 选完入口后，编成模型有时会决定继续攒钱。只有实际付款新建的战斗群进入入口样本。`purchases` 按战斗步、阵营、入口序号、群号、实付款记录。拟合前逐笔核对，一笔交易最多对应一条入口观察。`unpaid` 为被排除的未成交提案数。只观察本阵营该群从下单起到观察结束前 100 秒入场的普通班，包括其间补员。提前阵亡也照常统计。离开入口中心 160 米后才首次开火有额外收益，未离开就全灭且未开火有额外损失。
- **任务按当次提案计。** 首选仍要通过续行判断。另用 `adopted` 记录该步结束时目标和命令编号是否一致。若原任务优先，仍保留提案及其后果，避免只挑事后被采纳的提案。观察讨论任务时仍在场的班和随后 120 秒内到达的本群步兵。射位仅看作出选择的那一班。
- 游戏只加载[整局权重](../../godot/assets/infantry_field.json)，由[评分逻辑](../../godot/sim/field_policy.gd)对现有候选排序。只读当前情报，遇到权重缺失或损坏就保留原决策。玩家命令、危险警报、能否开火和能否入楼仍由模拟规则判定。
- `FIELD_CALLS` 按入口、目标和射位分别列出发生比较的次数与改变首选的次数。任务被保留、搭车条件变化等情况可能让新的首选没有实际执行。效果用最终的订单和射击事件核对。

### 批次核对

```powershell
node work/mixed_command/split.cjs "$run/check/review.log" "$run/parts" '-1,270101' 'freight,moscow'
node work/mixed_command/review.cjs "$run/check/两图" '--maps=freight,moscow' "$run/parts/default.log" "$run/parts/270101.log"
```

[分拆工具](split.cjs)逐条检查完整战局和半场记录，按种子输出独立日志。省略最后两个参数时，预期有八张正式地图和两组原始种子。传入部分地图时，后续 `review.cjs` 与 `follow.cjs` 都需要在输出目录后写明 `--maps=地图1,地图2`。若复盘只使用额外种子，给 `follow.cjs` 追加 `--seeds=270102,270103,270104`，四组日志都按这一顺序提供。

## 如何重跑步兵交火复盘

从项目根目录执行。一个进程连续跑完八图两种开局。在第 4,500 步记快照，继续同一场战斗到第 9,000 步，分别对应 15 和 30 分钟。已经分出胜负的对局提前停止。最后据点被毁后进入死斗，30 分钟的记录仍按同一时刻截取。

```powershell
$audit = 'work/mixed_command/audits'
$out = 'outputs/SMOG-步兵复测'
.\work\mixed_command\serial.ps1 -Mode review -Output "$audit/matches"
node work/mixed_command/split.cjs "$audit/matches/review.log" "$audit/parts"
if ($LASTEXITCODE) { throw 'Invalid log' }
$main = "$audit/parts/default.log"
$extra = "$audit/parts/270101.log"
node work/mixed_command/review.cjs "$out/前15分钟" "$main#4500" "$extra#4500" --follow $main $extra
if ($LASTEXITCODE) { throw 'Cannot match the two observations' }
node work/mixed_command/review.cjs "$out/前30分钟" $main $extra
if ($LASTEXITCODE) { throw 'Cannot read the final records' }
```

文件名后的 `#4500` 选择第 4,500 步的快照。缺少快照且对局仍在继续时，脚本会报错。

[participation.gd](participation.gd) 在 [live.gd](live.gd) 的战斗记录器上增加逐班观察。只在事后用真实阵位测量接近程度。可用武器、射程差和班中心射界只使用当时已报告的目标。抽样间隔为一个战局秒，时间短于这个间隔的机会可能遗漏。实际发射与命中直接取自火控事件。每个普通班号只计一次，含步枪班、机枪班和它们的反坦克武器。单独发射肩扛防空弹另记一列。

[review.cjs](review.cjs) 校验地图、种子、班号、开火、命中、幸存及阵亡数，再写出战局汇总与仍在场未开火的逐班 CSV。指定 `--follow` 可以给前 15 分钟的明细追加后半程去向、再等多少秒首发、未开火全灭的最后伤害。脚本核对同一战局的班号、出生时刻、阵营、编成、战斗群和首次开火时刻，不能把两个版本按班号硬配对。只复测当前版本即可生成当前数据。复测上一个发行版时，保留相同观察器，在独立的工作目录载入旧版的游戏逻辑和资源。不要拿旧版的编号去追踪新版的班。

`改派与驻楼.csv` 按班统计。一次战斗群换令同时影响五个普通班时记五班次。只比较连续的 AI 推进或穿插任务，换据点、主攻与外围互换、外围位置移动超过 150 米各算改派，同一次换令最多算一次。前后发令相隔不超过 30 秒另记一列。换据点后 60 秒内换回原据点记一次折返。末点变化超过 150 米是原有的独立指标，包含单独列出的死斗追击。楼内开火、命中直接读取实际射击事件。较早的日志缺少指挥数据时，报告仍可生成，缺失项留空。

### 按动作和后续结果筛选

手头同时有两版的原始日志时，运行下列命令生成可离线打开的交互页。参数顺序是改动前 15 分钟、改动前 30 分钟、发布版 15 分钟、发布版 30 分钟，每组依次为地图默认种子和 270101。每份日志须包含全部八张地图。下例假设已把上一版两种种子的日志另存为 `old-default.log` 和 `old-270101.log`，新版沿用上面的两个文件。逐班战局日志不进仓库。

```powershell
$oldMain = "$audit/old-default.log"
$oldExtra = "$audit/old-270101.log"
node work/mixed_command/follow.cjs $out `
    "$oldMain#4500" "$oldExtra#4500" $oldMain $oldExtra `
    "$main#4500" "$extra#4500" $main $extra
```

如需加入额外种子，每组按相同顺序在前两个日志后追加整套八图日志。每个新增文件只能包含一种种子。打开 `步兵交火复盘.html`，先选观察时长和地图。可以单独筛选原有两组或追加开局。点击柱形图按动作或接敌阶段筛选。前 15 分钟的逐班记录可以按后续开火、命中、全灭或仍在场继续筛选。点击列头可排序。`两版逐局对照.csv` 每行是相同地图和开局的一次成对观察，列出两版实际持续秒数、分母、命中、改派、折返和楼内射击，可以检查某张图的两局是否同向变化。若一版更早决胜，展开「同一开局在相同时刻比较」。逐局用两版中较短的时长，按首次入场和首次开火时间重算。合计开火率按班数加权，平均变化给每个开局相同的权重。末次状态和总命中没有逐次时间戳，仍按各自实际观察时间报告。

“进楼后有多少班开过火”按班分为四类。只看楼内记录，按命中、发射、有过射界和未采到射界的顺序归类。楼内射界按班中心每秒检查，短时间的射界可能只留下射击事件。临时驻楼属于总数中的一部分。逐班记录的“进楼经历”可以筛出当前还没有对地开火、曾临时驻楼、在楼内有过射界或曾前往但没能进去的班。“楼内射界采样数”按采样次数统计。

“从入场到接敌”分开统计入场到首次射程内报告、入场到首发、报告后首发三段时间。三列的样本不同。班中心采样间隔一秒，实际开火可能早于首次采样。逐局对照表同时提供得分、全灭班数、开过火或命中过且尚有成员存活的班数。活着撤离的班也算有成员存活。进楼但未采到射程内报告的班单列，不据此推断它完全没有见到敌人。

展开入场时间对照，选择入场后 5 或 10 分钟。只纳入入场时距本次观察结束至少还有所选时长的班。即使随后阵亡或离场也保留在分母中。每分钟累计统计这批班的首次射击，避免用同一个开局时钟评价刚到入口的班和已经推进十分钟的班。

### 固定起点和编成

下面三组测试分别复现 16 场搭车混编、24 场对重装、两批各 48 场坦克伴随徒步班推进。最后一组关闭随班车，保留一辆坦克。两种方向都要跑，不能把正反方向当作两个新种子。各组编成、守军和距离不同，结果分别统计。

```powershell
$engine = if ($env:GODOT) { $env:GODOT } else { 'work/engine/Godot_v4.5.1-stable_win64_console.exe' }
$audit = [IO.Directory]::CreateDirectory([IO.Path]::GetFullPath('work/mixed_command/audits')).FullName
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

[AI 临时观察哨](ai_window.gd)使用河湾货场的一处实际建筑。固定乘车起点、编制和第 118 步之后抵达的敌军，AI 自己定任务并选择下车地点。运行 `& $engine --headless --path godot --script (Resolve-Path work/mixed_command/ai_window.gd)`。检查下车、预先入楼、见敌后命中、离楼续进和整段目标不变。这个单独场景没有并入正常经济对局。

[freight_examples.gd](freight_examples.gd) 设置河湾货场的固定阵位和种子 237，关闭增援与自动空援。包括乘车、林带、起点较后的对照、卧倒和驻楼。这些演示单独列出，不参与地图开火率。每个模拟步为 0.2 秒。

[capture_actions.gd](capture_actions.gd) 用正式渲染和战斗音效录制固定镜头。`watch` 用 AI 在货场的 62 秒行动，`ride` 用指定的乘车推进。录像使用独立图形环境，和上面的无画面训练、复测分开。输出目录沿用上面的 `$audit`。

```powershell
$capture = (Resolve-Path 'work/mixed_command/capture_actions.gd').Path
& $engine --path godot --script $capture --resolution 1920x1200 --disable-vsync --rendering-method gl_compatibility --rendering-driver opengl3 --write-movie "$audit/watch.avi" --fixed-fps 25 -- 'watch,0,0,0,237' 0 310 22 2 watch 16 8 1 --movie --world3d
& $engine --path godot --script $capture --resolution 1920x1200 --disable-vsync --rendering-method gl_compatibility --rendering-driver opengl3 --write-movie "$audit/deploy.avi" --fixed-fps 25 -- 'ride,0,0,0,237' 160 232 32 5 deploy 162 5 1 --movie --world3d
```

`--` 后依次为场景与参数、跳过步数、结束步（不含）、缩放、每步帧数、输出名、相机横纵偏移和截图间隔。每步 5 帧对应 1 倍速，1 帧对应 5 倍速。去掉 `--movie`、`--write-movie` 及其路径可按间隔输出截图。日志的 `FRAME START` 和 `END` 标出画面起点与有效帧数，剪辑时排除加载和退出帧。

| 场景 | 记录步 | 缩放 | 每步帧数 | 偏移 |
|---|---|---|---|---|
| `watch,0,0,0,237` | 0–309 | 22 | 2 | 16, 8 |
| `ride,0,0,0,237` | 0–159 | 3.05 | 1 | 118, 4 |
| `ride,0,0,0,237` | 160–231 | 32 | 5 | 162, 5 |
| `woods,0,0,0,237` | 0–225 | 24 | 1 | 80, -22 |
| `walk,350,25,0,237` | 0–61 | 32 | 5 | 10, 3 |
| `room,7093,0,0,237,0` | 0–303 | 19 | 1 | 13, -1 |
| 同一驻楼场景的远景 | 103–173 | 6.6 | 1 | 46, 5 |

## 其他接敌试验

[接敌批次](batch.cjs)和[财政对照](finance.cjs)使用同一套[串行收集器](collection.cjs)。一条命令只启动一次游戏，依次处理地图、编成和方向。取消会结束当前进程。日志统一写到该批的 `collection.log`，只有所有任务的记录数核对通过后才写出各组合的 JSONL。推荐分配独立的输出目录。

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
- [compare.cjs](compare.cjs) 检查组合完整性、方向和种子，输出 `outputs/SMOG-混编接敌/混编接敌现状.csv`。留空表示该试验未采集。旧实验的受控目录以 `_before` 结尾，两组地图日志以 `_old` 结尾。具备这套配对数据时，省略 `--current` 即可生成《混编接敌对照.csv》。仅有当前版本时不可用新数据冒充旧样本。

正式地图的停留指标只跟踪首次开火前、已在本班最长直射距离外被直接命中的普通班。每次满足条件的命中开启或刷新 15 步观察。交火、阵亡、进入建筑、再次乘车或射手阵亡后结束。移动、卧倒或射手进入射程时，连续时间清零。停留总时长按各班累计，同一班同一步只计一次。这个指标不能与受控场景的停留列相加。

另有几个诊断列保留在原始日志中。 `first_exit` 为班中心首次离开入口中心 160 米的战斗步，未离开为 -1。每秒记录一次首次开火前的外围支援时间 `reserve_sec`。已有适用报告、还差不超过 500 米，但从班中心直达当前末点的连线仍够不到这类目标的时间，记入 `outside_sec`。其中处于外围支援、已驻楼的时间分别计入 `reserve_outside` 和 `post_outside`，两者可能重叠。排除集结、撤回和死斗。直线只用于衡量命令方向，没有计算障碍和敌人后续移动，不能据此断定一定能开火。旧日志缺列时不补零。

全班未开火阵亡时，记录最后一名成员阵亡时的乘车状态和伤害类型。紧急脱离单列，乘车包含随班车。曾乘车取自逐步观察，最后一击取自游戏伤害结算。最终伤害来源无法解释全班此前的全部损失。两种分类分别加总，均须等于未开火全灭的普通班数。

### 早期原型

旧版的拆群、固定延后和替代指挥方案已退出当前训练。复查早期 5,248 次对照或裁撤账本时，请使用[当时的版本及命令](https://github.com/Anikomat/SMOG/blob/a92cadf4319d60f0336e72853657e5057304eb64/work/mixed_command/README.md)。新采样使用单独目录。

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

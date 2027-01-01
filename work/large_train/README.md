# SMOG 大图联合训练

本次筛选结果见[行军、街道尺度与大战场复训](../../docs/51-行军尺度与大战场复训.md)。下方较早的六轮联合训练单列保存。

## 占点协同、范围伤害与整场对照

这些入口从仓库根目录运行，使用本地 Godot 4.5.1、原生模拟库和带 NumPy 的 Python。训练只向指定目录写入候选和实验记录。运行期间固定模拟代码、地图、DLL 和模型。不要把同名输出目录用于不同实验。

```powershell
$out = "work/astra_cpu/retrain"
python work/large_train/objectives.py --out "$out/flags" --workers 6 --sizes 5 8 12 --steps 275 --epochs 8 --scenes 4 --seed 342044 --train-start 411035 --dev-start 690391 --test-start 1351174
python work/large_train/objectives.py --out "$out/check" --workers 3 --sizes 5 8 12 --steps 320 --tests 6 --test-start 1546822 --verify "$out/flags/candidate.json"
python work/large_train/objectives.py --out "$out/release" --workers 2 --sizes 5 8 12 --steps 320 --tests 6 --test-start 1654842 --verify godot/assets/objective_policy.json
python work/large_train/objectives.py --out "$out/mass" --workers 2 --groups 20 --steps 320 --tests 6 --test-start 1724842 --maps moscow four_lakes --verify godot/assets/objective_policy.json
python work/large_train/campaign.py --out "$out/joint" --workers 7 --rounds 24 --pairs 12 --dev 48 --test 96 --ticks 280 --seed 83
python work/large_train/field_match.py --out "$out/matches" --ticks 18000 --workers 3 --modes prior current blue red
python work/large_train/field_match.py --out "$out/allies" --ticks 18000 --workers 2 --maps moscow four_lakes --modes allies
```

- [目标专项](objectives.py)使用八张现有地图，保留一处中立目标作为各图测试起点。训练、选模和测试按种子隔离。每次比较共用开局、阵营和技能时间，核打击与己方战备状态可以不一致。所有候选都执行完整移动、射击、占领和伤亡结算。目标专项关闭采购，在预置战斗群间分配目标。`test_weights` 依次为关闭协同、基础参数、选中参数。最后两者相同时只跑一份。查看 `test.cases` 时，`converted` 是各场目标中曾夺得的比例，`survival` 是按初始采购价加权的剩余生命比例。区间按地图配对重采样。
- [训练计分](../../godot/tests/frontage_score.gd)与行动决策分离。每秒按可见守军、争夺状态和健康兵力估计需求。进入占领圈、进入打击带、遭遇炮火分别计时，连续停留超过 3 秒才开始扣分，随后 4 秒逐步提高扣分。单牌、合理增援、残编互补和通过其他目标的移动纵队可免罚。核威胁提高共同暴露成本，公开炮击标记也能在据点外产生惩罚。训练用实际参战兵牌秒归一化，死斗期间停止累计。`excess_seconds` 是未经宽限的超额兵力时间，`lingering_seconds` 只统计过了宽限且超出整数需求的部分。两者都保留，方便区分交接和长时间聚集。
- [两张 10 公里地图的联合训练](campaign.py)同时扰动 18 个策略模块的 8,967 个参数。每一对从相同地图、相同随机种子、相同一方出发，双方分层轮换。共 6 类场景，包括旧版指挥路径、常规交战、炮击、突发核预警和 400 单位双方打击。敌方执行预置战术，学习方能继续购买。该演习适合筛选模型。整场胜负另用下方入口衡量。设置环境变量 `SMOG_LARGE_PROJECT` 可指定冻结副本。可在参数和文件指纹相同的条件下用 `--resume` 续训。
- [实际开局](field_match.py)从空编制开始，双方 AI 自主采购和施放技能，无定时打击。默认种子来自地图，参数 `--seeds` 能指定多个复验种子。`prior` 和 `current` 控制双方的目标协同开关，保持传入项目中的网络不变。要对照旧网络，需另建保留旧权重的完整工程副本并传 `--project`。`blue` 和 `red` 仅让一方开启协同，在 `swaps` 中合并同图同种子的换边结果。`allies` 开启四账户。未决场保留 `winner=-1`。首次夺取只计原本不属于己方的可得分目标，控制时间分母排除已失效目标与死斗。核打击和远程炮击按各自结算期间从存活变为摧毁的单位统计，`casualties` 另计人员损失。

联合训练读取工程中生效的 `assets/objective_policy.json`。若要在新训练中更换参数，先在隔离副本复验候选，再使用该副本训练。各专项通过独立验证后才替换对应模块，联合候选未通过时保留已有组合。小型回归可用 `./godot/tests/verify.ps1 -Tests frontage,allocation,screen_routes,lan_views,lan_allies`。

## 空军与支援专项入口

`air_support.py` 默认只评估。每组在同图、同种子上交换两边的策略，取两次己方分数减对手分数的均值。两局分别使用独立的原生 Godot 副本和用户数据目录。默认模型从当前主项目读取，输出只写入训练目录。示例在本目录运行。

```powershell
python air_support.py --scenario support --map moscow --seed 440 --ticks 85 --pairs 1
python air_support.py --scenario air --ticks 210 --pairs 2
python air_support.py --scenario patrol --ticks 175 --seed 810432 --rounds 32 --pairs 24
python air_support.py --scenario intermittent --ticks 160 --seed 810528 --rounds 24 --pairs 16
python air_support.py --scenario full --ticks 300 --pairs 1
```

| 场景 | 初始条件 | 适用范围 |
|---|---|---|
| `air` | 预置地面接敌部队和制空、拦截、近援机组，正常支援解锁 | 快速检查空战、近援任务选择，初始牵制与返航 |
| `patrol` | 在空中演练基础上，每两个种子交替为双方增加第二支战斗机编队 | 检查任务分工，按制空和拦截输入的相反方向探查任务选择 |
| `intermittent` | 开局只留一架直升机，交替哪一方先出动，另一方延后 37、53、69 或 85 步响应 | 检查空情间歇时的任务选择，扣除拦截计数奖励 |
| `support` | 预置据点部队和双方观察单位，免开局炮击等待，DEFCON 设为 `1 + seed % 4` | 短时查看支援选点评分，连续四个种子覆盖四档解锁状态。仍须通过游戏实际侦察和友伤检查 |
| `full` | 空场，由双方正常托管采购、出发、侦察、支援 | 回归正式节奏。300 步只有一分钟，要核查后期与死斗需放宽步数、超时并检查 `winner`、`defcon` 与 `metrics` |

- `--candidate 文件.json` 接受联合模型、专项候选或独立的 `air_policy.json` 和 `support_policy.json`，仅读取对应的 `weights`。两侧的地面战术和经济使用同一版本。空军为 21 输入、8 隐层、1 输出的 185 个参数，支援为友伤风险和集中度的 2 个参数。地毯轰炸需要指定落点，现有空军 AI 不自动执行。
- 三个空中演练场景默认只更新空中任务参数，其他场景默认分轮更新两类参数。战斗机的实际指派未变时跳过空军更新。空军与支援均使用扣除拦截次数奖励的净分差，防止相同飞行轨迹仅因任务名称不同获得训练收益。每次运行写出 `baseline.json` 和 `guard.json`，记录基线、两图对局、训练和复测种子、调用覆盖、实际任务和落点变化以及复测分差。可用 `SMOG_LARGE_PROJECT` 指向独立的 Godot 模拟快照。
- 本轮冻结实验的完整脚本、开发集选模和独立复测见[专项实验报告](../astra_cpu/scale/training/air/README.md)。上面的命令用于当前入口，冻结实验的扰动步长和选模流程见该报告中的脚本。
- 只有显式传入正数 `--rounds` 才执行同种子正负扰动，`--head air`、`--head support` 或 `--head both` 分别控制训练范围。双项训练分轮扰动空军和支援，防止空战收益误调支援选点。支援演练加入接近友军的观察车，`exposed` 记录存在友军风险的合法候选次数。两局的时间、种类和坐标均相同时跳过支援更新。整组没有友军风险的候选时冻结风险系数。训练后的 `--pairs` 使用偏移 1000000 的留出种子。省略 `--map` 时按轮次交替两张地图，并在下一组四个种子交换地图顺序。未显式指定 `--output` 时，每次运行新建 `pools/air_run_进程号`。不会自动发布权重。
- 记录包含双方 `score`、`metrics`、`hits`、`risk`。计入据点分差、空中任务收益、真实补机价、初始演练部队损失、友伤和胜负，另扣 `30 × penalty`。每五步采一次阵线风险。支援演练每四个种子轮换同点双群和分散部署。技能计数按炮击、加急、暴雪、核打击排列。调用次数反映任务评分或通过安全筛选的候选点次数，不代表发射、命中或独立样本数。
- 主游戏读取 `godot/assets/support_policy.json`。采用 `support-1` 格式，两项系数分别限于 1.2–3.5 和 0.4–0.99。文件缺失、格式错误或越界时回退到 2 和 0.9。专项输出 `candidate.json`、`air_policy.json` 和 `support_policy.json`，兼容联合训练的 `support.weights` 字段。新权重不会绕过合法据点、友军安全或冷却判定。
- `worker.play_air(d, map_id, seed, ticks, scenario, blue, red)` 可直接调用，返回上述单局明细。每个并发执行者应独占一个 `worker.prepare(name)` 的副本。异常退出、脚本报错、缺失或过时结果、地图种子等身份不一致都中止评估。联合训练的 `worker.play` 也保留原有标量评分接口，原生索敌、驾驶、意图推理经过计数。新结果标记 `count_version=2`，兼容旧报告对指挥计数重复项的处理。

下文记录此前联合训练的历史实验。当前引擎已更换部分移动、战斗和观测路径，复跑时应保存独立输出并重新记录基线。

使用四湖平原与莫斯科两张完整的 10 × 10 公里地图。以游戏第 163 轮组合模型、当前独立策略和新版战损规则为起点。训练只修改隔离项目。比对后保留游戏默认权重。

## 配对结果

每一列使用相同地图、阵营、初始部署和随机种子。每行给出候选综合得分高于基线的组数与平均分差。

| 候选 | 双方各 2 群，12 组 | 双方各 6 群，8 组 | 合计 20 组 | 四湖平原平均分差 | 莫斯科平均分差 |
|---|---|---|---|---:|---:|
| [六轮联合训练](joint/candidate5.json) | 9 组，+14.80 | 3 组，−6.23 | 12 组，+6.39 | +19.11 | −6.33 |
| [再加三轮大兵力训练](joint/combined.json) | 6 组，−4.03 | 4 组，−1.60 | 10 组，−3.05 | +11.52 | −17.63 |

两份候选的合计平均分差经种子配对重采样 20,000 次得到的 95% 区间分别为 [−6.93, 21.24] 与 [−17.04, 9.84]。大兵力场景中，基线、六轮版、追加版的己方平均战损折价分别为 1794.73、1893.84、1823.70。结果不足以支持替换默认模型。完整数据见 [results.json](results.json)。

## 覆盖和局限

- 6 轮，每轮 3 对同种子正负扰动，共 36 局，每局 42 秒。首轮、第三轮、第五轮各有一对启用旧指挥与旧编制入口。再训练 3 轮，每轮 2 对，共 12 局，每局 34 秒，增设受训方直升机预备队。两图各 24 局。采用 Godot 无头原生模拟，每秒 5 步。
- 联合搜索 8,967 个参数，涉及任务指挥、旧指挥、出兵、旧编制搭配、现用编制、经济、空军、班组、战术姿态、推进路线、班组意图、射击阵地、移动射击、火力分配、地面行进、群级倾向与间距、直升机轮换、支援选点。支援只调整原评分中的友军风险和落点集中度两个系数。两个值在训练副本的 support_target.gd 中生效。游戏的禁射规则、支援解锁、地面补给、装甲掩体和自动驻楼规则保持原样。试验开关下的历史选址模型未启用。
- [训练场](arena.gd)预先在两个据点部署交战部队，允许受训方自动采购、调度和支援，提前开放其炮击冷却。对方采用固定初始进攻令，关闭指挥和班组自主决策，空军用基准权重。双方共用部分移动、轮换等底层参数。主指挥和旧指挥共用一个游戏计数器，首六轮更新按共用计数器判断，统计报告扣除了主指挥的重复计数。各项计数代表代码调用，不能直接当作独立样本。
- 评分考虑据点分差、初始地面部队和飞机的损失折价、存活前线部队向初始目标的推进、后续援兵出发进度和空中任务收益。大兵力演习还考虑直升机预备队的弹药和前出。每份候选都在 12 个 64 秒双群场景和 8 个 44 秒大兵力场景中复测。三套策略共享同一批测试种子，共 60 局。这些分数无法换算成完整战局的胜率，也无法单独归因到每个模块。
- [卡车专项](../../godot/tests/large_freight.gd)单独训练，联合训练沿用游戏现有卡车。12 个种子 × 6 条通道 × 5 个初始路线选择，共 360 条记录，234 条用于拟合，115 条用于选择训练步和混合强度，11 条缺少可用特征。固定侦察报告。另用 12 个新种子做 72 组有动态重规划的对照，两版均损失 17 辆车，有效补给 6588 → 6252，车体累计损伤按满血折算 17.71 → 19.82。[大图卡车候选](candidate.json)仅供试验，需配合 wide 特征开关。
- 默认版本通过 field_supply、check_bundle、cover、intent_checks、group_orders、tactical_support 六项测试。两份候选的 validated_ai.json 各自通过 check_bundle 的 65 项命令检查。独立策略和支援系数在隔离对战中验证加载。

## 复现

Windows，含 NumPy 的 Python，项目内 Godot 4.5.1 和 SmogKernel 扩展已就绪。在本目录依次运行以下命令。

```powershell
python run.py train
python fit.py
python run.py test
python joint.py
python combined.py
python cross.py
python report.py
```

[worker.py](worker.py) 在 pools 下建立独立的模拟副本并插入调用计数器。前三步只针对卡车，reference.json 为初次运行时的游戏卡车快照。joint/start.json 保存联合训练起点。joint/candidate5 和 joint/combined 目录内是按模块拆分的候选文件。support.json 仅供训练器读取。候选中的模型版本元数据继承自训练起点，区分训练阶段请使用目录名。重跑会更新本目录的相应训练产物。

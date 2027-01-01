# 局部选位实验

[射界与视野](../../docs/44-地形视野与战争迷雾.md)　[选位实验回测](../../outputs/射击阵地/训练回测.html)　[游戏内权重](../../godot/assets/firing_positions.json)

## 目前采用的模型

`position-03` 使用第 76 轮参数和开发阶段选出的 `selective` 门槛。代码在 [fire_position.gd](../../godot/sim/fire_position.gd) 和 [fire_site.gd](../../godot/sim/fire_site.gd) 中。只要没有通过合法性检查且评分超过门槛的方案，单位就继续执行原命令。

- [selection.json](selection.json) 记录选定参数、门槛与测试种子。[frozen.json](frozen.json) 与游戏文件相同。其他候选文件只用于开发记录。
- [fit.json](fit.json) 是训练历史。[retrained.json](retrained.json) 记录从训练样本重新求解后与安装文件的比对。训练使用 NumPy，运行时由 Godot 直接推理。
- [replay.json](replay.json) 记录逐场重放，包括首发落空和未开火的情况。同一场景会重置初始状态及随机序列，比较原路线与各个合法方案。
- [最终换边](runs/release/report.json) 和 [双方启用](runs/both/report.json) 是当前版本的独立对局。[前一批对局](runs/tournament/report.json) 属于收车时机调整之前，两批没有合并。
- [details.json](details.json) 的每组候选来自实机演练的同一模型。[movie.json](movie.json) 包含录像每步的位置、武器、命中概率和结果。原始帧可以由实机重新输出。
- [cost.json](cost.json) 记录本地的无渲染计时。[performance/whole_games.json](performance/whole_games.json) 列出性能调整后产生差异的完整对局。空列表表示记录完全相同。
- [verified.json](verified.json) 保存验收时的代码、模型、报告与测试记录摘要。平时运行 [status.py](status.py) 只读，不更新验收标记。

## 在项目根目录复核

使用项目现有的 Python 与 Godot 4.5.1。只查看结果时运行第一条 Python 命令即可。复现实验会在本目录写入输出和日志。要保留不同版本的实验，先分开各自的工作目录。

```powershell
$py = "$env:USERPROFILE\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe"
& $py -X utf8 work/positions/status.py
& $py -X utf8 work/positions/reproduce_model.py
& $py -X utf8 work/positions/regression.py rules replay
& $py -X utf8 work/positions/modes.py
```

`reproduce_model.py` 用固定随机种子和已保存的训练、开发两组样本在临时目录中训练 88 轮。按开发时选定的门槛组成检查点，然后与游戏已安装的文件逐字节比较，保留一份验证结果。它不会覆盖游戏资产。

`lab.py` 调用无渲染 Godot，每个进程使用独立的用户目录。训练与开发样本使用 [保留的训练版本](original_test/godot) 生成，验收使用当前工程。重建这两组样本可以运行 `lab.py 8 train dev`。测试起点已与开发分开，后续若根据验收结果调整策略，请另设新测试种子。

`fit.py` 使用角色相关的收益和额外的穿插进度权重，回归相对收益。`calibrate.py` 比较开发门槛。保留的不同轮次候选和开发局记录是历史实验。当前推理只依赖一份选位权重。

## 完整对局和性能

```powershell
& $py -X utf8 -u work/positions/recheck.py 9
& $py -X utf8 -u work/positions/cost.py
& $py -X utf8 work/positions/report.py
```

`recheck.py` 的参数是本地并发数。它调用 [site_match.gd](../../godot/tests/site_match.gd)，在相同的自动编制、经济和空军配置下运行四图换边、两边启用与西城重复局。每局最多运行 8,000 步，常规计时在第 7,500 步判定。大批对局结束后再运行计时，以免互相争抢 CPU。

`profile_sim.py` 和 `measure.py` 仅在 `performance` 下的验证副本中插入计时，原始工程的决策不读取系统时间。性能页所用的重算峰值来自 `original*` 和 `proposal*` 的逐步记录。两组都开启选位，后者加入对重复计算的精简和后续复核错峰。另有 `equal*` 对照只精简重复计算，用来检查逐步一致性。

## 重录对照视频

```powershell
& '.\work\engine\Godot_v4.5.1-stable_win64_console.exe' --path godot --resolution 1440x900 --rendering-method mobile --rendering-driver vulkan --disable-vsync --script tests/position_reel.gd -- --world3d --record
& $py -X utf8 work/positions/movie.py
& $py -X utf8 work/positions/report.py
```

每个片段同时比较两种状态。录制器使用真实游戏视窗，帧序列放在 `film` 下。合成脚本调用本地编码器，检查双方初始位置一致和录像帧数。六段逐步记录由 `position_choices.gd` 独立取样，报告生成时会检查它们和录像是否一致。引擎、贴图和代码都在现有项目内。

# SMOG 单位兵牌

游戏直接读取 [unit_focus.png](../../godot/assets/unit_focus.png) 和 [unit_cards.png](../../godot/assets/unit_cards.png)。[全部 72 张游戏内卡片](../../docs/screens/unit-gallery.png)使用同一套主体遮罩、双像素网格和弱扫描线。图标在制作阶段生成，启动与切换分类均无需运行模型。

## 重建游戏图集

从仓库根目录执行。使用 Godot 4.5.1 的命令行程序，脚本以 [portraits.png](../../godot/assets/portraits.png)、[chips.png](../../godot/assets/chips.png) 和 [monitor_masks.png](monitor_masks.png) 为输入。无需重新生成原画。

```powershell
$script = (Resolve-Path work/portraits/monitor.gd).Path
godot --headless --path godot --script $script
godot --headless --path godot --import
```

在原开发机重新提取透明主体遮罩时，可在首条 Godot 命令后添加 `-- --extract`。普通重建不加此参数。图标旁的价格、型号、数量和选中框在游戏内绘制。

## 画面与来源

每个年代有 21 个陆军栏位和 3 个固定翼栏位。三代共 72 幅独立画面。每幅图保留 60 × 34 和 144 × 82 两份像素原稿。处理后的右栏小图为 60 × 46，悬停和拖动为 144 × 82。两张图集均为六列，每代连续四行。取图时用年代和图鉴位置，不使用跨年代的采购编号。

| 工序 | 输入与处理 | 本地文件 |
| --- | --- | --- |
| 摆姿 | [车辆](../miniatures/vehicles.cjs)、[年代部件](../air/vehicles.cjs)、[飞机与防空](../air/art.cjs)沿用项目几何，单独调整相机、炮塔和机身姿态。步兵用[本项目原有三张肖像](../miniatures/crew-reference.png)约束持枪姿势。 | `poses.cjs` → `local/input` |
| 控制构图 | 彩色参考和边缘参考分开生成。ComfyUI 的 Canny 节点提取轮廓，SDXL Base 使用 [Canny ControlNet Small](https://huggingface.co/diffusers/controlnet-canny-sdxl-1.0-small) 控制取景。 | `direction.py`、`paint.py` |
| 拟真稿 | 用本机 Qwen Image 2.1 Turbo 编辑同一画幅，再按轮廓、材质和远景辨识度挑选。 | `local/paintings`、`local/output` |
| 主体 | [BiRefNet Lite](https://huggingface.co/AssetFurnace/birefnet-lite-onnx) 在 CPU 上提取拟真稿的主体，避免直接沿用摆姿时的蒙版产生双边。 | `mattes.py` → `local/cutouts` |
| 像素化 | 随附的小型卷积网络在两档网格分别推理。根据亚像素亮度和轮廓预测墨线、主体及明暗，保护长炮管和小天线。每张图独立压到至多 64 或 34 色。 | `ink.safetensors`、`tiles.py` |
| 核验与分层 | 记录每个型号的提示词、种子、采样参数和输出摘要，核对两张图集各 72 个位置，写出每张 PSD、两份分层图集和图册。 | `studio.py`、`layers.py`、`gallery.cjs` |

构图借鉴 [WARNO 编组界面](https://playcraft.space/gallery/warno/armory-battlegroup-deck-m1a1/) 与[《战争游戏》编组页](https://www.reddit.com/r/wargame/comments/161iwmv/my_2023_10v10_high_point_ussr_deck_made_with/)中小幅装备照片的取景和视觉层级。两款游戏的图像没有用作 ControlNet 输入、训练数据或游戏资源。图中装备服务于游戏内辨识，细部、涂装、轮数和史实型号可能有差异。

## 原开发机上的交付

- `outputs/兵牌/index.html` 可直接离线打开。左右键换型号，切年代保留兵种。选「对照」拖动分界线可比较拟真与像素图。
- `outputs/兵牌/80s/03-T-72B/` 是单卡示例。`source.psd` 保留带蒙版的摆姿、SDXL 构图、拟真原画、带可编辑蒙版的主体、大图和小图。默认显示拟真原画。另有透明 PNG 和各阶段独立图。
- `portraits.psd` 和 `chips.psd` 各 72 层，每层只占实际图块位置。要手修一张卡，可单独改对应图层后以原尺寸导出整张 PNG。两张都要改。程序用 Pillow 和 psd-tools 读回检查图层、蒙版、坐标与合成像素。原开发机未用 Photoshop 本体打开。
- 模型、试验原图、图册和整套 PSD 保存在开发机。仓库保留制图输入、遮罩、两张运行时 PNG、[小网络](ink.safetensors)、[训练结果](training.json)、[选稿记录](selection.json)和制图脚本。

## 在 ComfyUI 里改一张

原开发机直接打开 `outputs/兵牌/启动制图.cmd`。此入口使用 [便携 Python 启动器](launch.py)，不依赖 PowerShell 执行策略。界面截图在 `outputs/兵牌/制图界面.png`。第一次进入会把图册里的 144 份工作流按年代和型号放在独立用户目录，已有同名文件会保留。点左侧「工作流」，展开 **SMOG → 80s → 03-T-72B**。也可从图册选择「完整重绘」或「只调像素」下载当前型号的 JSON，再拖进这个窗口。

| 入口 | 操作 | 新图 |
| --- | --- | --- |
| `01-Full.json` | 从左至右调整摆姿与 Canny 控制强度、Qwen 精修提示词、像素效果。种子默认固定。 | 构图、拟真稿和大小兵牌 |
| `02-Pixel.json` | 默认使用选定的拟真稿，也可换入自制的 1024 × 576 横图。四个数值依次调整墨线影响、曝光、对比与饱和度。 | 大小兵牌 |

新图保存在 `work/portraits/local/output/SMOG/80s/03/`，文件名自动编号。两个输出节点分别保存 144 × 82 和 60 × 34，底部并排放大的预览只供检查。切换型号时请打开对应的整份工作流，单改节点里的型号只会切换像素化参数和轮廓参考。图册、PSD 和游戏里的图集照旧，手修可按上节的方法替换图层。

用完在启动窗口按 Ctrl+C。制图服务默认只监听 `127.0.0.1:8193`，端口已占用时会退出。开发机的 C 盘安装目录保持原样，独立服务启动时通过额外搜索路径加载 [SMOG 的两个节点](comfy_nodes.py) 和 ControlNet。常规启动 ComfyUI 时看不到这两个节点，请使用上述制图入口。工作流 JSON 依赖项目里的输入图、模型和节点，单独复制 JSON 到其他机器无法直接运行。

本机将 144 个 JSON 在前端重新打开，比对连线与参数，再从选定的 72 张拟真原图重新制作两档兵牌。144 张输出图的 RGB 像素都与选稿一致。另从构图开始完整重绘 AKM、T-72B、ZSU-23M 和 MiG-29S，各自的构图、拟真稿、大小兵牌全部与交付版一致。记录见[验证数据](../ingame/validation.json)的 `art.editor`。

[工作流准备](workflows.py)读取选稿，重建两段绘图参数，并为只调像素的版本准备原图。[导出与检查](workflows.cjs)在本地 ComfyUI 中装入节点、排列画布，再导入保存的工作流，比对每个节点的连线和参数。第一段和第二段之间的 RGB 8 节点模拟原来先保存 PNG 再读回的过程，消除采样输入的细微差异。像素节点在内存中做主体分割，并复用同一个卷积网络和配色函数。

## 按选稿重新出图

在项目根目录运行。原开发机使用 Windows、Node 24、sharp、pngjs、Playwright 和 Edge。ComfyUI 便携版已有 SDXL Base、Qwen Image 2.1 Turbo INT8、Qwen3VL 8B 编码器与配套 VAE，具体文件名见 [paint.py](paint.py)。[serve.ps1](serve.ps1) 以独立输入、用户和输出目录启动本地 8193 端口，不改用户的常用配置，普通命令行模式不加载自定义节点。`-Editor` 仅额外加载 SMOG 节点。模型加载及绘图走本地回环地址。只在准备缺失的权重与依赖时需要联网。

以下用 `python` 指带 NumPy、Pillow、onnxruntime、psd-tools 的 Python 3.11+，用 `$torch` 指带 PyTorch、safetensors、NumPy 和 Pillow 的便携 Python。本次分割与分层用 onnxruntime 1.32.0、psd-tools 1.29.0。外部权重由 [models.py](models.py) 按固定修订下载到 `local/models` 并核验 SHA-256。

```powershell
node work/portraits/poses.cjs
python work/portraits/models.py
& .\work\portraits\serve.ps1
```

服务启动后另开一个 PowerShell。首次可用 `python work/portraits/studio.py replay 1_2` 只重绘 80 年代主战坦克。完整重绘分两轮跑完，减少 8 GB 显存上的模型切换。重绘结果隔离在 `local/paintings/replay_*`，使用同一记录断点续跑。不同模型文件、显卡或内核版本可能导致像素差异。

```powershell
$torch = 'C:\AI\ComfyUI\ComfyUI_windows_portable\python_embeded\python.exe'
python work/portraits/studio.py replay
python work/portraits/mattes.py
& $torch -s -B work/portraits/tiles.py replay
```

检查 `local/replay` 中的图集和 `results.json`。只想试改 80 年代 T-62M 时，可在生成摆姿并启动服务后执行下面三行。生成结果位于 `local/replay/partial`，其他 71 个位置沿用现有游戏图集。

```powershell
python work/portraits/studio.py replay 1_10
python work/portraits/mattes.py replay_source_1_10
& $torch -s -B work/portraits/tiles.py replay 1_10
```

已在原开发机复跑该单卡，两个采样阶段和两张完整图集都与选稿版本逐字节相同。上述命令不自动替换游戏资源。新选稿可用 `paint.py a` 根据[分镜描述](direction.py)生成一批候选，`--select 0_3 2_8` 可限定型号，`--variant` 可试不同约束强度。`tiles.py preview` 仅供独立测试副本查看，缺图会退回构图。原开发机的选稿工作区使用 `tiles.py final` 严格检查拟真稿与蒙版，随后可执行 `studio.py collect`、`layers.py` 和 `node work/portraits/gallery.cjs`。测试图册使用离线浏览器运行，不依赖本地服务器。

### 重建本机工作流

需要先生成 `local/library` 中的原画与分层稿。原开发机使用 ComfyUI 0.49.0、前端 1.61.21、便携 Python 3.13 和 Node 的 Playwright。像素节点的 CPU 推理依赖和便携 Python 小版本匹配，放在项目本地 `local/ort313`。如缺少此依赖，可以使用普通 Python 给便携环境准备单独的轮子，下面的安装命令针对 Windows x64 和 Python 3.13。

```powershell
python -m pip install --no-deps --only-binary :all: --python-version 3.13 --platform win_amd64 --abi cp313 --target work/portraits/local/ort313 onnxruntime==1.32.0
python work/portraits/workflows.py prepare
& .\work\portraits\serve.ps1 -Editor
```

另开一个 PowerShell，先导出工作流，再生成带有下载按钮的图册。第三行从导入结果运行一张牌的像素处理，第四行重绘该牌，比较每张输出图的 RGB 像素。省去型号参数会逐张运行整套，完整重绘耗时较长。只有后两行会提交绘图任务。不同硬件和依赖版本可能产生像素差异。

```powershell
node work/portraits/workflows.cjs
node work/portraits/gallery.cjs
python work/portraits/workflows.py ink 1_2
python work/portraits/workflows.py full 1_2
```

本地检查目录为 `work/portraits/local/workflows`，试跑结果在 `local/output/verify`。交付目录另用 `node work/portraits/gallery.cjs --published`、`node work/portraits/workflows.cjs --published` 验证，工作流文件只读。

## 重训像素网络

```powershell
node work/portraits/pairs.cjs
& $torch -s -B work/portraits/ink.py --steps 2200
```

从项目车辆和飞机按同一相机分别渲染细网格和目标像素网格。378 对画面中 306 对用于训练，约 212 万个目标像素。四类完整型号槽位（轮式侦察、突击坦克、重型自行炮、截击机）共 72 对留作验证。模型 12,364 个参数。验证集主体亮度平均绝对误差由简单平均的 0.0436 降至 0.0324，轮廓交并比 0.923。这项测量针对几何渲染，拟真图和步兵脸部仍靠逐张看图。重训结果先写 `local/ink.safetensors` 和 `local/network.json`，推理优先使用本目录随附的权重。

替换游戏图集后，运行 `node work/miniatures/check.cjs`，用 Godot 重新导入，再执行 `.\godot\tests\verify.ps1 -Tests card_sheet,hud,air_ui,ingame_ui -Renderer vulkan -World 3d -Capture`。`card_sheet` 用实际画面抽查每个位置，并比对原尺寸网格。它会在验色时关闭扫描线，正常游戏保留原屏幕效果。

# SMOG 作战简报室

正式游戏从仓库根目录的 [启动.cmd](../../启动.cmd) 进入[简报室场景](../../godot/view/briefing/menu.tscn)。[正式版脚本和着色器](../../godot/view/briefing/)使用夜间照明，进入原版战场后释放房间。模型以 GLB 原始字节保存为 [briefing.bin](../../godot/assets/briefing.bin)，以便从 Windows 发行包读取。重新建模后用 `Copy-Item work/rts_ui/briefing.glb godot/assets/briefing.bin` 更新游戏模型。档案来源见[素材记录](../../godot/assets/LICENSES/Briefing/sources.txt)。

本目录的 [SMOG.cmd](SMOG.cmd) 保留早期独立 UI 原型，用于对比构图和实验战场 HUD。以下说明适用于该原型。

点击主菜单右侧资料墙，或按 F4 依次看资料墙、会议室全景和正面投影。Esc 从资料墙或全景返回。F6 可以单独关闭投影扫描纹。机位固定，场景仅在换机位、改分辨率或返回主菜单时重新渲染。

## 美术设定

主菜单投影只显示 SMOG 字标、五项操作和当前操作的快捷键。椅背、电话、保温壶和投影仪靠切面、分色和窄亮边表现形体。主视角和全景在 1080p 下按 960×540 格显示，在 4K 下每格放大到 4×4 像素。资料墙近景在 1080p 下逐像素显示。中文和字标始终按窗口分辨率绘制。效果见[主菜单](../../outputs/SMOG-Native/01-menu.png)和[资料墙](../../outputs/SMOG-Native/room-board.png)。

虚构的 1990 年代美国军事简报室。桌面图纸、保温壶和地图陈列参考[1989 年美国国防情报局简报照片](https://upload.wikimedia.org/wikipedia/commons/4/48/President_George_H._W._Bush_being_briefed_by_the_Defense_Intelligence_Agency_%28DIA%29_1989.jpg)，板上的大幅地图与报告参考[海湾战争时期简报照片](https://www.airandspaceforces.com/30-years-after-desert-storm-feb-24/)。两张参考只用来观察空间。模型使用[海湾战争资料](../main_menu/README.md#档案来源)中的四张照片和一张地图。时间、文件、连线和地点标注是场景道具。

## 文件

- [briefing.py](briefing.py) 在 Blender 5.3.1 搭建房间，米为单位，+Y 朝向资料墙，Z 向上。程序生成木纹、软木与织物，纸张和红线用独立网格或曲线。墙面、长桌、投影仪、电话、显像管监视器、灯具、时区钟和旗帜按集合组织。
- [SMOG-Briefing.blend](../../outputs/SMOG-Room/SMOG-Briefing.blend) 是可编辑源文件，含三台相机和 Cycles 灯光。十张贴图均已打包，场景文字转为网格。投影菜单由游戏绘制，因此 Blender 中的幕布留空。
- [briefing.glb](briefing.glb) 是游戏运行时加载的房间。[SMOG-Board.glb](../../outputs/SMOG-Room/SMOG-Board.glb) 单独导出资料墙，保留房间坐标。[资源自检记录](../../outputs/SMOG-Room/check.log)列出打包贴图与节点数。
- [paint.gdshader](paint.gdshader) 沿用[战场材质](../../godot/view/volume/solid.gdshader)的逐面法线、顶面提亮和四级间隔的漫反射，读取模型中的顶点色。照片与地图保留纹理，室内聚光灯按距离衰减。[recess.gdshader](recess.gdshader) 将战场的接触阴影算法适配透视深度。房间材质和战场共用[色阶函数](../../godot/view/volume/pixel.gdshaderinc)，再直接使用[战场后处理](../../godot/view/volume/finish.gdshader)完成描边、亮边和抖色。两个视口在镜头及尺寸改变时更新，菜单交互沿用缓存。
- [room.gd](room.gd) 通过 GLTFDocument 加载模型到独立 SubViewport，按相机投影确定幕布的菜单位置与资料墙的点击区域。[entry.gd](entry.gd) 负责交互和对局。主镜头使用原生像素绘制中文与 Logo，全景把上一帧幕布内容贴回三维幕面。Godot 采用独立的实时灯光，效果与 Cycles 渲染有差别。

## 重建

先另存需要保留的手工改动。以下命令从仓库根目录重新生成同名模型和截图，使用本机 Blender、Windows Consolas 字体和项目历史照片。

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' -b --factory-startup --python-exit-code 1 --python work/rts_ui/briefing.py
& ./work/engine/Godot_v4.5.1-stable_win64_console.exe --path godot --audio-driver Dummy --windowed --resolution 96x64 --rendering-method gl_compatibility --script ../work/rts_ui/entry.gd -- --shots
```

在 Blender 手工修改模型后，保留原点和幕布位置，以 glTF Binary 格式应用修改器、顶点色选 Active、Y 向上导出。Godot 管理相机和灯光。移动幕布或资料墙时，同步维护 room.gd 中的投影边界。

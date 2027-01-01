# SMOG · 1991–1997 界面研究

双击 `outputs/SMOG-Menu/SMOG.html` 离线体验。从「单人遭遇战」点「查看部署简报」，再点「预览指挥界面」。默认莫斯科。原型独立于 Godot，不启动模拟或真实网络连接。

## 画面与交互

| 位置 | 画面 | 操作 |
| --- | --- | --- |
| 主界面 | 录像回放中的软木资料墙。SMOG 字标、录像机计数和当前卡组留在画面外层 | N 选战场、F2 房间、B 整备、F6 设置、Esc 返回、F11 全屏 |
| 部署 | 档案夹内的纸质地形图、据点标识和参数表 | 切换八张战场，调整预算和时限 |
| 卡组 | 装备清单按类别和年代排列，红勾标出已携带型号 | 切换三个预设，选取最多 18 个型号并保存 |
| 房间与设置 | 便笺式对话框，保留背后的资料墙 | 可试建房、加入和地址校验，可关闭扫描线和拖影 |
| 指挥 | 战斗群与命令在下方，右侧按需展开出战卡组。战场关闭色偏和扫描线 | 按 1–3 选群，M/A/D/S/R 切换移动、推进、穿插、停止、撤退。点击地面预画直线路线 |

1991–1997 是待确认的时代方向。这面墙选用海湾档案。地图和照片是历史材料，红线、手写说明、英文报告和编号为原型道具。档案主题与所选战场相互独立。

主菜单以 1440 × 900 为设计基准，左侧菜单宽 305 像素。保留局内 SMOG Field SC 字库和部分点阵符号，采用磁带标签的米白、暗红和琥珀黄。设置中的录像纹理和色彩拖影仅影响演示界面。计数器表示页面开启时长。资料墙使用静态照片。

## 数据边界

- `wall.js` 绘制软木、纸纹并布置档案。原照片存放在 `archive/`，页面内通过 CSS 定位。照片以外的视觉元素由代码绘制。
- `scope.js` 读取游戏地形和高程绘制简图。`hud.js` 在[莫斯科实机截图](../../docs/screens/moscow-orbital.png)上试排局内控件。其他地图使用地形示意。战场视窗里的群组、标记、组织度和箭头为示例，仅用于评估界面遮挡、选群与下令流程。没有寻路、战斗和真实订单。
- `menu.js` 管理导航、设置和卡组。卡组数据来自游戏 75 个型号，轰炸机暂用通用图标。上限 18 为试验值。设置与卡组保存在浏览器本地存储 `smog-menu-1`。
- `build.cjs` 内嵌图片、地形、字形和 [SIL OFL 1.1](../../godot/assets/LICENSES/NotoSansSC/OFL.txt)，运行时不联网。

## 档案来源

- [gulf.jpg，1991 年科威特及中立区地图](https://commons.wikimedia.org/wiki/File:Kuwait_and_Neutral_Zones_CIA_map_1991.jpg)。美国国会图书馆馆藏。
- [troops.jpg，1991 年 1 月 20 日 M198 榴弹炮](https://commons.wikimedia.org/wiki/File:U.S._Marines_in_the_Persian_Gulf_War_(1991)_001.jpg)。美国海军陆战队，Staff Sgt. Vance。
- [flight.jpg，1991 年科威特油井上空的 F-14A](https://commons.wikimedia.org/wiki/File:F-14A_VF-84_over_burning_Kuwaiti_oil_wells_1991.JPEG)。美国海军。
- [convoy.jpg，科威特城外的车队](https://commons.wikimedia.org/wiki/File:Iraqi_military_vehicles_on_road_leading_out_of_Kuwait.JPEG)。美国海军，PHC Holmes。
- [wreck.jpg，科威特城附近的 T-55](https://commons.wikimedia.org/wiki/File:Abandoned_Iraqi_T-55_tank_near_Kuwait_City.JPEG)。美国空军，Master Sgt. Kit Thompson。

## 重建和验证

在仓库根目录用 PowerShell 重建。最后一步另需 Node.js 能加载 Playwright，并已安装 Edge。

```powershell
& .\work\engine\Godot_v4.5.1-stable_win64_console.exe --headless --path godot --script ../work/main_menu/catalog.gd --log-file "$PWD/work/main_menu/catalog.log"
node work/main_menu/build.cjs
node work/main_menu/test.cjs
```

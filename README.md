<h1 align="center">FOGBSL Shader</h1>

<p align="center">
  <a href="https://github.com/ra1nyxin/Fogbsl-Shader"><img src="https://img.shields.io/badge/FOGBSL-1.4.1-6f42c1?style=flat-square" alt="FOGBSL 1.4.1"></a>
  <a href="https://www.minecraft.net/"><img src="https://img.shields.io/badge/Minecraft-26.2-62B47A?style=flat-square" alt="Minecraft 26.2"></a>
  <a href="https://irisshaders.dev/"><img src="https://img.shields.io/badge/Shader%20loader-Iris-4c9aff?style=flat-square" alt="Iris"></a>
</p>

<p align="center">在 Minecraft 里，看阳光穿过晨雾，队友手里的火把照亮矿洞</p>
<p align="center">
  <a href="https://github.com/ra1nyxin/Fogbsl-Shader/releases"><strong>下载光影包</strong></a> ·
  <a href="#安装">安装指南</a> ·
  <a href="https://github.com/ra1nyxin/Fogbsl-Shader/issues">反馈问题</a>
</p>

<img width="100%" alt="阳光与体积雾" src="https://github.com/user-attachments/assets/d7afdd00-b2eb-4222-849b-8519f81a16ef" />

## 选哪个版本？

- **HIGH** 适合建筑展示和风景截图，体积云、彩色阴影、彩色光雾和完整反射都开启
- **MEDIUM** 适合日常生存和联机，保留实时阴影、体素彩光、光束、近景水面倒影和 TAA，减少阴影距离和采样量
- **LOW** 适合核显和帧率优先的玩家，保留 FogBSL 雾效、多人手灯、近景水面倒影和可调泛光，使用游戏原生输出分辨率

MEDIUM 和 LOW 共用轻量水面倒影，MEDIUM 还保留了建筑投影。屏幕空间反射只能利用画面内的信息，目标移出画面时倒影会淡出。

<details>
<summary>展开对比三档默认画质</summary>

| 默认设置 | HIGH | MEDIUM | LOW |
| --- | --- | --- | --- |
| 实时阴影分辨率 / 距离 | 2048 / 256 格 | 1024 / 128 格 | 关闭 |
| 彩色阴影、环境光遮蔽、水面视差 | 开启 | 关闭 | 关闭 |
| 体素彩光 / 彩色光雾 | 开 / 开 | 开 / 关 | 关 / 关 |
| 矿石发光 | 开启并照亮周围 | 开启并照亮周围 | 仅材质自发光 |
| 队友手灯上限 | 32 | 8 | 8 |
| 光影云 | 体积云 | 天空盒云 | 关闭 |
| 水面反射 | 完整屏幕空间反射 | 天空环境和轻量近景倒影 | 天空环境和轻量近景倒影 |
| 体积光束 | 全分辨率，7 次 | 半宽半高，3 次 | 关闭 |
| 抗锯齿 / 锐化 | FXAA + TAA / 自动 | TAA / 1 | 关闭 / 关闭 |
| 泛光采样核 / 半径 / 强度 | 6 × 6 / 高 / 1.00 | 4 × 4 / 低 / 1.00 | 4 × 4 / 低 / 0.75 |

MEDIUM 默认使用深度信息重建光束，开启折射、Distant Horizons 或 Voxy 时，光束会恢复全分辨率。LOW 仅针对普通区块渲染验证。

</details>

## 安装

理论兼容 **Minecraft 1.21.x 和 26.x**，使用 [Iris Shaders](https://irisshaders.dev/) 加载，设置菜单支持简体中文和英语

1. 在当前游戏实例中装好匹配的 Fabric 和 Iris
2. 从 [Releases](https://github.com/ra1nyxin/Fogbsl-Shader/releases) 下载所选版本的 ZIP，**不用解压**
3. 进入游戏，打开「视频设置 → 光影包」，将 ZIP 放进当前实例的 `shaderpacks` 文件夹，选中对应的 FOGBSL 光影包

使用 PCL 等启动器时，请确认打开的是当前实例的目录，例如 `.minecraft/shaderpacks/FOGBSL-1.4.1-LOW.zip`。

## 洞穴里的光

HIGH 和 MEDIUM 使用体素彩光，火把与灵魂灯笼的光色不同。LOW 使用基础方块光颜色，队友手灯由主画面采集，下一帧参与材质光照。队友移出渲染范围后，灯光可能消失。

<img width="100%" alt="矿石发光与彩色方块光" src="https://github.com/user-attachments/assets/676ae633-0192-488f-ae35-c234f8d3d0c1" />

<details>
<summary>查看超平坦世界中的矿石发光对照图</summary>

<img width="100%" alt="部分矿石发光超平坦展示" src="https://github.com/user-attachments/assets/73e93549-2654-4a42-9d6c-df5d51eb548a" />

</details>

## 画面调校

- **LOW** 的光影菜单提供泛光开关、强度和半径，帧率不足可先关闭泛光，再尝试降低游戏输出分辨率
- **HIGH 和 MEDIUM** 可调节雾密度、水面、材质和光照，帧率不足时先降低阴影分辨率和距离，再缩短彩色方块光距离
- **MEDIUM 光束有颗粒** 时可以提高光束采样次数，或关闭半分辨率光束
- **看不到队友手灯** 时，LOW 请先确认队友和手持物在画面中，HIGH 和 MEDIUM 请检查动态手灯、实时阴影、实体影子和彩色方块光

## 反馈与贡献

[提交问题](https://github.com/ra1nyxin/Fogbsl-Shader/issues) 时，请附上游戏和 Iris 版本、光影包版本与设置、显卡型号与驱动版本，以及复现步骤或日志。遇到光照异常时，请附上截图并注明所在维度。

[本地构建、测试与自动发布](BUILDING.md) · [MIT 许可证](LICENSE)

# CoCoVideo

面向 Apple Silicon Mac 的本地视频抠像与透明 MOV 工作台。当前版本 **0.14.1**。

[官网介绍](https://phiba.jdad.online/index.html#cocovideo) · [下载 Mac 版 0.14.1](https://phiba.jdad.online/downloads/CoCoVideo-0.14.1-arm64.zip) · [使用指南](docs/USAGE.md) · [开发与测试](docs/DEVELOPMENT.md) · [更新记录](CHANGELOG.md)

安装包约 55 MB，适用于 Apple Silicon / macOS 14+。当前采用本地签名，尚未经过 Apple 公证。

## 功能

- 视频和 GIF 导入；GIF 按一轮动画转换，保留透明背景，默认不执行绿幕抠除。
- 自定义幕色、画面吸管、Apple Vision 主体保护、局部保护/清除与光效修正。
- 半透明区域绿色去饱和、可旋转渐隐蒙版及定时渐入渐出。
- 三条独立时间轴：绿色控制抠像区间，紫色控制遮罩区间，蓝色控制导出区间。
- 原片拖动预览；点击“分析预览”才分析当前帧。
- ProRes 4444 / HEVC Alpha MOV，25 或 30 fps，保留原分辨率。
- 标准直通 Alpha 与剪映兼容模式、实际编码采样估算文件大小。
- 可选 CorridorKey MLX 独立模型入口、兼容性检测及环境安装界面。

素材解码和推理在本机完成；安装可选模型时需要联网下载依赖。Vision 是通用前景分割，不保证透明塑料、烟雾、反射或同色产品的一键无损抠像。手动修正区域固定在画面位置，不自动跟踪。

## 构建

要求 Apple Silicon、macOS 14+、Swift 6 工具链（默认 Swift 5 语言模式）及 Xcode Command Line Tools。准备适用于本机的 FFmpeg 可执行文件。

```sh
git clone https://github.com/asdasdgsn/CoCoVideo.git
cd CoCoVideo
FFMPEG_BINARY=/absolute/path/to/ffmpeg APP_OUTPUT="$PWD/build/CoCoVideo.app" bash build.sh
```

脚本编译应用与原生处理程序，将指定 FFmpeg 复制到应用包，并执行本机临时签名。构建产物未经过 Apple 公证。本仓库不附带 FFmpeg 二进制、Python 环境或模型权重。

## 使用

1. 将视频或 GIF 拖到原片模块，或点击选择文件。
2. 视频可在主体出现的任意帧定位主体；定位不改变抠像或导出范围。
3. 使用绿色/紫色/蓝色时间轴分别指定抠像、渐隐与输出范围。
4. 开启时间轴“遮罩”后，可通过其左侧的 −180°～180° 连续角度滑块旋转蒙版；范围线随之旋转，可直接拖动调整。0° 为原有向下渐隐。
5. 点击分析预览，切换黑白底和 Alpha 检查边缘。
6. 选择编码、帧率和透明合成模式，再点击 CoCoVideo 模型导出。

GIF 默认仅转换格式；需要去绿时开启“对 GIF 进行绿幕抠像”。底部渐隐仍由独立开关控制。GIF 帧时间转换到 25/30 fps 时会按输出帧间隔重复或抽取画面，不进行运动插帧。

剪映建议先使用 ProRes 4444 与“剪映兼容”。HEVC Alpha 需要目标软件支持透明通道。

## 测试

```sh
bash test.sh
# 编码集成测试需要 Python 3、NumPy 和 Pillow
python3 Tests/integration.py "$PWD/build/CoCoVideo.app"
python3 Tests/GIFExportTests.py "$PWD/build/CoCoVideo.app"
python3 Tests/AlphaCompatibilityTests.py "$PWD/build/CoCoVideo.app"
```

GIF 测试会自动生成临时素材。完整依赖、更多编码与渐变测试、模型测试覆盖范围见 [开发与验证](docs/DEVELOPMENT.md)。

## 项目结构

- `Main.swift` / `Views.swift`：应用状态与界面。
- `Matting.swift` / `AIWorker.swift`：颜色抠像、Vision 主体保护、视频编码。
- `TimelineView.swift` / `ScrubDecoder.swift`：时间轴与原片解码。
- `GIFImport.swift`：GIF 转换入口。
- `CorridorBridge.py` / `CorridorEncoder.swift` / `CorridorInstaller.swift`：可选模型调用和安装适配。
- `Assets/`：应用视觉素材，许可与代码不同。

## 许可与第三方组件

CoCoVideo 自有源码使用 [MIT License](LICENSE)。`Assets/` 中图标与动画不在 MIT 授权范围内，见 [素材说明](Assets/NOTICE.md)。

CorridorKey、MLX 移植代码及权重是独立第三方项目，不包含在本仓库中，也不因本项目采用 MIT 而获得 MIT 授权。可选适配代码不代表获得上游模型的集成、再分发或商业使用授权。请查看 [CorridorKey 许可记录](CorridorKey-Licensing.md)，使用、集成或分发前自行确认上游许可及所需授权。

FFmpeg 使用其具体构建对应的许可证。`build.sh` 会将所选构建的许可信息写入应用；公开分发包含 FFmpeg 的应用前，应另行满足对应构建的源码与通知义务。

作者：[PHIBA](https://phiba.jdad.online/index.html)

## 参与贡献

问题反馈与 Pull Request 请参考 [贡献说明](CONTRIBUTING.md)。

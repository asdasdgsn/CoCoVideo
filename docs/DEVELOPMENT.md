# 开发与验证

[返回首页](../README.md)

## 本机构建

要求 Apple Silicon、macOS 14+、Swift 6 工具链及 Xcode Command Line Tools。`build.sh` 固定编译 arm64 / macOS 14 目标，不生成 Intel 通用包。使用 Swift 默认语言模式。

```sh
git clone https://github.com/asdasdgsn/CoCoVideo.git
cd CoCoVideo
xcrun swiftc --version
FFMPEG_BINARY=/absolute/path/to/ffmpeg APP_OUTPUT="$PWD/build/CoCoVideo.app" bash build.sh
codesign --verify --deep --strict build/CoCoVideo.app
```

`FFMPEG_BINARY` 必须指向兼容本机、具备所需解码器及 ProRes/GIF 等功能的可执行文件；构建脚本不负责安装它。FFmpeg 会复制进应用包，`-L` 输出保存为 `FFmpeg-license.txt`。签名是 ad-hoc 本地签名，不是开发者签名或公证。

## 数据流与文件

| 文件 | 职责 |
| --- | --- |
| `Main.swift` | 状态、素材导入、子进程调度、保存与采样估算 |
| `Views.swift` | 工作台、修正区域、渐隐控件及预览 |
| `TimelineView.swift` / `ScrubDecoder.swift` | 独立时间区间、缩略图、合并拖动解码请求 |
| `Matting.swift` | 配置、抠色、校色、渐隐投影与时间规则 |
| `AIWorker.swift` | Vision 识别、原生视频读写和 Alpha 编码 |
| `GIFImport.swift` | 一轮 GIF 转为临时 MOV，保留帧时序与透明度 |
| `CorridorBridge.py` | 独立 MLX 环境适配和后处理 |
| `CorridorEncoder.swift` | CorridorKey 输出的原生透明视频编码 |
| `CorridorInstaller.swift` / `ModelDownload.py` | 环境安装、兼容性检测和校验下载 |
| `HeaderVideo.swift` / `CatGaze.swift` | 头部小猫动画与视线反馈 |

拖动原片只请求解码；分析按钮才调用抠像处理。角度拖动通过独立 `FadeInteraction` 更新控件和预览，松开后提交 `AIConfig`。预览使用原生线性渐变近似 smoothstep，导出逐像素计算；两者共享投影规则并通过 Alpha 对比测试。

新增配置字段需兼容旧 JSON；例如 `bottomFadeAngle` 缺失时按 0° 处理。绿色范围控制处理，蓝色范围控制输出，不能将主体参考时间与任一范围起点绑定。

## 测试

基础 Swift 测试不需要 Python、FFmpeg 或模型权重：

```sh
bash test.sh
```

测试不启用 `-O`，避免 `assert` 被优化移除。以下 Python 测试建议使用独立虚拟环境：

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install numpy pillow requests
python Tests/integration.py "$PWD/build/CoCoVideo.app"
python Tests/GIFExportTests.py "$PWD/build/CoCoVideo.app"
python Tests/AlphaCompatibilityTests.py "$PWD/build/CoCoVideo.app"
python Tests/RotatedFadeExportTests.py "$PWD/build/CoCoVideo.app"
python Tests/export_formats.py "$PWD/build/CoCoVideo.app"
python Tests/CorridorTests.py
python Tests/ModelDownloadTests.py
```

GIF 测试在临时目录自动生成透明动图，编译 Swift 测试入口以调用真实 `GIFImport` 参数，再验证 25/30 fps 导出；不依赖仓库外的个人素材。`CorridorTests.py` 仅测试 NumPy 后处理，`ModelDownloadTests.py` 使用模拟网络响应，不代表真实模型安装或推理通过。

验证实际 SwiftUI 渐变绘制（在有图形会话的 Mac 上运行）：

```sh
xcrun swiftc Matting.swift Tests/FadeGradientRenderTests.swift -o /tmp/cocovideo-gradient-tests -framework SwiftUI -framework AppKit
/tmp/cocovideo-gradient-tests
```

`Tests/CatGazeTests.swift` 与 `Tests/ScrubDecoderTests.swift` 为单独素材测试入口，运行参数见各文件。没有自动化 UI 或真实模型端到端测试覆盖所有行为；发布前仍须验证导入、拖动、遮罩开关、取消、不同背景合成及目标剪辑软件的导入效果。

## 发布检查

1. 更新 `Info.plist` 的展示版本和构建号，同时更新 README 与 CHANGELOG。
2. 构建后检查签名，运行变更涉及的测试；透明处理改动需检查实际编码后的 Alpha。
3. 打包应用，检查 ZIP 完整性、版本和 SHA-256；保留对应源码提交。
4. 下载页标明版本、Apple Silicon、最低 macOS 和签名状态。
5. 仓库不提交模型、Python 环境、密钥、用户素材和生成的视频；发布二进制前另行核实所选 FFmpeg 构建与其他第三方资产的分发材料。

本仓库 MIT 许可仅覆盖自有代码，视觉素材与第三方模型见各自说明。官网服务器配置和部署凭据不属于应用源码。

# CorridorKey 许可核查与分发说明

核查日期：2026-12-01。CoCoVideo 当前接入 CorridorKey 第一代 MLX 移植，不是 CorridorKey 2.0。

## 核查结果

1. CorridorKey 主仓库 LICENSE 为 Corridor Key Licence 1.0，基于 CC BY-NC-SA 4.0 加附加条款。允许用于处理商业项目的影像，但不等于允许把模型集成到任何产品并分发。
2. 附加条款第 2(a) 节限制将工具全部或部分重新打包、再分发、再许可或销售为独立产品或竞争产品的一部分；该条款不限于收费。第 2(b) 节禁止付费 API / 推理服务；第 2(c) 节要求商业软件集成取得书面协议。
3. 第 3、4 节要求醒目标明 CorridorKey，公开发布的衍生修改遵守相同许可及附加条款。
4. 当前 MLX 源码固定版本 04503e797060e091f991bc88b85ec61b0b9b862b 未发现独立 LICENSE 文件，pyproject.toml 未声明许可。公开仓库不代表自动授予再分发权。
5. MLX v1.0.0 发布页只说明初始 MLX 权重发布，未找到单独授予宽松分发权的模型许可证。转换权重不能视作摆脱原模型许可。

## 对免费分享 CoCoVideo 的影响

尚不能确认包含 CorridorKey 集成的 CoCoVideo 可在无需额外许可的情况下公开分发。免费不是充分条件。建议向 contact@corridordigital.com 说明：免费原生 Mac 应用、独立本机推理、用户从原仓库下载源码和权重、不会收费提供推理服务，并请作者确认集成与再分发许可；同时确认 MLX 移植代码的授权范围。

本版本安装器不内置 MLX 源码、Python 环境或模型权重；由用户点击后从上游下载。这减小安装包并保留来源，但不是规避上游许可限制的方法。未在此声称已取得作者授权。未联系或代用户接受任何许可。

## 上游来源

- CorridorKey LICENSE：https://github.com/nikopueringer/CorridorKey/blob/main/LICENSE
- MLX 源码：https://github.com/nikopueringer/corridorkey-mlx/tree/04503e797060e091f991bc88b85ec61b0b9b862b
- MLX 模型发布：https://github.com/nikopueringer/corridorkey-mlx/releases/tag/v1.0.0
- 模型文件：corridorkey_mlx.safetensors，398849072 字节
- 模型 SHA-256：0b6b202768725fda9f7953090a705262d9c9276e241360d15218357a27d95580
- CorridorKey：Niko Pueringer / Corridor Digital；MLX 移植：Cristopher Yates（发布页署名）
- uv：https://github.com/astral-sh/uv （MIT 或 Apache-2.0；安装器从官方 release 下载，不打包 uv）

Python 与其他依赖保留各自上游许可；下载内容安装在用户 Application Support/CoCoVideo/CorridorKey 目录。应用升级不删除该目录。

此文件是针对已核实源码与发布页的技术许可记录，不是已经获得分发授权的证明。其他代际或发布版本应重新核对。

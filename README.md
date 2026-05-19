# Lane Detection CNN Multifeature

基于多特征融合与 CNN 的车道线识别定位系统。项目结合传统图像处理、滑动窗口搜索、车道线拟合与轻量 CNN 颜色分类器，实现对道路图像中车道线位置和颜色的检测分析。

## Features

- 多特征融合：结合颜色、边缘、亮度、ROI 与形态学处理生成候选车道区域。
- 滑动窗口定位：通过窗口搜索和曲线拟合定位左右车道线。
- CNN 颜色分类：使用车道线 patch 数据训练白线/黄线分类模型。
- GUI 操作界面：支持单图检测、批量检测、结果展示与报告生成。
- 调试输出：可保存二值化、中间处理结果和失败案例，便于分析优化。

## Project Structure

```text
.
├── run_lane_detection.m              # 项目启动入口
├── src/
│   └── lane_detection_main.m         # 车道线检测 GUI 与主流程
├── scripts/
│   ├── prepare_lane_patch_dataset.m  # 从 TUSimple 标注生成车道线 patch 数据集
│   └── train_lane_color_classifier.m # 训练车道线颜色 CNN 分类器
├── models/
│   └── trainedLaneNet.mat            # 已训练颜色分类模型
├── data/
│   ├── TUSimple/                     # 原始数据集，本地放置，不提交
│   └── lane_patches/                 # 生成的训练 patch，本地生成，不提交
├── outputs/                          # 检测结果、调试图与报告，不提交
├── LICENSE
└── README.md
```

## Requirements

- MATLAB
- Image Processing Toolbox
- Deep Learning Toolbox
- Statistics and Machine Learning Toolbox

## Quick Start

1. 克隆仓库后，在 MATLAB 中打开项目根目录。
2. 运行：

```matlab
run_lane_detection
```

3. 在 GUI 中选择单张道路图像或图像文件夹，开始车道线检测。
4. 检测结果会保存到 `outputs/results/`，调试中间结果会保存到 `outputs/debug/`。

## Training Workflow

如果需要重新训练颜色分类器：

1. 将 TUSimple 数据集放到：

```text
data/TUSimple/train_set/
```

2. 生成车道线 patch 数据集：

```matlab
run('scripts/prepare_lane_patch_dataset.m')
```

3. 训练 CNN 分类器：

```matlab
run('scripts/train_lane_color_classifier.m')
```

训练完成后模型会保存为：

```text
models/trainedLaneNet.mat
```

## Notes

- `data/lane_patches/` 和 `outputs/` 属于生成文件，已加入 `.gitignore`，不建议提交到 GitHub。
- 如果要分享完整训练数据，建议使用 GitHub Release、网盘或数据集链接，而不是直接提交大量图片。
- 当前仓库保留 `models/trainedLaneNet.mat`，方便其他人直接运行检测流程。

## Topics

建议在 GitHub 仓库设置中添加：

```text
lane-detection, lane-line-detection, matlab, image-processing, computer-vision, cnn, deep-learning, autonomous-driving, tusimple, multi-feature-fusion
```

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
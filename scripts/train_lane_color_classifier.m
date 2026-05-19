% Script: train_lane_color_classifier.m

clear; clc;
projectRoot = fileparts(fileparts(mfilename('fullpath')));
%% 0. 基本配置 ----------------------------------------------------------------
datasetDir = fullfile(projectRoot, 'data', 'lane_patches');
modelDir   = fullfile(projectRoot, 'models');
rngSeed    = 2025;
trainRatio = 0.8;            % clip 级划分比例
maxOversampleFactor = 5;     % 单类别最多放大倍数（含原始样本）
rng(rngSeed);
% 添加调试标志
debugMode = true;
%% 1. 路径检查 ----------------------------------------------------------------
if ~exist(datasetDir, 'dir')
    error('未找到数据集目录：%s\n请先运行 prepare_lane_patch_dataset.m', datasetDir);
end
if ~exist(modelDir, 'dir')
    mkdir(modelDir);
end

%% 2. 读取数据集 --------------------------------------------------------------
fprintf('[训练] 读取数据集：%s\n', datasetDir);
imdsAll = imageDatastore(datasetDir, ...
    'IncludeSubfolders', true, ...
    'LabelSource', 'foldernames');

if numel(imdsAll.Files) < 10
    error('数据集样本不足，请先准备更多图像。');
end

filesAll  = imdsAll.Files;
labelsAll = cellstr(imdsAll.Labels);
clipIDs   = extract_clip_id_list(filesAll);

dataTable = table(filesAll, categorical(labelsAll), clipIDs, ...
    'VariableNames', {'file', 'label', 'clip'});

labelSummary = groupsummary(dataTable, 'label');
disp('[训练] 样本统计:');
disp(labelSummary);
% 添加详细的文件路径检查
if debugMode
    fprintf('\n[DEBUG] 数据集详细信息:\n');
    fprintf('  总样本数: %d\n', numel(imdsAll.Files));
    fprintf('  白线样本: %d\n', sum(labelsAll == "white"));
    fprintf('  黄线样本: %d\n', sum(labelsAll == "yellow"));
    
    % 检查前5个文件是否存在
    fprintf('\n[DEBUG] 检查前5个样本文件:\n');
    for i = 1:min(5, numel(filesAll))
        if exist(filesAll{i}, 'file')
            fprintf('  ✓ %s\n', filesAll{i});
        else
            fprintf('  ✗ %s (文件不存在!)\n', filesAll{i});
        end
    end
    
    % 统计每个clip的样本数
    clipStats = groupsummary(dataTable, 'clip');
    fprintf('\n[DEBUG] Clip统计 (共%d个clips):\n', height(clipStats));
    fprintf('  每个clip平均样本数: %.1f\n', mean(clipStats.GroupCount));
    fprintf('  最少样本clip: %d个样本\n', min(clipStats.GroupCount));
    fprintf('  最多样本clip: %d个样本\n', max(clipStats.GroupCount));
end
if height(labelSummary) < 2
    error('数据集中至少需要 white / yellow 两个类别。');
end

%% 3. Clip 级划分训练 / 验证集 ------------------------------------------------
[trainMask, valMask] = split_by_clip(dataTable, trainRatio, rngSeed);

% 确保训练 / 验证都包含全部类别
[trainMask, valMask] = ensure_class_presence(dataTable, trainMask, valMask);

trainTable = dataTable(trainMask, :);
valTable   = dataTable(valMask, :);

if isempty(trainTable) || isempty(valTable)
    error('训练集或验证集划分失败，请检查数据集。');
end

fprintf('[训练] Clip 级划分完成：训练 clips=%d，验证 clips=%d\n', ...
    numel(unique(trainTable.clip)), numel(unique(valTable.clip)));

trainSummary = groupsummary(trainTable, 'label');
valSummary   = groupsummary(valTable,   'label');

disp('[训练] 训练集类别统计:');
disp(trainSummary);
disp('[训练] 验证集类别统计:');
disp(valSummary);

%% 4. 训练集过采样（缓和类别不平衡） ------------------------------------------
[trainFiles, trainLabels] = oversample_training_data(trainTable, maxOversampleFactor, rngSeed);

trainLabels = categorical(trainLabels);
valLabels   = categorical(valTable.label);

fprintf('[训练] 过采样后训练集样本数: %d\n', numel(trainFiles));
trainCounts = countcats(trainLabels);
valCounts   = countcats(valLabels);
disp('[训练] 过采样后训练集类别分布:');
disp(array2table(trainCounts', 'VariableNames', cellstr(categories(trainLabels))));
disp('[训练] 验证集类别分布:');
disp(array2table(valCounts', 'VariableNames', cellstr(categories(valLabels))));

%% 5. 建立 imageDatastore -----------------------------------------------------
imdsTrain = imageDatastore(trainFiles, 'Labels', trainLabels);
imdsVal   = imageDatastore(valTable.file, 'Labels', valLabels);

inputSize = [128, 128, 3];

augmenter = imageDataAugmenter( ...
    'RandXReflection', true, ...          %左右翻转
    'RandRotation', [-4, 4], ...          %轻微旋转（模拟车辆颠簸）
    'RandXTranslation', [-12, 12], ...    %平移
    'RandYTranslation', [-12, 12], ...
    'RandXScale', [0.95, 1.08], ...       %缩放（模拟距离变化）
    'RandYScale', [0.95, 1.08]);

augimdsTrain = augmentedImageDatastore(inputSize(1:2), imdsTrain, ...
    'DataAugmentation', augmenter);
augimdsVal   = augmentedImageDatastore(inputSize(1:2), imdsVal);

%% 6. 定义 CNN 网络 -----------------------------------------------------------
classNames = categories(imdsTrain.Labels);
numClasses = numel(classNames);

layers = [
    imageInputLayer(inputSize, 'Name', 'input', 'Normalization', 'zscore')         % 输入层

    convolution2dLayer(3, 32, 'Padding', 'same', 'Stride', 1, 'Name', 'conv_1')    % 32个卷积核
    batchNormalizationLayer('Name', 'bn_1')                                        % 批归一化 (加速收敛)
    reluLayer('Name', 'relu_1')                                                    % 激活函数
    % 特征提取块 1 (浅层特征：边缘、颜色)
    convolution2dLayer(3, 32, 'Padding', 'same', 'Stride', 1, 'Name', 'conv_1b')
    batchNormalizationLayer('Name', 'bn_1b')
    reluLayer('Name', 'relu_1b')
    maxPooling2dLayer(2, 'Stride', 2, 'Name', 'pool_1')

    convolution2dLayer(3, 64, 'Padding', 'same', 'Stride', 1, 'Name', 'conv_2')
    batchNormalizationLayer('Name', 'bn_2')
    reluLayer('Name', 'relu_2')

    convolution2dLayer(3, 64, 'Padding', 'same', 'Stride', 1, 'Name', 'conv_2b')
    batchNormalizationLayer('Name', 'bn_2b')
    reluLayer('Name', 'relu_2b')
    maxPooling2dLayer(2, 'Stride', 2, 'Name', 'pool_2')

    convolution2dLayer(3, 96, 'Padding', 'same', 'Stride', 1, 'Name', 'conv_3')
    batchNormalizationLayer('Name', 'bn_3')
    reluLayer('Name', 'relu_3')

    convolution2dLayer(3, 128, 'Padding', 'same', 'Stride', 1, 'Name', 'conv_3b')
    batchNormalizationLayer('Name', 'bn_3b')
    reluLayer('Name', 'relu_3b')
    averagePooling2dLayer(4, 'Name', 'avgpool')

    dropoutLayer(0.4, 'Name', 'dropout')                                           % 随机失活 (防止过拟合)
    fullyConnectedLayer(numClasses, 'Name', 'fc')                                  % 全连接层 (分类)
    softmaxLayer('Name', 'softmax')                                                % 输出概率
    classificationLayer('Name', 'output')
];

%% 7. 训练选项 ----------------------------------------------------------------
miniBatchSize = 32;
validationFrequency = max(1, floor(numel(imdsTrain.Files) / miniBatchSize));

if canUseGPU
    execEnv = 'gpu';
else
    execEnv = 'auto';
end

options = trainingOptions('adam', ...
    'InitialLearnRate', 1e-3, ...
    'MiniBatchSize', miniBatchSize, ...
    'MaxEpochs', 40, ...
    'Shuffle', 'every-epoch', ...
    'ValidationData', augimdsVal, ...
    'ValidationFrequency', validationFrequency, ...
    'ValidationPatience', 5, ...
    'LearnRateSchedule', 'piecewise', ...
    'LearnRateDropFactor', 0.5, ...
    'LearnRateDropPeriod', 8, ...
    'GradientThreshold', 5, ...
    'L2Regularization', 1e-4, ...
    'ExecutionEnvironment', execEnv, ...
    'Verbose', true, ...
    'VerboseFrequency', max(1, floor(validationFrequency/2)), ...
    'Plots', 'training-progress');
% 添加网络结构检查
if debugMode
    fprintf('\n[DEBUG] 网络结构信息:\n');
    fprintf('  输入尺寸: %dx%dx%d\n', inputSize);
    fprintf('  网络层数: %d\n', numel(layers));
    fprintf('  类别数: %d (%s)\n', numClasses, strjoin(classNames, ', '));
    
    % 检查数据增强
    fprintf('\n[DEBUG] 数据增强设置:\n');
    fprintf('  随机翻转: 是\n');
    fprintf('  随机旋转: [-4, 4]度\n');
    fprintf('  随机平移: X[-12,12], Y[-12,12]\n');
    fprintf('  随机缩放: [0.95, 1.08]\n');
    
    % 预览增强后的图像
    fprintf('\n[DEBUG] 预览数据增强效果...\n');
    try
        preview = preview(augimdsTrain);
        figure('Name', '数据增强预览');
        montage(preview.input);
        title('增强后的训练样本');
    catch
        fprintf('  (预览失败，跳过)\n');
    end
end
%% 8. 开始训练 -----------------------------------------------------------------
fprintf('[训练] 开始训练神经网络...\n');
laneColorNet = trainNetwork(augimdsTrain, layers, options);

%% 9. 验证集评估 ---------------------------------------------------------------
fprintf('[训练] 训练完成，开始评估验证集...\n');
[validationPred, scores] = classify(laneColorNet, augimdsVal);
valLabels = imdsVal.Labels;
accuracy = mean(validationPred == valLabels);
if isa(scores, 'gpuArray'); scores = gather(scores); end
if iscell(scores)
    try
        scoreMatrix = cell2mat(scores);
    catch
        scoreMatrix = cell2mat(scores');
    end
else
    scoreMatrix = double(scores);
end
[~, maxIdx] = max(scoreMatrix, [], 2);
maxScores = scoreMatrix(sub2ind(size(scoreMatrix), (1:size(scoreMatrix,1))', maxIdx));
fprintf('[训练] 验证集准确率: %.2f%%\n', accuracy * 100);
% 添加详细的分类评估
if debugMode
    fprintf('\n[DEBUG] 详细分类结果:\n');
    
    % 计算每个类别的准确率
    for i = 1:numClasses
        className = classNames{i};
        classMask = valLabels == className;
        if any(classMask)
            classAccuracy = mean(validationPred(classMask) == valLabels(classMask));
            fprintf('  %s 准确率: %.2f%% (%d个样本)\n', ...
                className, classAccuracy*100, sum(classMask));
        end
    end
    
    % 分析错误分类
    misclassified = find(validationPred ~= valLabels);
    if ~isempty(misclassified)
        fprintf('\n[DEBUG] 错误分类分析 (前10个):\n');
        for i = 1:min(10, numel(misclassified))
            idx = misclassified(i);
            fprintf('  样本%d: 真实=%s, 预测=%s, 置信度=%.3f\n', ...
                idx, char(valLabels(idx)), char(validationPred(idx)), ...
                maxScores(idx));
        end
        
        % 统计错误类型
        fprintf('\n[DEBUG] 错误类型统计:\n');
        for i = 1:numClasses
            for j = 1:numClasses
                if i ~= j
                    errorCount = sum(valLabels == classNames{i} & validationPred == classNames{j});
                    if errorCount > 0
                        fprintf('  %s -> %s: %d次\n', classNames{i}, classNames{j}, errorCount);
                    end
                end
            end
        end
    end
    
    % 置信度分析
    fprintf('\n[DEBUG] 置信度分析:\n');
    fprintf('  平均置信度: %.3f\n', mean(maxScores));
    fprintf('  最低置信度: %.3f\n', min(maxScores));
    fprintf('  最高置信度: %.3f\n', max(maxScores));
    
    % 低置信度样本
    lowConfIdx = find(maxScores < 0.8);
    if ~isempty(lowConfIdx)
        fprintf('  低置信度(<0.8)样本数: %d (%.1f%%)\n', ...
            numel(lowConfIdx), numel(lowConfIdx)/numel(maxScores)*100);
    end
end
if isa(scores, 'gpuArray'); scores = gather(scores); end
if iscell(scores)
    try
        scoreMatrix = cell2mat(scores);
    catch
        scoreMatrix = cell2mat(scores');
    end
else
    scoreMatrix = double(scores);
end

[~, maxIdx] = max(scoreMatrix, [], 2);
maxScores = scoreMatrix(sub2ind(size(scoreMatrix), (1:size(scoreMatrix,1))', maxIdx));
fprintf('[训练] 验证集平均置信度: %.3f\n', mean(maxScores));

try
    figure; confusionchart(valLabels, validationPred);
    title('Validation Confusion Matrix');
catch
    warning('绘制混淆矩阵失败（可能缺少 Statistics Toolbox），忽略。');
end

%% 10. 模型保存 ---------------------------------------------------------------
confidenceStats = struct('valMeanConfidence', mean(maxScores), ...
                         'valMinConfidence', min(maxScores), ...
                         'valMaxConfidence', max(maxScores));

laneClassNames = classNames;
laneNetInputSize = laneColorNet.Layers(1).InputSize;

% 添加模型测试验证
if debugMode
    fprintf('\n[DEBUG] 测试已训练模型...\n');
    
    % 随机选择几个验证样本进行测试
    testIndices = randperm(numel(imdsVal.Files), min(5, numel(imdsVal.Files)));
    
    for i = 1:numel(testIndices)
        idx = testIndices(i);
        testImg = readimage(imdsVal, idx);
        testImg = imresize(testImg, inputSize(1:2));
        
        [pred, scores] = classify(laneColorNet, testImg);
        
        fprintf('  测试样本%d:\n', i);
        fprintf('    文件: %s\n', imdsVal.Files{idx});
        fprintf('    真实标签: %s\n', char(imdsVal.Labels(idx)));
        fprintf('    预测结果: %s (置信度: %.3f)\n', char(pred), max(scores));
        fprintf('    所有分数: %s\n', mat2str(scores, 3));
    end
end

modelPath = fullfile(modelDir, 'trainedLaneNet.mat');
save(modelPath, 'laneColorNet', 'laneClassNames', 'laneNetInputSize', 'confidenceStats');


fprintf('[训练] 模型已保存：%s\n', modelPath);
fprintf('[训练] 训练流程完成。\n');

%% ======================= 辅助函数 ==========================================
function clipIDs = extract_clip_id_list(fileList)
    clipIDs = cell(numel(fileList), 1);
    for i = 1:numel(fileList)
        [~, name] = fileparts(fileList{i});
        parts = strsplit(name, '_lane');
        clipIDs{i} = parts{1};
    end
end

function [trainMask, valMask] = split_by_clip(dataTable, trainRatio, seed)
    uniqueClips = unique(dataTable.clip);
    rng(seed);
    perm = randperm(numel(uniqueClips));
    numTrainClips = max(1, round(trainRatio * numel(uniqueClips)));
    trainClips = uniqueClips(perm(1:numTrainClips));
    trainMask = ismember(dataTable.clip, trainClips);
    valMask   = ~trainMask;
    if ~any(valMask)
        valMask = ~valMask;
    end
end

function [trainMask, valMask] = ensure_class_presence(dataTable, trainMask, valMask)
    labels = categories(dataTable.label);
    for i = 1:numel(labels)
        label = labels{i};
        inTrain = (trainMask & dataTable.label == label);
        inVal   = (valMask   & dataTable.label == label);

        if ~any(inTrain)
            error('训练集中缺少类别：%s，请检查数据。', label);
        end
        if ~any(inVal)
            candidateClips = unique(dataTable.clip(trainMask & dataTable.label == label));
            if isempty(candidateClips)
                warning('无法在训练集中找到类别 %s 的 clip，验证集中仍缺失。', label);
                continue;
            end
            clipToMove = candidateClips{1};
            moveMask = strcmp(dataTable.clip, clipToMove);
            trainMask(moveMask) = false;
            valMask(moveMask)   = true;
        end
    end

    if ~any(trainMask)
        error('调整后训练集为空，请减少移动的 clip 数量。');
    end
    if ~any(valMask)
        error('调整后验证集为空，请增加验证 clip 数量。');
    end
end

function [trainFiles, trainLabels] = oversample_training_data(trainTable, maxFactor, seed)
    rng(seed);
    
    files  = trainTable.file;
    labels = trainTable.label;
    
    labelCategories = categories(labels);
    counts = zeros(numel(labelCategories), 1);
    for i = 1:numel(labelCategories)
        counts(i) = sum(labels == labelCategories{i});
    end
    
    % 平衡策略
    maxCount = max(counts);
    minCount = min(counts);
    
    % 目标：让少数类达到多数类的80%，避免完全平衡
    targetRatio = 0.80;
    
    % 添加调试输出
    fprintf('\n[DEBUG-过采样] 原始类别分布:\n');
    for i = 1:numel(labelCategories)
        fprintf('  %s: %d 样本\n', labelCategories{i}, counts(i));
    end
    fprintf('  最大/最小比例: %.2f\n', maxCount/max(minCount,1));
    
    trainFiles = files;
    trainLabels = labels;
    
    for i = 1:numel(labelCategories)
        labelStr = labelCategories{i};
        currentCount = counts(i);
        
        if currentCount < maxCount
            % 计算需要增加的样本数
            targetCount = round(maxCount * targetRatio);
            needed = max(0, targetCount - currentCount);
            
            if needed > 0
                currentMask = (labels == labelStr);
                currentFiles = files(currentMask);
                
                % 重复采样
                idx = randi(currentCount, needed, 1);
                extraFiles = currentFiles(idx);
                extraLabels = repmat(categorical({labelStr}), needed, 1);
                
                trainFiles = [trainFiles; extraFiles];
                trainLabels = [trainLabels; extraLabels];
                
                fprintf('类别 %s: %d -> %d (增加 %d 样本, 复制率 %.1fx)\n', ...
                    labelStr, currentCount, currentCount + needed, needed, ...
                    (currentCount + needed) / currentCount);
            end
        end
    end
    
    % 随机打乱
    shuffleIdx = randperm(numel(trainFiles));
    trainFiles = trainFiles(shuffleIdx);
    trainLabels = trainLabels(shuffleIdx);
    
    % 调试：检查过采样后的分布
    fprintf('\n[DEBUG-过采样] 最终分布:\n');
    finalCounts = countcats(categorical(trainLabels));
    finalCategories = categories(categorical(trainLabels));
    for i = 1:numel(finalCategories)
        fprintf('  %s: %d 样本\n', finalCategories{i}, finalCounts(i));
    end
    fprintf('  最终比例: %.2f\n', max(finalCounts)/min(finalCounts));
end

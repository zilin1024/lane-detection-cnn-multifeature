
% Script: prepare_lane_patch_dataset.m


clear; clc;
projectRoot = fileparts(fileparts(mfilename('fullpath')));

%% ======================= 配置参数 =========================================
config.baseDir            = fullfile(projectRoot, 'data', 'TUSimple', 'train_set');
config.labelFiles         = {'label_data_0313.json', 'label_data_0531.json', ...
                             'label_data_0601.json', 'label_data_0530.json'};
config.patchSize          = [128, 128];
config.margin             = 36;
config.minValidPoints     = 12;
config.maskDilateRadius   = 4;
config.minMaskPixels      = 220;
config.maxSamplesPerClass = 6000;
config.visualizeEveryN    = 250;   
config.randomSeed         = 2025;

% 颜色阈值配置
% 颜色阈值配置
config.colorThresholds = struct( ...
    'whiteMaxMeanS',       0.35, ...
    'whiteMaxMedianS',     0.30, ...
    'whiteMinMeanV',       0.40, ...
    'whiteMinMedianV',     0.42, ...
    'yellowHueRange',      [0.08, 0.35], ...
    'yellowMinMeanS',      0.18, ...
    'yellowMinMedianS',    0.15, ...
    'yellowMinMeanV',      0.35, ...
    'yellowMinMedianV',    0.38);



config.outputDir          = fullfile(projectRoot, 'data', 'lane_patches');
config.statsFile          = fullfile(config.outputDir, 'lane_patch_stats.csv');
config.debugMode          = true;  % 开启调试模式
config.debugSampleEvery   = 100;   % 每100个样本输出一次调试信息
%% ======================= 输出目录初始化 ====================================
rng(config.randomSeed);

if ~exist(config.outputDir, 'dir')
    mkdir(config.outputDir);
end
whiteDir  = fullfile(config.outputDir, 'white');
yellowDir = fullfile(config.outputDir, 'yellow');
if ~exist(whiteDir, 'dir');  mkdir(whiteDir);  end
if ~exist(yellowDir, 'dir'); mkdir(yellowDir); end

fprintf('[准备数据] 输出目录：%s\n', config.outputDir);

%% ======================= 计数与统计初始化 =================================
sampleCounters = struct('white', 0, 'yellow', 0);
skipCounters = struct('invalidLane', 0, 'maskTooSmall', 0, ...
                      'colorUndefined', 0, 'missingImage', 0, ...
                      'jsonParseError', 0, 'maxQuotaReached', 0);

statsRecords = cell(0, 20);
debugColorStats = struct();
debugColorStats.allH = [];
debugColorStats.allS = [];
debugColorStats.allV = [];
debugColorStats.undefinedSamples = [];
debugColorStats.whiteAccepted = [];
debugColorStats.yellowAccepted = [];
%% ======================= 遍历 JSON 标注 ===================================
for fileIdx = 1:numel(config.labelFiles)
    labelFile = config.labelFiles{fileIdx};
    labelPath = fullfile(config.baseDir, labelFile);
    if ~exist(labelPath, 'file')
        fprintf('[警告] 未找到标注文件：%s，跳过。\n', labelPath);
        continue;
    end

    fprintf('[准备数据] 处理标注文件：%s\n', labelFile);
    fid = fopen(labelPath, 'r');
    if fid == -1
        warning('无法打开标注文件：%s', labelPath);
        continue;
    end

    lineIdx = 0;
    while true
        rawLine = fgetl(fid);
        if ~ischar(rawLine)
            break;
        end
        lineIdx = lineIdx + 1;

        rawLine = strtrim(rawLine);
        if isempty(rawLine); continue; end

        try
            data = jsondecode(rawLine);
        catch ME
            skipCounters.jsonParseError = skipCounters.jsonParseError + 1;
            if skipCounters.jsonParseError <= 5
                warning('JSON 解析失败（%s，第 %d 行）：%s', labelFile, lineIdx, ME.message);
            end
            continue;
        end

        imgRelPath = strrep(data.raw_file, '/', filesep);
        imgPath = fullfile(config.baseDir, imgRelPath);
        if ~exist(imgPath, 'file')
            skipCounters.missingImage = skipCounters.missingImage + 1;
            if skipCounters.missingImage <= 5
                warning('缺少图像文件：%s', imgPath);
            end
            continue;
        end

        try
            imgRGB = imread(imgPath);
        catch ME
            skipCounters.missingImage = skipCounters.missingImage + 1;
            if skipCounters.missingImage <= 5
                warning('读取图像失败：%s (%s)', imgPath, ME.message);
            end
            continue;
        end
        [imgH, imgW, ~] = size(imgRGB);

        hSamples = double(data.h_samples(:));
        if iscell(data.lanes)
            numLanes = numel(data.lanes);
        else
            numLanes = size(data.lanes, 1);
        end

        for laneIdx = 1:numLanes
            if iscell(data.lanes)
                laneArray = data.lanes{laneIdx};
            else
                laneArray = data.lanes(laneIdx, :);
            end
            laneX = double(laneArray(:));

            validMask = laneX >= 0;
            if nnz(validMask) < config.minValidPoints
                skipCounters.invalidLane = skipCounters.invalidLane + 1;
                continue;
            end

            yVals = hSamples(validMask);
            xVals = laneX(validMask);
            lanePoints = [xVals, yVals];

            lanePoints(:,1) = min(max(round(lanePoints(:,1)), 1), imgW);
            lanePoints(:,2) = min(max(round(lanePoints(:,2)), 1), imgH);

            [laneMask, maskStats] = create_lane_mask_from_points(lanePoints, [imgH, imgW], config.maskDilateRadius);
            if maskStats.pixelCount < config.minMaskPixels
                skipCounters.maskTooSmall = skipCounters.maskTooSmall + 1;
                continue;
            end

            [patchResized, rawPatch, rawMask] = build_lane_patch_from_mask( ...
                imgRGB, laneMask, config.patchSize, config.margin);

            if isempty(patchResized) || isempty(rawMask) || nnz(rawMask) < config.minMaskPixels/2
                skipCounters.maskTooSmall = skipCounters.maskTooSmall + 1;
                continue;
            end

            colorStats = compute_lane_color_stats(rawPatch, rawMask);
            laneLabel = auto_label_lane_patch(colorStats, config.colorThresholds);

            if isempty(laneLabel)
                skipCounters.colorUndefined = skipCounters.colorUndefined + 1;
                continue;
            end

            if sampleCounters.(laneLabel) >= config.maxSamplesPerClass
                skipCounters.maxQuotaReached = skipCounters.maxQuotaReached + 1;
                
                % 每处理500个样本输出一次统计
                total_processed = sum(struct2array(sampleCounters)) + sum(struct2array(skipCounters));
                if mod(total_processed, 500) == 0 && total_processed > 0
                    fprintf('\n[进度统计] 已处理 %d 个样本:\n', total_processed);
                    fprintf('  成功: White=%d, Yellow=%d\n', sampleCounters.white, sampleCounters.yellow);
                    fprintf('  跳过: 无效=%d, 过小=%d, 未识别=%d, 达上限=%d\n', ...
                        skipCounters.invalidLane, skipCounters.maskTooSmall, ...
                        skipCounters.colorUndefined, skipCounters.maxQuotaReached);
                    
                    % 输出白线/黄线比例
                    if sampleCounters.white + sampleCounters.yellow > 0
                        white_ratio = sampleCounters.white / (sampleCounters.white + sampleCounters.yellow);
                        fprintf('  白线比例: %.1f%%\n', white_ratio * 100);
                    end
                    
                    % 输出未识别率
                    if total_processed > 0
                        undefined_ratio = skipCounters.colorUndefined / total_processed;
                        fprintf('  未识别率: %.1f%%\n', undefined_ratio * 100);
                    end
                    fprintf('\n');
                end
                
                continue;
            end


            sampleCounters.(laneLabel) = sampleCounters.(laneLabel) + 1;
            savedIdx = sampleCounters.(laneLabel);

            clipName = extract_clip_name(data.raw_file);
            fileTag  = sprintf('%s_lane%d_%05d', clipName, laneIdx, savedIdx);
            outPath = fullfile(config.outputDir, laneLabel, [fileTag, '.png']);
            imwrite(patchResized, outPath);

            statsRecords(end+1, :) = { ...
                labelFile, clipName, laneIdx, laneLabel, ...
                colorStats.meanH, colorStats.medianH, colorStats.stdH, ...
                colorStats.meanS, colorStats.medianS, colorStats.stdS, ...
                colorStats.meanV, colorStats.medianV, colorStats.stdV, ...
                maskStats.pixelCount, maskStats.bbox(1), maskStats.bbox(2), ...
                maskStats.bbox(3), maskStats.bbox(4), savedIdx, outPath};

            if config.visualizeEveryN > 0 ...
               && mod(sum(struct2array(sampleCounters)), config.visualizeEveryN) == 0
                visualize_lane_patch(imgRGB, laneMask, rawPatch, patchResized, ...
                    laneLabel, clipName, laneIdx, colorStats);
            end
        end
    end
    fclose(fid);
end

%% ======================= 统计信息输出 ======================================
fprintf('\n[准备数据] 完成！\n');
fprintf('  White 样本数：%d\n', sampleCounters.white);
fprintf('  Yellow 样本数：%d\n', sampleCounters.yellow);
fprintf('  总样本数：%d\n', sampleCounters.white + sampleCounters.yellow);
fprintf('  跳过（无效车道/点太少）：%d\n', skipCounters.invalidLane);
fprintf('  跳过（掩膜过小）：%d\n', skipCounters.maskTooSmall);
fprintf('  跳过（颜色未识别）：%d\n', skipCounters.colorUndefined);
fprintf('  跳过（图像缺失/读取失败）：%d\n', skipCounters.missingImage);
fprintf('  跳过（JSON 解析失败）：%d\n', skipCounters.jsonParseError);
fprintf('  跳过（达类别上限）：%d\n', skipCounters.maxQuotaReached);
% 在输出最终统计前，添加颜色分布分析
if exist('undefinedStats', 'var') && ~isempty(undefinedStats)
    fprintf('\n[颜色分布分析] 未识别样本 (总计: %d)\n', size(undefinedStats, 1));
    fprintf('  H范围: [%.3f, %.3f], 均值: %.3f\n', ...
        min(undefinedStats(:,1)), max(undefinedStats(:,1)), mean(undefinedStats(:,1)));
    fprintf('  S范围: [%.3f, %.3f], 均值: %.3f\n', ...
        min(undefinedStats(:,3)), max(undefinedStats(:,3)), mean(undefinedStats(:,3)));
    fprintf('  V范围: [%.3f, %.3f], 均值: %.3f\n', ...
        min(undefinedStats(:,5)), max(undefinedStats(:,5)), mean(undefinedStats(:,5)));
    
    % 保存未识别样本的统计数据供后续分析
    save('undefined_color_stats.mat', 'undefinedStats');
    fprintf('  未识别样本统计已保存至: undefined_color_stats.mat\n');
end

fprintf('\n[准备数据] 完成！\n');

fprintf('输出目录：%s\n', config.outputDir);

if ~isempty(statsRecords)
    statsTable = cell2table(statsRecords, 'VariableNames', { ...
        'label_file','clip_name','lane_index','lane_label', ...
        'mean_H','median_H','std_H','mean_S','median_S','std_S', ...
        'mean_V','median_V','std_V','lane_pixel_count', ...
        'bbox_x','bbox_y','bbox_w','bbox_h','saved_index','file_path'});
    writetable(statsTable, config.statsFile, 'WriteMode', 'overwrite');
    fprintf('统计信息已保存至：%s\n', config.statsFile);
else
    warning('未生成任何样本，统计表未写出。');
end

%% ======================= 辅助函数 ==========================================
function clipName = extract_clip_name(rawFile)
    parts = strsplit(strrep(rawFile, '\', '/'), '/');
    if numel(parts) >= 3
        clipName = strjoin(parts(end-2:end-1), '_');
    else
        clipName = parts{end};
    end
    clipName = strrep(clipName, '.', '_');
end

function [laneMask, stats] = create_lane_mask_from_points(points, imgSize, dilateRadius)
    imgH = imgSize(1); imgW = imgSize(2);
    laneMask = false(imgH, imgW);

    numPts = size(points, 1);
    if numPts == 0
        stats = struct('pixelCount', 0, 'bbox', [0,0,0,0]);
        return;
    end

    for i = 1:numPts
        x = points(i,1);
        y = points(i,2);
        if x >= 1 && x <= imgW && y >= 1 && y <= imgH
            laneMask(y, x) = true;
        end
    end

    for i = 1:numPts-1
        p1 = points(i,:);
        p2 = points(i+1,:);
        [lineX, lineY] = bresenham_line(p1(1), p1(2), p2(1), p2(2));
        valid = lineX >= 1 & lineX <= imgW & lineY >= 1 & lineY <= imgH;
        idx = sub2ind([imgH, imgW], lineY(valid), lineX(valid));
        laneMask(idx) = true;
    end

    se = strel('disk', dilateRadius);
    laneMask = imdilate(laneMask, se);
    laneMask = imfill(laneMask, 'holes');
    laneMask = bwareaopen(laneMask, 80);

    stats.pixelCount = nnz(laneMask);
    statsProps = regionprops(laneMask, 'BoundingBox');

    if isempty(statsProps)
        stats.bbox = [0 0 0 0];
    else
        stats.bbox = statsProps(1).BoundingBox;
    end
end

function [patchResized, rawPatch, rawMask] = build_lane_patch_from_mask(imgRGB, laneMask, patchSize, margin)
    [imgH, imgW, ~] = size(imgRGB);
    stats = regionprops(laneMask, 'BoundingBox');
    if isempty(stats)
        patchResized = [];
        rawPatch = [];
        rawMask = [];
        return;
    end
    bbox = stats(1).BoundingBox;
    minX = max(floor(bbox(1)) - margin, 1);
    minY = max(floor(bbox(2)) - margin, 1);
    maxX = min(ceil(bbox(1) + bbox(3)) + margin, imgW);
    maxY = min(ceil(bbox(2) + bbox(4)) + margin, imgH);

    if (maxX - minX) < 8 || (maxY - minY) < 8
        patchResized = [];
        rawPatch = [];
        rawMask = [];
        return;
    end
    rect = [minX, minY, maxX-minX, maxY-minY];
    rawPatch = imcrop(imgRGB, rect);
    rawMask  = imcrop(laneMask, rect);
    rawMask  = rawMask > 0;

    if isempty(rawMask) || nnz(rawMask) < 30
        patchResized = [];
        rawPatch = [];
        rawMask = [];
        return;
    end

    mask3 = repmat(rawMask, [1 1 3]);
    rawPatch(~mask3) = 0;

    patchResized = im2uint8(imresize(rawPatch, patchSize, 'bicubic'));
end

function colorStats = compute_lane_color_stats(rawPatch, rawMask)
    rawMask = rawMask > 0;

    hsvPatch = rgb2hsv(im2double(rawPatch));
    H = hsvPatch(:,:,1);
    S = hsvPatch(:,:,2);
    V = hsvPatch(:,:,3);

    laneH = H(rawMask);
    laneS = S(rawMask);
    laneV = V(rawMask);

    colorStats.meanH    = mean(laneH);
    colorStats.medianH  = median(laneH);
    colorStats.stdH     = std(laneH);

    colorStats.meanS    = mean(laneS);
    colorStats.medianS  = median(laneS);
    colorStats.stdS     = std(laneS);

    colorStats.meanV    = mean(laneV);
    colorStats.medianV  = median(laneV);
    colorStats.stdV     = std(laneV);
    
    % 添加调试信息
    colorStats.pixelCount = numel(laneH);  % 添加像素数量统计
end

function laneLabel = auto_label_lane_patch(colorStats, thresholds)
    persistent undefinedStats;
    persistent sampleCount;  % 添加样本计数器
    
    if isempty(undefinedStats)
        undefinedStats = [];
        sampleCount = 0;
    end
    
    sampleCount = sampleCount + 1;

    % 白线判断
    isWhite = (colorStats.meanS   <= thresholds.whiteMaxMeanS) && ...
              (colorStats.medianS <= thresholds.whiteMaxMedianS) && ...
              (colorStats.meanV   >= thresholds.whiteMinMeanV) && ...
              (colorStats.medianV >= thresholds.whiteMinMedianV);

    % 黄线判断
    hueRange = thresholds.yellowHueRange;
    meanH_ok = (colorStats.meanH   >= hueRange(1)) && (colorStats.meanH   <= hueRange(2));
    medH_ok  = (colorStats.medianH >= hueRange(1)) && (colorStats.medianH <= hueRange(2));
    sat_ok   = (colorStats.meanS   >= thresholds.yellowMinMeanS) && ...
               (colorStats.medianS >= thresholds.yellowMinMedianS);
    bright_ok = (colorStats.meanV >= thresholds.yellowMinMeanV && ...
                 colorStats.medianV >= thresholds.yellowMinMedianV);
    sat_limit = (colorStats.meanS <= 0.70) && (colorStats.medianS <= 0.72);

    isYellow = meanH_ok && medH_ok && sat_ok && bright_ok && sat_limit;

    % 低光黄线判断
    if ~isYellow
        lowLightYellow = (colorStats.meanS >= 0.15) && (colorStats.medianS >= 0.16) && ...
                         (colorStats.meanV >= 0.28) && (colorStats.medianV >= 0.32) && ...
                         meanH_ok && medH_ok && sat_limit;

        if lowLightYellow && ~isWhite
            laneLabel = 'yellow';
            
            % 调试输出
            if mod(sampleCount, 50) == 0
                fprintf('[DEBUG-低光黄线] 样本#%d: H=%.3f/%.3f, S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                    sampleCount, colorStats.meanH, colorStats.medianH, ...
                    colorStats.meanS, colorStats.medianS, ...
                    colorStats.meanV, colorStats.medianV);
            end
            return;
        end
    end
    % 在低光黄线判断后，isWhite判断前添加：
    % 灰色/暗白线判断（针对阴影下的白线）
    if ~isWhite && ~isYellow
        grayWhite = (colorStats.meanS <= 0.15) && (colorStats.medianS <= 0.13) && ...
                    (colorStats.meanV >= 0.35) && (colorStats.meanV <= 0.50) && ...
                    (colorStats.medianV >= 0.35) && (colorStats.medianV <= 0.48);
        
        if grayWhite
            laneLabel = 'white';
            if mod(sampleCount, 100) == 0
                fprintf('[DEBUG-灰白线] 样本#%d: S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                    sampleCount, colorStats.meanS, colorStats.medianS, ...
                    colorStats.meanV, colorStats.medianV);
            end
            return;
        end
    end

    if isWhite && ~isYellow
        laneLabel = 'white';
        % 调试输出
        if mod(sampleCount, 100) == 0
            fprintf('[DEBUG-白线] 样本#%d: S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                sampleCount, colorStats.meanS, colorStats.medianS, ...
                colorStats.meanV, colorStats.medianV);
        end
    elseif isYellow && ~isWhite
        laneLabel = 'yellow';
        % 调试输出
        if mod(sampleCount, 20) == 0  % 黄线较少，更频繁输出
            fprintf('[DEBUG-黄线] 样本#%d: H=%.3f/%.3f, S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                sampleCount, colorStats.meanH, colorStats.medianH, ...
                colorStats.meanS, colorStats.medianS, ...
                colorStats.meanV, colorStats.medianV);
        end
         % 边缘案例1：接近白线但V值稍低
    elseif (colorStats.meanS <= 0.20) && (colorStats.medianS <= 0.18) && ...
           (colorStats.meanV >= 0.38) && (colorStats.medianV >= 0.40)
        laneLabel = 'white';
        if mod(sampleCount, 50) == 0
            fprintf('[DEBUG-边缘白线] 样本#%d: S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                sampleCount, colorStats.meanS, colorStats.medianS, ...
                colorStats.meanV, colorStats.medianV);
        end
    % 边缘案例2：低饱和度黄线
    elseif (colorStats.meanH >= 0.08) && (colorStats.meanH <= 0.35) && ...
           (colorStats.medianH >= 0.08) && (colorStats.medianH <= 0.35) && ...
           (colorStats.meanS >= 0.15) && (colorStats.meanV >= 0.30)
        laneLabel = 'yellow';
        if mod(sampleCount, 50) == 0
            fprintf('[DEBUG-边缘黄线] 样本#%d: H=%.3f/%.3f, S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                sampleCount, colorStats.meanH, colorStats.medianH, ...
                colorStats.meanS, colorStats.medianS, ...
                colorStats.meanV, colorStats.medianV);
        end
    else
        laneLabel = '';
        undefinedStats = [undefinedStats; colorStats.meanH, colorStats.medianH, ...
                          colorStats.meanS, colorStats.medianS, ...
                          colorStats.meanV, colorStats.medianV];
        assignin('base', 'undefinedStats', undefinedStats);
        
        % 调试输出未识别样本
        if mod(size(undefinedStats,1), 100) == 0
            fprintf('\n[DEBUG-未识别] 已累计 %d 个未识别样本\n', size(undefinedStats,1));
            fprintf('  最近样本: H=%.3f/%.3f, S=%.3f/%.3f, V=%.3f/%.3f\n', ...
                colorStats.meanH, colorStats.medianH, ...
                colorStats.meanS, colorStats.medianS, ...
                colorStats.meanV, colorStats.medianV);
            
            % 输出判断细节
            fprintf('  白线条件失败原因:\n');
            if colorStats.meanS > thresholds.whiteMaxMeanS
                fprintf('    - meanS(%.3f) > 阈值(%.3f)\n', colorStats.meanS, thresholds.whiteMaxMeanS);
            end
            if colorStats.medianS > thresholds.whiteMaxMedianS
                fprintf('    - medianS(%.3f) > 阈值(%.3f)\n', colorStats.medianS, thresholds.whiteMaxMedianS);
            end
            if colorStats.meanV < thresholds.whiteMinMeanV
                fprintf('    - meanV(%.3f) < 阈值(%.3f)\n', colorStats.meanV, thresholds.whiteMinMeanV);
            end
            if colorStats.medianV < thresholds.whiteMinMedianV
                fprintf('    - medianV(%.3f) < 阈值(%.3f)\n', colorStats.medianV, thresholds.whiteMinMedianV);
            end
            
            fprintf('  黄线条件失败原因:\n');
            if ~meanH_ok
                fprintf('    - meanH(%.3f) 不在范围[%.3f, %.3f]\n', ...
                    colorStats.meanH, hueRange(1), hueRange(2));
            end
            if ~medH_ok
                fprintf('    - medianH(%.3f) 不在范围[%.3f, %.3f]\n', ...
                    colorStats.medianH, hueRange(1), hueRange(2));
            end
            if ~sat_ok
                fprintf('    - 饱和度不足: meanS(%.3f)<%.3f 或 medianS(%.3f)<%.3f\n', ...
                    colorStats.meanS, thresholds.yellowMinMeanS, ...
                    colorStats.medianS, thresholds.yellowMinMedianS);
            end
            if ~bright_ok
                fprintf('    - 亮度不足: meanV(%.3f)<%.3f 或 medianV(%.3f)<%.3f\n', ...
                    colorStats.meanV, thresholds.yellowMinMeanV, ...
                    colorStats.medianV, thresholds.yellowMinMedianV);
            end
            fprintf('\n');
        end
    end
end

function visualize_lane_patch(imgRGB, laneMask, rawPatch, patchResized, laneLabel, clipName, laneIdx, colorStats)
    figure(999); clf;
    subplot(2,2,1);
    imshow(imgRGB); hold on;
    contour(laneMask, [0.5 0.5], 'g', 'LineWidth', 2);
    title(sprintf('原图 + 车道掩膜 (%s lane %d)', clipName, laneIdx));

    subplot(2,2,2);
    imshow(laneMask);
    title(sprintf('掩膜 像素=%d', nnz(laneMask)));

    subplot(2,2,3);
    imshow(rawPatch);
    title('裁剪原图块');

    subplot(2,2,4);
    imshow(patchResized);
    title(sprintf('保存图块 (%s)', laneLabel));

    sgtitle(sprintf('H(mean=%.2f, med=%.2f)  S(mean=%.2f, med=%.2f)  V(mean=%.2f, med=%.2f)', ...
        colorStats.meanH, colorStats.medianH, ...
        colorStats.meanS, colorStats.medianS, ...
        colorStats.meanV, colorStats.medianV));
    drawnow;
end

function [line_x, line_y] = bresenham_line(x1, y1, x2, y2)
    dx = abs(x2 - x1);
    dy = abs(y2 - y1);
    steep = dy > dx;
    if steep
        [x1, y1] = deal(y1, x1);
        [x2, y2] = deal(y2, x2);
    end
    if x1 > x2
        [x1, x2] = deal(x2, x1);
        [y1, y2] = deal(y2, y1);
    end
    dx = x2 - x1;
    dy = abs(y2 - y1);
    err = dx / 2;
    ystep = (y1 < y2) * 2 - 1;
    y = y1;
    line_x = zeros(1, dx+1);
    line_y = zeros(1, dx+1);
    idx = 1;
    for x = x1:x2
        if steep
            line_x(idx) = y; line_y(idx) = x;
        else
            line_x(idx) = x; line_y(idx) = y;
        end
        err = err - dy;
        if err < 0
            y = y + ystep;
            err = err + dx;
        end
        idx = idx + 1;
    end
    line_x = round(line_x);
    line_y = round(line_y);
end

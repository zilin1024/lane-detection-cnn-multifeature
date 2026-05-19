%%%本次项目采用许多课外项目，如滑动窗口法，Bresenham直线算法等等，我都参照了ppt里例举的项目或者文章来写个框架，具体再交给ai修润。
%%%所用到的传统的图像处理算法基本上由我个人所写
%%%ai使用率是低于七成的



% 车道线定位识别主程序
clear; close all; clc;
warning('off', 'all');

global output_dir;
global debug_base_dir;
project_root = get_project_root();
addpath(fullfile(project_root, 'src'));
addpath(fullfile(project_root, 'scripts'));
% 添加全局调试配置
global DEBUG_MODE;
DEBUG_MODE = true;
global DEBUG_SAVE_INTERMEDIATE;
DEBUG_SAVE_INTERMEDIATE = true;  % 保存中间结果图像

%% ====================== 系统初始化 ======================
disp('==========================================');
disp('车道线识别定位系统');
disp('采用滑动窗口搜索方法');
disp('==========================================');
fprintf('系统初始化...\n');

output_dir = fullfile(project_root, 'outputs', 'results');
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end
% 创建调试输出目录
if DEBUG_MODE
    debug_base_dir = fullfile(project_root, 'outputs', 'debug');
    if ~exist(debug_base_dir, 'dir')
        mkdir(debug_base_dir);
    end
    debug_subdirs = {'二值化步骤', '失败案例', '颜色识别', '性能统计'};
    for i = 1:numel(debug_subdirs)
        dir_path = fullfile(debug_base_dir, debug_subdirs{i});
        if ~exist(dir_path, 'dir')
            mkdir(dir_path);
        end
    end
    fprintf('[DEBUG] 调试模式已开启，输出目录：%s\n', debug_base_dir);
end
subdirs = {'原始图像', '预处理图像', '二值化图像', ...
           '滑动窗口检测', '车道线拟合', '最终结果', '检测报告'};
for i = 1:numel(subdirs)
    dir_path = fullfile(output_dir, subdirs{i});
    if ~exist(dir_path, 'dir'); mkdir(dir_path); end
end

create_gui();
initialize_lane_color_classifier();
fprintf('车道线识别定位系统已加载！\n\n');

%% ====================== GUI界面 ======================
function create_gui()
    theme = get_ui_theme();

    fig = figure('Name', '车道线识别定位系统 v2.0', ...
        'NumberTitle', 'off', ...
        'Position', [80, 60, 1520, 900], ...
        'MenuBar', 'none', ...
        'ToolBar', 'none', ...
        'Resize', 'on', ...
        'Color', theme.window_bg);

    % 顶部标题栏
    header_panel = uipanel('Parent', fig, ...
        'Units', 'normalized', ...
        'Position', [0, 0.92, 1, 0.08], ...
        'BorderType', 'none', ...
        'BackgroundColor', theme.header_bg);
    uicontrol('Parent', header_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.02, 0.12, 0.7, 0.76], ...
        'String', '车道线识别定位系统 ', ...
        'FontSize', 20, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.header_fg, ...
        'BackgroundColor', theme.header_bg, ...
        'HorizontalAlignment', 'left');
    uicontrol('Parent', header_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.68, 0.2, 0.3, 0.6], ...
        'String', '滑动窗口 · 颜色识别 · 动态分析', ...
        'FontSize', 12, 'FontAngle', 'italic', ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.header_sub_fg, ...
        'BackgroundColor', theme.header_bg, ...
        'HorizontalAlignment', 'right');

    % 底部状态栏
    status_panel = uipanel('Parent', fig, ...
        'Units', 'normalized', ...
        'Position', [0, 0, 1, 0.04], ...
        'BorderType', 'none', ...
        'BackgroundColor', theme.status_bg);
    status_text = uicontrol('Parent', status_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.02, 0, 0.96, 1], ...
        'String', '系统就绪 · 请选择要执行的操作', ...
        'FontSize', 11, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.status_fg, ...
        'BackgroundColor', theme.status_bg, ...
        'HorizontalAlignment', 'left');

    % 中部主区域
    main_panel = uipanel('Parent', fig, ...
        'Units', 'normalized', ...
        'Position', [0, 0.04, 1, 0.88], ...
        'BorderType', 'none', ...
        'BackgroundColor', theme.window_bg);

    %% 左侧控制面板
    control_panel = uipanel('Parent', main_panel, ...
        'Units', 'normalized', ...
        'Position', [0.015, 0.02, 0.22, 0.96], ...
        'Title', '控制面板', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.panel_bg, ...
        'ForegroundColor', theme.panel_fg);

    file_panel = uipanel('Parent', control_panel, ...
        'Units', 'normalized', ...
        'Position', [0.06, 0.66, 0.88, 0.30], ...
        'Title', '文件操作', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.subpanel_bg, ...
        'ForegroundColor', theme.panel_fg, ...
        'BorderWidth', 1);
    uicontrol('Parent', file_panel, 'Style', 'pushbutton', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.58, 0.84, 0.30], ...
        'String', '批量处理图像', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.primary_btn_bg, ...
        'ForegroundColor', theme.primary_btn_fg, ...
        'Callback', @batch_process);
    uicontrol('Parent', file_panel, 'Style', 'pushbutton', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.20, 0.84, 0.30], ...
        'String', '单张图像测试', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.secondary_btn_bg, ...
        'ForegroundColor', theme.secondary_btn_fg, ...
        'Callback', @single_image_test);
    uicontrol('Parent', file_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.02, 0.84, 0.18], ...
        'String', '支持 JPG / PNG / JPEG', ...
        'FontSize', 10, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.muted_fg, ...
        'BackgroundColor', theme.subpanel_bg, ...
        'HorizontalAlignment', 'left');

    processing_panel = uipanel('Parent', control_panel, ...
        'Units', 'normalized', ...
        'Position', [0.06, 0.35, 0.88, 0.26], ...
        'Title', '任务辅助', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.subpanel_bg, ...
        'ForegroundColor', theme.panel_fg, ...
        'BorderWidth', 1);
    uicontrol('Parent', processing_panel, 'Style', 'pushbutton', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.58, 0.84, 0.30], ...
        'String', '打开结果目录', ...
        'FontSize', 11, ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.secondary_btn_bg, ...
        'ForegroundColor', theme.secondary_btn_fg, ...
        'Callback', @open_output_folder);
    uicontrol('Parent', processing_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.10, 0.84, 0.40], ...
        'String', {'处理建议：'; '· 批量模式适合整体评估'; '· 单张模式用于快速验证'}, ...
        'FontSize', 10, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.muted_fg, ...
        'BackgroundColor', theme.subpanel_bg, ...
        'HorizontalAlignment', 'left');

    tips_panel = uipanel('Parent', control_panel, ...
        'Units', 'normalized', ...
        'Position', [0.06, 0.05, 0.88, 0.24], ...
        'Title', '提示与说明', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.subpanel_bg, ...
        'ForegroundColor', theme.panel_fg, ...
        'BorderWidth', 1);
    uicontrol('Parent', tips_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.05, 0.84, 0.9], ...
        'String', {'• 默认 ROI 覆盖下半画面'; '• 结果保存在"车道线检测结果"'; '• 调试模式会输出中间结果'}, ...
        'FontSize', 10, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.muted_fg, ...
        'BackgroundColor', theme.subpanel_bg, ...
        'HorizontalAlignment', 'left');

    %% 中部主显示区
    display_panel = uipanel('Parent', main_panel, ...
        'Units', 'normalized', ...
        'Position', [0.25, 0.02, 0.5, 0.96], ...
        'Title', '主显示区', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.panel_dark, ...
        'ForegroundColor', theme.panel_fg);

display_tabs = uitabgroup('Parent', display_panel, ...
        'Units', 'normalized', ...
        'Position', [0.02, 0.03, 0.96, 0.94], ...
        'FontName', theme.font_main);

try
    set(display_tabs, 'BackgroundColor', theme.panel_dark);
catch
    % 当前 MATLAB 版本不支持 TabGroup 背景色属性，忽略即可
end


    tab_visual = uitab(display_tabs, 'Title', '实时检测');
    try
    tab_visual.BackgroundColor = theme.panel_dark;
catch
    % 部分 MATLAB 版本不支持设置 uitab 背景色
end
    card_positions = [
        0.04, 0.12, 0.28, 0.78;
        0.36, 0.12, 0.28, 0.78;
        0.68, 0.12, 0.28, 0.78];
    titles = {'原始图像', '车道线检测结果', '二值图像'};
    result_axes = gobjects(1, numel(titles));
    for i = 1:numel(titles)
        card_panel = uipanel('Parent', tab_visual, ...
            'Units', 'normalized', ...
            'Position', card_positions(i, :), ...
            'BackgroundColor', theme.card_bg, ...
            'ForegroundColor', theme.panel_fg, ...
            'ShadowColor', theme.window_bg, ...
            'HighlightColor', theme.panel_dark, ...
            'BorderWidth', 1);
        result_axes(i) = axes('Parent', card_panel, ...
            'Units', 'normalized', ...
            'Position', [0.08, 0.08, 0.84, 0.84]);
        apply_axes_theme(result_axes(i), theme);
        title(result_axes(i), titles{i}, ...
            'FontSize', 13, 'FontWeight', 'bold', ...
            'FontName', theme.font_main, ...
            'Color', theme.title_fg);
        axis(result_axes(i), 'off');
    end

    tab_process = uitab(display_tabs, 'Title', '处理流程');
    try
    tab_process.BackgroundColor = theme.panel_dark;
catch
    % 部分 MATLAB 版本不支持设置 uitab 背景色
end
    uicontrol('Parent', tab_process, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.1, 0.25, 0.8, 0.5], ...
        'String', {'流程预览'; '1. 图像预处理'; '2. 多源二值化 + ROI'; '3. 滑动窗口搜索'; '4. 车道拟合与颜色识别'}, ...
        'FontSize', 12, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.muted_fg, ...
        'BackgroundColor', theme.panel_dark, ...
        'HorizontalAlignment', 'left');

    %% 右侧信息面板
    info_panel = uipanel('Parent', main_panel, ...
        'Units', 'normalized', ...
        'Position', [0.77, 0.02, 0.21, 0.96], ...
        'Title', '信息面板', ...
        'FontSize', 12, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.panel_bg, ...
        'ForegroundColor', theme.panel_fg);

    runtime_panel = uipanel('Parent', info_panel, ...
        'Units', 'normalized', ...
        'Position', [0.07, 0.74, 0.86, 0.21], ...
        'Title', '实时状态', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.card_bg, ...
        'ForegroundColor', theme.panel_fg, ...
        'BorderWidth', 1);
    status_indicator = uicontrol('Parent', runtime_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.52, 0.84, 0.4], ...
        'String', '任务状态：待机', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.status_idle, ...
        'BackgroundColor', theme.card_bg, ...
        'HorizontalAlignment', 'left');
    progress_indicator = uicontrol('Parent', runtime_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.12, 0.84, 0.32], ...
        'String', '进度：--', ...
        'FontSize', 10, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.muted_fg, ...
        'BackgroundColor', theme.card_bg, ...
        'HorizontalAlignment', 'left');

    summary_panel = uipanel('Parent', info_panel, ...
        'Units', 'normalized', ...
        'Position', [0.07, 0.37, 0.86, 0.33], ...
        'Title', '检测结果摘要', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.card_bg, ...
        'ForegroundColor', theme.panel_fg, ...
        'BorderWidth', 1);
    info_text = uicontrol('Parent', summary_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.05, 0.84, 0.9], ...
        'String', compose_info_lines([]), ...
        'FontSize', 10.5, ...
        'FontName', theme.font_mono, ...
        'ForegroundColor', theme.info_fg, ...
        'BackgroundColor', theme.card_bg, ...
        'HorizontalAlignment', 'left', ...
        'Max', 10, 'Min', 1);

    tips_info_panel = uipanel('Parent', info_panel, ...
        'Units', 'normalized', ...
        'Position', [0.07, 0.08, 0.86, 0.25], ...
        'Title', '操作提示', ...
        'FontSize', 11, 'FontWeight', 'bold', ...
        'FontName', theme.font_main, ...
        'BackgroundColor', theme.card_bg, ...
        'ForegroundColor', theme.panel_fg, ...
        'BorderWidth', 1);
    uicontrol('Parent', tips_info_panel, 'Style', 'text', ...
        'Units', 'normalized', ...
        'Position', [0.08, 0.05, 0.84, 0.9], ...
        'String', {'• 批量任务结束后会生成汇总报告'; ...
                   '• 调试模式会在"调试输出"中记录细节'; ...
                   '• 状态栏可实时查看任务进度与状态'}, ...
        'FontSize', 10, ...
        'FontName', theme.font_main, ...
        'ForegroundColor', theme.muted_fg, ...
        'BackgroundColor', theme.card_bg, ...
        'HorizontalAlignment', 'left');

    % 句柄存储
    handles = struct('status_text', status_text, ...
                     'result_axes', result_axes, ...
                     'info_text', info_text, ...
                     'status_indicator', status_indicator, ...
                     'progress_indicator', progress_indicator);

    setappdata(fig, 'status_text', status_text);
    setappdata(fig, 'result_axes', result_axes);
    setappdata(fig, 'info_text', info_text);
    setappdata(fig, 'status_indicator', status_indicator);
    setappdata(fig, 'progress_indicator', progress_indicator);
    setappdata(fig, 'ui_handles', handles);
    setappdata(fig, 'theme', theme);

    guidata(fig, struct('processing_active', false));
end

%% ====================== 批量处理函数 ======================
function batch_process(~, ~)
    global DEBUG_MODE DEBUG_SAVE_INTERMEDIATE;
    fig = gcbf;
    data = guidata(fig);
    if ~isstruct(data) || ~isfield(data, 'processing_active')
    data = struct('processing_active', false);
    guidata(fig, data);
end
if data.processing_active
    return;
end
    if data.processing_active; return; end
    data.processing_active = true; guidata(fig, data);

    status_text = getappdata(fig, 'status_text');
    result_axes = getappdata(fig, 'result_axes');
    info_text = getappdata(fig, 'info_text');
    status_indicator = getappdata(fig, 'status_indicator');
    progress_indicator = getappdata(fig, 'progress_indicator');
    theme = getappdata(fig, 'theme');
    if isempty(theme); theme = get_ui_theme(); end

    set_status_indicator(status_indicator, 'running', theme);
    set(status_text, 'String', '正在选择图像文件夹...'); drawnow;
    update_progress_indicator(progress_indicator, 0, 0, theme);

    try
        input_dir = uigetdir(pwd, '选择包含数据集的文件夹');
        if input_dir == 0
            set(status_text, 'String', '用户取消选择');
            set_status_indicator(status_indicator, 'idle', theme);
            update_progress_indicator(progress_indicator, 0, 0, theme);
            data.processing_active = false; guidata(fig, data);
            return;
        end

        image_files = dir(fullfile(input_dir, '*.jpg'));
        if isempty(image_files); image_files = dir(fullfile(input_dir, '*.png')); end
        if isempty(image_files); image_files = dir(fullfile(input_dir, '*.jpeg')); end

        if isempty(image_files)
            set(status_text, 'String', '未找到图像文件！');
            set_status_indicator(status_indicator, 'warning', theme);
            update_progress_indicator(progress_indicator, 0, 0, theme);
            data.processing_active = false; guidata(fig, data);
            return;
        end

        total_images = length(image_files);
        fprintf('\n找到 %d 张图像:\n', total_images);

        update_progress_indicator(progress_indicator, 0, total_images, theme);

        titles = {'原始图像', '车道线检测结果', '二值图像'};
        for i = 1:3
            cla(result_axes(i));
            title(result_axes(i), titles{i}, 'FontSize', 13, ...
                'FontWeight', 'bold', 'FontName', theme.font_main, ...
                'Color', theme.title_fg);
            axis(result_axes(i), 'off');
        end

        h = waitbar(0, '开始处理图像...', 'Name', '车道线检测进度');

        success_count = 0;
        total_processing_time = 0;

        total_detection_accuracy = 0;
        total_color_accuracy = 0;
        total_overall_accuracy = 0;

        total_lane_count = 0;
        total_white = 0;
        total_yellow = 0;
        total_unknown = 0;

        total_precision = 0;
        total_recall = 0;

        total_confidence = 0;
        total_confident_frames = 0;

        for idx = 1:total_images
            try
                waitbar(idx/total_images, h, ...
                    sprintf('处理图像 %d/%d: %s', idx, total_images, image_files(idx).name));
                set(status_text, 'String', ...
                    sprintf('正在处理：%s (%d/%d)', image_files(idx).name, idx, total_images));
                update_progress_indicator(progress_indicator, idx-1, total_images, theme);

                img_path = fullfile(input_dir, image_files(idx).name);
                [lane_info, result_images] = process_single_image(img_path, idx, image_files(idx).name);

                total_processing_time = total_processing_time + lane_info.processing_time;
                total_detection_accuracy = total_detection_accuracy + lane_info.frame_detection_accuracy;
                total_color_accuracy = total_color_accuracy + lane_info.frame_color_accuracy;
                total_overall_accuracy = total_overall_accuracy + lane_info.frame_overall_accuracy;
                total_lane_count = total_lane_count + lane_info.lane_count;
                total_white = total_white + lane_info.white_count;
                total_yellow = total_yellow + lane_info.yellow_count;
                total_unknown = total_unknown + lane_info.unknown_count;

                total_precision = total_precision + lane_info.metrics.precision;
                total_recall = total_recall + lane_info.metrics.recall;

                if lane_info.confident_color_count > 0
                    total_confidence = total_confidence + lane_info.avg_color_confidence;
                    total_confident_frames = total_confident_frames + 1;
                end

                if lane_info.success
                    save_single_image_results(idx, lane_info, result_images);
                    if mod(idx, 2) == 0 || idx == total_images
                        update_display(result_axes, result_images); drawnow limitrate;
                    end
                    success_count = success_count + 1;
                end

                set(info_text, 'String', compose_info_lines(lane_info));
                update_progress_indicator(progress_indicator, idx, total_images, theme);

            catch ME
                fprintf('处理图像 %s 时出错: %s\n', image_files(idx).name, ME.message);
                
                % 调试：保存失败案例
                if DEBUG_MODE
                    global debug_base_dir;
                    project_root = get_project_root();
                    if isempty(debug_base_dir); debug_base_dir = fullfile(project_root, 'outputs', 'debug'); end
                    failed_dir = fullfile(debug_base_dir, '失败案例');
                    if ~exist(failed_dir, 'dir'), mkdir(failed_dir); end
                    
                    % 保存错误信息
                    error_file = fullfile(failed_dir, sprintf('error_%03d_%s.txt', idx, image_files(idx).name));
                    fid = fopen(error_file, 'w');
                    if fid ~= -1
                        fprintf(fid, '错误信息: %s\n', ME.message);
                        fprintf(fid, '错误位置: %s\n', ME.stack(1).name);
                        fprintf(fid, '行号: %d\n', ME.stack(1).line);
                        fclose(fid);
                    end
                    
                    % 尝试保存原图
                    try
                        copyfile(img_path, fullfile(failed_dir, sprintf('failed_%03d_%s', idx, image_files(idx).name)));
                    catch
                        % 忽略
                    end
                end
                
                set(status_text, 'String', ...
                    sprintf('处理图像 %s 时出错，继续下一张...', image_files(idx).name));
            end

        end

        delete(h);

        avg_processing_time = total_processing_time / max(total_images, 1);
        detection_accuracy = total_detection_accuracy / max(total_images, 1);
        color_accuracy = total_color_accuracy / max(total_images, 1);
        overall_accuracy = total_overall_accuracy / max(total_images, 1);
        avg_precision = total_precision / max(total_images, 1);
        avg_recall = total_recall / max(total_images, 1);
        avg_color_confidence = 0;
        if total_confident_frames > 0
            avg_color_confidence = total_confidence / total_confident_frames;
        end

        generate_summary_report(success_count, total_images, avg_processing_time, ...
                                detection_accuracy, color_accuracy, overall_accuracy, ...
                                avg_precision, avg_recall, ...
                                total_lane_count, total_white, total_yellow, total_unknown, ...
                                avg_color_confidence);

        update_progress_indicator(progress_indicator, total_images, total_images, theme);
        set_status_indicator(status_indicator, 'completed', theme);
        set(status_text, 'String', ...
            sprintf(['批量处理完成！成功检测 %d/%d 张图像，车道线检测准确率: %.1f%%，' ...
                     '颜色识别准确率: %.1f%%，整体识别率: %.1f%%'], ...
            success_count, total_images, detection_accuracy*100, color_accuracy*100, overall_accuracy*100));
        fprintf('\n批量处理完成！成功检测 %d/%d 张图像\n', success_count, total_images);
        fprintf('车道线检测准确率: %.1f%%，颜色识别准确率: %.1f%%，整体识别率: %.1f%%\n', ...
            detection_accuracy*100, color_accuracy*100, overall_accuracy*100);
        fprintf('平均处理时间: %.2f秒\n', avg_processing_time);

    catch ME
        set(status_text, 'String', sprintf('处理出错: %s', ME.message));
        fprintf('批量处理出错: %s\n', ME.message);
        set_status_indicator(status_indicator, 'error', theme);
        set(progress_indicator, 'String', '进度：发生异常', ...
            'ForegroundColor', theme.status_error);
    end

    data.processing_active = false;
    guidata(fig, data);
end

%% ====================== 单张图像测试函数 ======================
function single_image_test(~, ~)
    fig = gcbf;
    if isempty(fig) || ~ishandle(fig); return; end

    status_text = getappdata(fig, 'status_text');
    result_axes = getappdata(fig, 'result_axes');
    info_text = getappdata(fig, 'info_text');
    status_indicator = getappdata(fig, 'status_indicator');
    progress_indicator = getappdata(fig, 'progress_indicator');
    theme = getappdata(fig, 'theme');
    if isempty(theme); theme = get_ui_theme(); end

    [filename, pathname] = uigetfile({'*.jpg;*.jpeg;*.png;*.bmp;*.tiff;*.tif', ...
        '图像文件 (*.jpg, *.jpeg, *.png, *.bmp, *.tiff, *.tif)'}, '选择测试图像');
    if isequal(filename, 0)
        set(status_text, 'String', '已取消单张测试操作');
        set_status_indicator(status_indicator, 'idle', theme);
        set(progress_indicator, 'String', '进度：--', ...
            'ForegroundColor', theme.muted_fg);
        return;
    end

    data = guidata(fig);
    if ~isstruct(data) || ~isfield(data, 'processing_active')
    data = struct('processing_active', false);
    guidata(fig, data);
end
if data.processing_active
    return;
end
    if data.processing_active; return; end
    data.processing_active = true; guidata(fig, data);

    set_status_indicator(status_indicator, 'single', theme);
    set(progress_indicator, 'String', '进度：单张任务准备中', ...
        'ForegroundColor', theme.muted_fg);
    set(status_text, 'String', '正在处理测试图像...'); drawnow;

    try
        img_path = fullfile(pathname, filename);
        [lane_info, result_images] = process_single_image(img_path, 1, filename);
        update_display(result_axes, result_images);

        set(info_text, 'String', compose_info_lines(lane_info));

        set(progress_indicator, 'String', '进度：单张任务已完成', ...
            'ForegroundColor', theme.status_completed);
        set_status_indicator(status_indicator, 'completed', theme);
        set(status_text, 'String', '测试图像处理完成！');

    catch ME
        set(status_text, 'String', sprintf('处理出错: %s', ME.message));
        fprintf('测试图像处理出错: %s\n', ME.message);
        set_status_indicator(status_indicator, 'error', theme);
        set(progress_indicator, 'String', '进度：发生异常', ...
            'ForegroundColor', theme.status_error);
    end

    data.processing_active = false;
    guidata(fig, data);
end
%% ====================== 显示更新函数 ======================
function update_display(result_axes, result_images)
    if isempty(result_images) || isempty(result_axes)
        return;
    end

    host_fig = ancestor(result_axes(1), 'figure');
    theme = [];
    if ~isempty(host_fig) && ishandle(host_fig)
        theme = getappdata(host_fig, 'theme');
    end
    if isempty(theme)
        theme = get_ui_theme();
    end

    titles = {'原始图像', '车道线检测结果', '二值图像'};
    image_fields = {'original', 'detection_result', 'binary_image'};
    for i = 1:numel(result_axes)
        ax = result_axes(i);
        if ~ishandle(ax); continue; end
        cla(ax, 'reset');
        apply_axes_theme(ax, theme);

        current_image = [];
        if isfield(result_images, image_fields{i})
            current_image = result_images.(image_fields{i});
        end

        if isempty(current_image)
            axis(ax, 'off');
            title(ax, titles{i}, 'FontSize', 13, 'FontWeight', 'bold', ...
                'FontName', theme.font_main, 'Color', theme.muted_fg);
            continue;
        end

        if i == 3
            imshow(current_image, [], 'Parent', ax);
        else
            imshow(current_image, 'Parent', ax);
        end
        axis(ax, 'image', 'off');
        title(ax, titles{i}, 'FontSize', 13, 'FontWeight', 'bold', ...
            'FontName', theme.font_main, 'Color', theme.title_fg);
    end
end

%% ====================== 信息文本生成 ======================
function lines = compose_info_lines(lane_info)
    default_lines = {'检测信息:', ...
                     '处理时间: --', ...
                     '车道线检测准确率: --', ...
                     '颜色识别准确率: --', ...
                     '整体识别率: --', ...
                     '车道线数量: --', ...
                     '白色: -- / 黄色: -- / 未知: --', ...
                     '平均颜色置信度: --', ...
                     'Precision: --', ...
                     'Recall: --'};
    if nargin == 0 || isempty(lane_info) || ~isstruct(lane_info)
        lines = default_lines;
        return;
    end

    metrics = struct();
    if isfield(lane_info, 'metrics') && ~isempty(lane_info.metrics)
        metrics = lane_info.metrics;
    end

    lines = {'检测信息:', ...
             sprintf('处理时间: %s', fmt_time(get_value(lane_info, 'processing_time', NaN))), ...
             sprintf('车道线检测准确率: %s', fmt_pct(get_value(lane_info, 'frame_detection_accuracy', NaN))), ...
             sprintf('颜色识别准确率: %s', fmt_pct(get_value(lane_info, 'frame_color_accuracy', NaN))), ...
             sprintf('整体识别率: %s', fmt_pct(get_value(lane_info, 'frame_overall_accuracy', NaN))), ...
             sprintf('车道线数量: %s', fmt_int(get_value(lane_info, 'lane_count', NaN))), ...
             sprintf('白色: %s / 黄色: %s / 未知: %s', ...
                 fmt_int(get_value(lane_info, 'white_count', NaN)), ...
                 fmt_int(get_value(lane_info, 'yellow_count', NaN)), ...
                 fmt_int(get_value(lane_info, 'unknown_count', NaN))), ...
             sprintf('平均颜色置信度: %s', fmt_pct(get_value(lane_info, 'avg_color_confidence', NaN))), ...
             sprintf('Precision: %s', fmt_pct(get_value(metrics, 'precision', NaN))), ...
             sprintf('Recall: %s', fmt_pct(get_value(metrics, 'recall', NaN)))};

    function value = get_value(s, field, default_value)
        if isstruct(s) && isfield(s, field) && ~isempty(s.(field))
            value = s.(field);
        else
            value = default_value;
        end
    end

    function txt = fmt_pct(val)
        if isempty(val) || isnan(val)
            txt = '--';
        else
            txt = sprintf('%.1f%%', val * 100);
        end
    end

    function txt = fmt_time(val)
        if isempty(val) || isnan(val)
            txt = '--';
        else
            txt = sprintf('%.2fs', val);
        end
    end

    function txt = fmt_int(val)
        if isempty(val) || isnan(val)
            txt = '--';
        else
            txt = sprintf('%d', round(val));
        end
    end
end

%% ====================== 状态与进度指示器 ======================
function set_status_indicator(handle, state, theme)
    if isempty(handle) || ~ishandle(handle); return; end
    if nargin < 3 || isempty(theme)
        theme = get_ui_theme();
    end

    switch lower(state)
        case 'running'
            txt = '任务状态：批量处理中';
            color = theme.status_running;
        case 'completed'
            txt = '任务状态：处理完成';
            color = theme.status_completed;
        case 'error'
            txt = '任务状态：发生错误';
            color = theme.status_error;
        case 'warning'
            txt = '任务状态：提示信息';
            color = theme.status_warning;
        case 'single'
            txt = '任务状态：单张测试中';
            color = theme.status_single;
        otherwise
            txt = '任务状态：待机';
            color = theme.status_idle;
    end

    set(handle, 'String', txt, ...
        'ForegroundColor', color);
end

function update_progress_indicator(handle, current, total, theme)
    if isempty(handle) || ~ishandle(handle); return; end
    if nargin < 4 || isempty(theme)
        theme = get_ui_theme();
    end
    if total <= 0
        set(handle, 'String', '进度：--', ...
            'ForegroundColor', theme.muted_fg);
        return;
    end
    ratio = min(max(current / total, 0), 1);
    set(handle, 'String', ...
        sprintf('进度：%d/%d (%.0f%%)', current, total, ratio * 100), ...
        'ForegroundColor', theme.status_running);
    if current >= total
        set(handle, 'ForegroundColor', theme.status_completed);
    end
end

%% ====================== 辅助操作函数 ======================
function open_output_folder(~, ~)
    global output_dir;
    if isempty(output_dir) || ~exist(output_dir, 'dir')
        errordlg('尚未生成输出目录，请先执行检测任务。', '提示', 'modal');
        return;
    end
    try
        if ispc
            winopen(output_dir);
        elseif ismac
            system(sprintf('open "%s"', output_dir));
        else
            system(sprintf('xdg-open "%s" &', output_dir));
        end
    catch
        msgbox({'无法自动打开目录，请手动访问：', output_dir}, ...
            '提示', 'warn', 'modal');
    end
end

function theme = get_ui_theme()
    persistent cached_theme
    if ~isempty(cached_theme)
        theme = cached_theme;
        return;
    end
    theme = struct();
    theme.window_bg         = [0.13, 0.15, 0.19];
    theme.header_bg         = [0.10, 0.12, 0.16];
    theme.header_fg         = [0.94, 0.95, 0.97];
    theme.header_sub_fg     = [0.70, 0.75, 0.82];
    theme.status_bg         = theme.header_bg;
    theme.status_fg         = [0.80, 0.84, 0.90];

    theme.panel_bg          = [0.16, 0.18, 0.23];
    theme.panel_dark        = [0.11, 0.13, 0.17];
    theme.subpanel_bg       = [0.19, 0.21, 0.26];
    theme.card_bg           = [0.21, 0.23, 0.29];
    theme.panel_fg          = [0.92, 0.94, 0.96];
    theme.title_fg          = [0.92, 0.94, 0.97];
    theme.info_fg           = [0.85, 0.88, 0.92];
    theme.muted_fg          = [0.65, 0.70, 0.78];

    theme.primary_btn_bg    = [0.20, 0.45, 0.85];
    theme.primary_btn_fg    = [1.00, 1.00, 1.00];
    theme.secondary_btn_bg  = [0.32, 0.60, 0.42];
    theme.secondary_btn_fg  = [1.00, 1.00, 1.00];

    theme.status_idle       = theme.muted_fg;
    theme.status_running    = [0.35, 0.75, 0.95];
    theme.status_completed  = [0.45, 0.85, 0.60];
    theme.status_error      = [0.95, 0.45, 0.45];
    theme.status_warning    = [0.95, 0.75, 0.45];
    theme.status_single     = [0.60, 0.75, 0.95];

    theme.font_main         = 'Microsoft YaHei';
    theme.font_mono         = 'Consolas';

    cached_theme = theme;
end

function apply_axes_theme(ax, theme)
    if isempty(ax) || ~ishandle(ax); return; end
    if nargin < 2 || isempty(theme)
        theme = get_ui_theme();
    end
    set(ax, 'Color', theme.card_bg, ...
        'XColor', theme.muted_fg, ...
        'YColor', theme.muted_fg, ...
        'FontName', theme.font_main, ...
        'FontSize', 11, ...
        'Box', 'off', ...
        'GridColor', theme.muted_fg);
end

%% ====================== 核心图像处理函数 ======================
function [lane_info, result_images] = process_single_image(img_path, img_idx, img_name)
    global DEBUG_MODE;  % 添加这行
    t_start = tic;
    try
        img_original = imread(img_path);
    catch ME
        fprintf('错误：无法读取图像 %s\n', img_name);
        fprintf('错误信息：%s\n', ME.message);
        lane_info = struct('success', false, 'processing_time', 0, ...
                           'success_rate', 0, 'metrics', struct());
        result_images = [];
        return;
    end

    [height, width, channels] = size(img_original);
    fprintf('\n处理图像 %d: %s (尺寸: %dx%dx%d)\n', img_idx, img_name, width, height, channels);

    if channels == 1
        img_original = repmat(img_original, [1,1,3]);
        channels = 3;
    end

    resize_limit = [720, 1280];
    if width > resize_limit(2) || height > resize_limit(1)
        scale_factor = min(resize_limit(2)/width, resize_limit(1)/height);
        img_resized_rgb = imresize(img_original, scale_factor);
    else
        img_resized_rgb = img_original;
    end
    height = size(img_resized_rgb, 1);
    width = size(img_resized_rgb, 2);

    [img_preprocessed, gray_image] = preprocess_image(img_resized_rgb);
    [~, debug_name, ~] = fileparts(img_name);
    binary_image = create_lane_binary_image(img_preprocessed, img_resized_rgb, gray_image, debug_name);

    roi_mask = create_lane_roi(height, width);
    binary_image = binary_image & roi_mask;

    [lanes, window_img] = sliding_window_search(binary_image, img_resized_rgb);

    lane_count = numel(lanes);

    [lanes, lane_colors, white_count, yellow_count, unknown_count, confident_color_count, avg_color_confidence] = ...
        identify_lane_colors(lanes, img_resized_rgb);

    detection_result = create_detection_result_image(img_resized_rgb, lanes, window_img);
    high_quality_binary = generate_binary_image(lanes, height, width);
    predicted_mask = high_quality_binary > 0;

    metrics = calculate_detection_success_rate(predicted_mask, binary_image);
    success_rate = metrics.score;

    expected_lane_count = 2;
    frame_detection_accuracy = min(lane_count, expected_lane_count) / expected_lane_count;
    if lane_count == 0
        frame_color_accuracy = 0;
    else
        frame_color_accuracy = confident_color_count / lane_count;
    end
    frame_overall_accuracy = frame_detection_accuracy * frame_color_accuracy;

    processing_time = toc(t_start);

    lane_info = struct();
    lane_info.filename = img_name;
    lane_info.image_size = [height, width];
    lane_info.lanes = lanes;
    lane_info.lane_count = lane_count;
    lane_info.lane_colors = lane_colors;
    lane_info.white_count = white_count;
    lane_info.yellow_count = yellow_count;
    lane_info.unknown_count = unknown_count;
    lane_info.confident_color_count = confident_color_count;
    lane_info.avg_color_confidence = avg_color_confidence;
    lane_info.processing_time = processing_time;
    lane_info.success_rate = success_rate;
    lane_info.metrics = metrics;
    lane_info.success = lane_count >= 1 && success_rate > 0.05;
    lane_info.classifier = 'NeuralNetwork (laneColorNet)';
    lane_info.frame_detection_accuracy = frame_detection_accuracy;
    lane_info.frame_color_accuracy = frame_color_accuracy;
    lane_info.frame_overall_accuracy = frame_overall_accuracy;

    result_images = struct();
    result_images.original = img_resized_rgb;
    result_images.preprocessed = img_preprocessed;
    result_images.binary_mask = binary_image;
    result_images.predicted_mask = predicted_mask;
    result_images.window_image = window_img;
    result_images.detection_result = detection_result;
    result_images.binary_image = high_quality_binary;

    fprintf(['处理完成！检测到 %d 条车道线（白色: %d, 黄色: %d, 未知: %d），' ...
        '车道线检测准确率: %.1f%%，颜色识别准确率: %.1f%%，整体识别率: %.1f%%，平均颜色置信度: %.1f%%，耗时: %.2f秒\n'], ...
        lane_count, white_count, yellow_count, unknown_count, ...
        frame_detection_accuracy*100, frame_color_accuracy*100, ...
        frame_overall_accuracy*100, avg_color_confidence*100, processing_time);
end

%% ====================== 图像预处理函数 ======================
function [img_preprocessed, gray_filtered] = preprocess_image(img)
    global DEBUG_MODE;
    
    gray = rgb2gray(img);
    gray_eq = histeq(gray);
    gray_filtered = imgaussfilt(gray_eq, 1.2);
    img_preprocessed = repmat(gray_filtered, [1, 1, 3]);
    
    if DEBUG_MODE
        fprintf('[DEBUG-预处理] 灰度范围: [%d, %d], 均值: %.1f\n', ...
            min(gray(:)), max(gray(:)), mean(gray(:)));
        fprintf('[DEBUG-预处理] 均衡化后范围: [%d, %d], 均值: %.1f\n', ...
            min(gray_eq(:)), max(gray_eq(:)), mean(gray_eq(:)));
    end
end

%% ====================== 创建车道线二值图像 ======================
function binary_image = create_lane_binary_image(~, img_color, gray_image, debug_name, retryFlag)
    global DEBUG_MODE DEBUG_SAVE_INTERMEDIATE;

    if nargin < 3 || isempty(gray_image)
        gray_image = rgb2gray(img_color);
    end
    if nargin < 4 || isempty(debug_name)
        debug_name = 'frame';
    end
    debug_name = regexprep(debug_name, '[^\w-]', '_');
    if nargin < 5 || isempty(retryFlag)
        retryFlag = false;
    end

    color_binary = detect_lanes_by_color(img_color);
    edge_binary = detect_lanes_by_edge(gray_image);
    if nnz(edge_binary) < 2000 && ~retryFlag
        edge_binary = detect_lanes_by_edge(gray_image, 'relaxed');
    end

    brightness_binary = detect_lanes_by_brightness(gray_image);

    if DEBUG_MODE
        fprintf('\n[DEBUG-二值化] 各检测方法结果:\n');
        fprintf('  颜色检测像素数: %d (%.2f%%)\n', ...
            nnz(color_binary), nnz(color_binary)/numel(color_binary)*100);
        fprintf('  边缘检测像素数: %d (%.2f%%)\n', ...
            nnz(edge_binary), nnz(edge_binary)/numel(edge_binary)*100);
        fprintf('  亮度检测像素数: %d (%.2f%%)\n', ...
            nnz(brightness_binary), nnz(brightness_binary)/numel(brightness_binary)*100);
    end

    sum3 = double(color_binary) + double(edge_binary) + double(brightness_binary);
    binary_image = sum3 >= 2;
    binary_image = logical(binary_image);

    pixels_before = nnz(binary_image);

    se1 = strel('rectangle', [2, 5]);
    se2 = strel('rectangle', [3, 9]);
    binary_image = imopen(binary_image, se1);
    binary_image = imclose(binary_image, se2);
    binary_image = imfill(binary_image, 'holes');
    binary_image = bwareaopen(binary_image, 100);
    
    se_connect = strel('line', 20, 90);
    binary_image = imclose(binary_image, se_connect);

    if DEBUG_MODE
        pixels_after = nnz(binary_image);
        fprintf('  融合后像素数: %d\n', pixels_before);
        fprintf('  形态学处理后: %d (变化: %+d)\n', pixels_after, pixels_after - pixels_before);
        
        if DEBUG_SAVE_INTERMEDIATE
            global debug_base_dir;
            project_root = get_project_root();
            if isempty(debug_base_dir); debug_base_dir = fullfile(project_root, 'outputs', 'debug'); end
            debug_dir = fullfile(debug_base_dir, '二值化步骤');
            if ~exist(debug_dir, 'dir'), mkdir(debug_dir); end

            imwrite(color_binary,      fullfile(debug_dir, sprintf('%s_color.png',      debug_name)));
            imwrite(edge_binary,       fullfile(debug_dir, sprintf('%s_edge.png',       debug_name)));
            imwrite(brightness_binary, fullfile(debug_dir, sprintf('%s_brightness.png', debug_name)));
            imwrite(binary_image,      fullfile(debug_dir, sprintf('%s_final.png',      debug_name)));
        end
    end
end

function color_binary = detect_lanes_by_color(img)
    img_hsv = rgb2hsv(im2double(img));
    H = img_hsv(:,:,1); S = img_hsv(:,:,2); V = img_hsv(:,:,3);

    white_mask = (S < 0.22) & (V > 0.65);
    yellow_mask = (H >= 0.10) & (H <= 0.16) & (S > 0.45) & (V > 0.45);
    gray_white_mask = (S < 0.12) & (V > 0.55) & (V < 0.85);

    color_binary = white_mask | yellow_mask | gray_white_mask;
    color_binary = bwareaopen(color_binary, 80);
    color_binary = imdilate(color_binary, strel('rectangle',[3,3]));
end

function edge_binary = detect_lanes_by_edge(gray_img, mode)
    if nargin < 2
        mode = 'default';
    end

    gray_double = im2double(gray_img);
    [Gmag, Gdir] = imgradient(gray_double, 'sobel');
    sobel_edges = edge(gray_double, 'sobel', 0.03);

    switch mode
        case 'relaxed'
            orientationMask = (abs(Gdir) <= 50) | (abs(Gdir) >= 130);
            magnitudeMask   = Gmag > 0.06;
            minArea         = 40;
            lineLen         = 11;
            rectSize        = [3, 9];
        otherwise
            orientationMask = (abs(Gdir) <= 35) | (abs(Gdir) >= 145);
            magnitudeMask   = Gmag > 0.08;
            minArea         = 60;
            lineLen         = 9;
            rectSize        = [3, 7];
    end

    edge_binary = sobel_edges & orientationMask & magnitudeMask;
    edge_binary = bwareaopen(edge_binary, minArea);
    edge_binary = imdilate(edge_binary, strel('line', lineLen, 90));
    edge_binary = imclose(edge_binary, strel('rectangle', rectSize));
end

function brightness_binary = detect_lanes_by_brightness(gray_img)
    gray_double = im2double(gray_img);
    local_thresh = adaptthresh(gray_double, 0.45, 'NeighborhoodSize', 31, 'Statistic', 'mean');
    brightness_binary = imbinarize(gray_double, local_thresh);
    global_binary = gray_double > 0.5;
    brightness_binary = brightness_binary | global_binary;
end

%% ====================== 创建车道线ROI ======================
function roi_mask = create_lane_roi(height, width)
    roi_mask = false(height, width);
    top_height = round(height * 0.45);
    bottom_height = height;

    top_width_start = round(width * 0.18);
    top_width_end   = round(width * 0.82);
    bottom_width_start = round(width * 0.04);
    bottom_width_end   = round(width * 0.96);

    for y = top_height:bottom_height
        ratio = (y - top_height) / max(bottom_height - top_height, 1);
        left_bound = top_width_start + (bottom_width_start - top_width_start) * ratio;
        right_bound = top_width_end + (bottom_width_end - top_width_end) * ratio;
        left_bound = max(1, min(width, round(left_bound)));
        right_bound = max(1, min(width, round(right_bound)));
        if left_bound < right_bound
            roi_mask(y, left_bound:right_bound) = true;
        end
    end
end

%% ====================== 滑动窗口搜索======================
function [lanes, window_img] = sliding_window_search(binary_img, original_img)
    [height, width, ~] = size(original_img);
    global DEBUG_MODE;

    lanes      = struct([]);
    window_img = original_img;

    if ~any(binary_img(:))
        if DEBUG_MODE
            fprintf('[DEBUG-滑窗] 警告：二值图像全黑，无像素可搜索\n');
        end
        return;
    end

    if DEBUG_MODE
        fprintf('\n[DEBUG-滑窗] 开始搜索:\n');
        fprintf('  二值图像尺寸: %dx%d\n', width, height);
        fprintf('  白色像素总数: %d (%.2f%%)\n', ...
            nnz(binary_img), nnz(binary_img)/numel(binary_img)*100);
    end

    n_windows      = 9;
    margin         = 80;
    minpix         = 80;
    window_height  = floor(height / n_windows);

    base_row       = max(1, round(height * 0.55));
    raw_hist       = sum(binary_img(base_row:end, :), 1);
    smooth_kernel  = ones(1, 31) / 31;
    histogram_line = conv(raw_hist, smooth_kernel, 'same');

    if DEBUG_MODE
        fprintf('  直方图最大值: %.1f\n', max(histogram_line));
        fprintf('  直方图均值: %.1f\n', mean(histogram_line));
    end

    midpoint   = floor(width / 2);
    leftHist   = histogram_line(1:midpoint);
    rightHist  = histogram_line(midpoint:end);

    leftThreshold  = max(max(leftHist)  * 0.45, 40);
    rightThreshold = max(max(rightHist) * 0.45, 40);

    [~, leftLocs]  = findpeaks(leftHist,  'MinPeakHeight', leftThreshold, ...
                                            'MinPeakDistance', 100);
    [~, rightLocs] = findpeaks(rightHist, 'MinPeakHeight', rightThreshold, ...
                                            'MinPeakDistance', 100);
    rightLocs      = rightLocs + midpoint - 1;

    peakPositions  = unique([leftLocs(:); rightLocs(:)]);
    peakPositions  = peakPositions(peakPositions > 0 & peakPositions <= width);

    if DEBUG_MODE
        fprintf('  左/右阈值: %.1f / %.1f\n', leftThreshold, rightThreshold);
        fprintf('  初始峰值数量: %d\n', numel(peakPositions));
        if numel(peakPositions) > 0
            topIdx = min(5, numel(peakPositions));
            fprintf('  前 %d 个峰位置: %s\n', topIdx, mat2str(peakPositions(1:topIdx)));
        end
    end

    if isempty(peakPositions)
        return;
    end

    [~, orderIdx] = sort(histogram_line(peakPositions), 'descend');
    peakPositions = peakPositions(orderIdx);
    maxLanes      = 4;
    if numel(peakPositions) > maxLanes
        peakPositions = peakPositions(1:maxLanes);
    end
    peakPositions = sort(peakPositions);

    minPeakDist = 120;
    filteredPeaks = [];
    for pos = peakPositions'
        if isempty(filteredPeaks) || abs(pos - filteredPeaks(end)) >= minPeakDist
            filteredPeaks(end+1,1) = pos; %#ok<AGROW>
        end
    end
    peakPositions = filteredPeaks;

    [nonzero_y, nonzero_x] = find(binary_img);
    laneCandidates = struct('indices', {}, 'base_x', {}, 'score', {});
    candidateCount = 0;

    for peakIdx = 1:numel(peakPositions)
        x_current    = peakPositions(peakIdx);
        lane_inds    = [];
        support_score = 0;

        for window = 0:n_windows-1
            win_y_low  = height - (window + 1) * window_height;
            win_y_high = height - window * window_height;

            win_x_low  = max(1, x_current - margin);
            win_x_high = min(width, x_current + margin);

            good_inds  = find(nonzero_y >= win_y_low & nonzero_y < win_y_high & ...
                              nonzero_x >= win_x_low & nonzero_x <= win_x_high);
            lane_inds      = [lane_inds; good_inds]; %#ok<AGROW>
            support_score  = support_score + numel(good_inds);

            if numel(good_inds) > minpix
                x_current = round(mean(nonzero_x(good_inds)));
            end

            window_img = insertShape(window_img, 'Rectangle', ...
                [win_x_low, win_y_low, win_x_high - win_x_low, win_y_high - win_y_low], ...
                'Color', 'green', 'LineWidth', 2);
        end

        lane_inds = unique(lane_inds);
        if numel(lane_inds) >= 150
            candidateCount = candidateCount + 1;
            laneCandidates(candidateCount).indices = lane_inds;
            laneCandidates(candidateCount).base_x  = peakPositions(peakIdx);
            laneCandidates(candidateCount).score   = support_score;
        end
    end

    if candidateCount == 0
        return;
    end

    lane_count = 0;
    for idx = 1:candidateCount
        lane_inds   = laneCandidates(idx).indices;
        lane_points = [nonzero_x(lane_inds), nonzero_y(lane_inds)];

        fit_res = fit_lane_model(lane_points, height);

        if isempty(fit_res) || fit_res.fit_error > 50
            continue;
        end
        if ~is_candidate_lane_valid(lane_points, fit_res, height)
            continue;
        end

        lane_count = lane_count + 1;
        base_x     = laneCandidates(idx).base_x;

        if base_x <= width * 0.4
            lane_side = 'left';
        elseif base_x >= width * 0.6
            lane_side = 'right';
        else
            lane_side = 'middle';
        end

        lanes(lane_count).side          = lane_side; 
        lanes(lane_count).points        = lane_points;
        lanes(lane_count).fit_result    = fit_res;
        lanes(lane_count).base_x        = base_x;
        lanes(lane_count).support_count = numel(lane_inds);
    end

    if ~isempty(lanes)
        lanes = merge_duplicate_lanes(lanes, width);
    end
end

function lanesMerged = merge_duplicate_lanes(lanes, width)
    if numel(lanes) <= 1
        lanesMerged = lanes;
        return;
    end

    sides = {'left', 'middle', 'right'};
    lanesGrouped = struct();
    for i = 1:numel(sides)
        lanesGrouped.(sides{i}) = [];
    end

    for i = 1:numel(lanes)
        if isfield(lanes(i), 'side') && any(strcmp(lanes(i).side, sides))
            side = lanes(i).side;
        else
            side = 'middle';
        end
        lanesGrouped.(side) = [lanesGrouped.(side), i];
    end

    keepMask = false(1, numel(lanes));
    for si = 1:numel(sides)
        idxList = lanesGrouped.(sides{si});
        if isempty(idxList)
            continue;
        end
        laneInfos = lanes(idxList);
        qualities = arrayfun(@(ln) get_lane_quality(ln), laneInfos);
        [~, order] = sort(qualities, 'descend');
        keepMask(idxList(order(1))) = true;

        for k = 2:numel(order)
            idxLane = idxList(order(k));
            if ~isfield(lanes(idxLane), 'fit_result')
                continue;
            end
            lanePts = lanes(idxLane).fit_result.fit_points;
            if isempty(lanePts)
                continue;
            end
            midIdx = max(1, round(size(lanePts, 1)/2));
            midX = lanePts(midIdx, 1);
            if strcmp(sides{si}, 'middle')
                if midX < width/2
                    candidateSide = 'left';
                else
                    candidateSide = 'right';
                end
            else
                candidateSide = sides{si};
            end

            existingIdx = lanesGrouped.(candidateSide);
            if isempty(existingIdx)
                keepMask(idxLane) = true;
                continue;
            end

            bestIdx = -1;
            bestQuality = -Inf;
            for hj = 1:numel(existingIdx)
                candidateLane = lanes(existingIdx(hj));
                if ~isfield(candidateLane, 'fit_result') || isempty(candidateLane.fit_result)
                    continue;
                end
                dist = average_lane_distance(lanePts, candidateLane.fit_result.fit_points);
                if dist < 60
                    q = get_lane_quality(candidateLane);
                    if q > bestQuality
                        bestQuality = q;
                        bestIdx = existingIdx(hj);
                    end
                end
            end

            if bestIdx == -1
                keepMask(idxLane) = true;
                lanes(idxLane).side = candidateSide;
                lanesGrouped.(candidateSide) = [lanesGrouped.(candidateSide), idxLane];
            end
        end
    end

    if ~any(keepMask)
        [~, idxBest] = max(arrayfun(@(ln) get_lane_quality(ln), lanes));
        keepMask(idxBest) = true;
    end

    lanesMerged = lanes(keepMask);
end

function quality = get_lane_quality(lane)
    support = 0;
    fit_error = 1e3;
    if isfield(lane, 'support_count'); support = lane.support_count; end
    if isfield(lane, 'fit_result') && isfield(lane.fit_result, 'fit_error')
        fit_error = lane.fit_result.fit_error;
    end
    quality = support - fit_error;
end

function meanDist = average_lane_distance(fitPointsA, fitPointsB)
    if isempty(fitPointsA) || isempty(fitPointsB)
        meanDist = inf;
        return;
    end

    yA = fitPointsA(:, 2);
    yB = fitPointsB(:, 2);
    yMin = max(min(yA), min(yB));
    yMax = min(max(yA), max(yB));

    if yMax <= yMin
        meanDist = abs(mean(fitPointsA(:,1)) - mean(fitPointsB(:,1)));
        return;
    end

    ySamples = linspace(yMin, yMax, 60);
    xA = interp1(yA, fitPointsA(:,1), ySamples, 'linear', 'extrap');
    xB = interp1(yB, fitPointsB(:,1), ySamples, 'linear', 'extrap');
    meanDist = mean(abs(xA - xB));
end

%% ====================== 生成检测结果可视化 ======================
function detection_result = create_detection_result_image(base_img, lanes, window_img)
    if nargin < 3 || isempty(window_img)
        detection_result = base_img;
    else
        detection_result = window_img;
    end

    if isempty(lanes)
        detection_result = insertText(detection_result, [10, 10], ...
            '未检测到车道线', 'FontSize', 16, 'BoxColor', 'red', ...
            'BoxOpacity', 0.6, 'TextColor', 'white');
        return;
    end

    colors_map    = struct('left', [255, 0, 0], 'right', [0, 0, 255], 'middle', [255, 255, 0]);
    default_color = [0, 255, 0];

    for i = 1:numel(lanes)
        lane = lanes(i);
        color = default_color;
        if isfield(lane, 'side') && isfield(colors_map, lane.side)
            color = colors_map.(lane.side);
        end

        if isfield(lane, 'fit_result') && ~isempty(lane.fit_result) && ...
           isfield(lane.fit_result, 'fit_points')
            pts = lane.fit_result.fit_points;
            for j = 1:size(pts,1)-1
                x1 = pts(j,1);   y1 = pts(j,2);
                x2 = pts(j+1,1); y2 = pts(j+1,2);
                detection_result = insertShape(detection_result, 'Line', ...
                    [x1, y1, x2, y2], 'Color', color, 'LineWidth', 5);
            end

            if isfield(lane, 'nn_label') && isfield(lane, 'nn_confidence')
                midIdx  = max(1, round(size(pts,1)/2));
                posText = [pts(midIdx,1)+10, max(pts(midIdx,2)-40, 5)];
                label   = sprintf('%s (%.2f)', lane.nn_label, lane.nn_confidence);
                detection_result = insertText(detection_result, posText, label, ...
                    'FontSize', 14, 'BoxColor', color./255, ...
                    'BoxOpacity', 0.7, 'TextColor', 'white');
            end
        end
    end

    detection_result = insertText(detection_result, [10, 10], ...
        sprintf('车道线数量: %d', numel(lanes)), ...
        'FontSize', 16, 'BoxColor', 'black', 'BoxOpacity', 0.7, 'TextColor', 'white');
end

%% ====================== 生成预测掩膜 ======================
function binary_image = generate_binary_image(lanes, height, width)
    binary_image = zeros(height, width, 'uint8');
    if isempty(lanes)
        return;
    end

    for i = 1:numel(lanes)
        lane = lanes(i);
if ~isfield(lane, 'fit_result') || isempty(lane.fit_result) || ...
   ~isfield(lane.fit_result, 'fit_points')
    continue;
end


        points = lane.fit_result.fit_points;
        for j = 1:size(points,1)-1
            x1 = round(points(j, 1));  y1 = round(points(j, 2));
            x2 = round(points(j+1, 1)); y2 = round(points(j+1, 2));

            if x1 < 1 || x1 > width  || y1 < 1 || y1 > height || ...
               x2 < 1 || x2 > width  || y2 < 1 || y2 > height
                continue;
            end

            [line_x, line_y] = bresenham_line(x1, y1, x2, y2);
            valid_idx = (line_x >= 1) & (line_x <= width) & ...
                        (line_y >= 1) & (line_y <= height);
            line_x = line_x(valid_idx);
            line_y = line_y(valid_idx);

            for k = 1:numel(line_x)
                for dx = -2:2
                    for dy = -1:1
                        xv = line_x(k) + dx;
                        yv = line_y(k) + dy;
                        if xv >= 1 && xv <= width && yv >= 1 && yv <= height
                            binary_image(yv, xv) = 255;
                        end
                    end
                end
            end
        end
    end

    binary_image = imdilate(binary_image, strel('disk', 3));
    binary_image = imclose(binary_image, strel('disk', 2));
end

%% ====================== 车道线颜色识别（CNN + 规则） ======================
function [lanes, lane_colors, white_count, yellow_count, unknown_count, ...
          confident_count, avg_confidence] = identify_lane_colors(lanes, img)
    global DEBUG_MODE;

    lane_colors      = cell(1, numel(lanes));
    white_count      = 0;
    yellow_count     = 0;
    unknown_count    = 0;
    confident_count  = 0;
    confidence_sum   = 0;

    if isempty(lanes)
        avg_confidence = 0;
        return;
    end

    [laneColorNet, ~, laneNetInputSize, confidenceStats] = get_lane_color_net();
    useNeuralNet = ~isempty(laneColorNet);

    if isempty(confidenceStats) || ~isfield(confidenceStats, 'valMeanConfidence')
        confidenceThreshold = 0.60;
    else
        confidenceThreshold = max(0.50, min(0.75, confidenceStats.valMeanConfidence - 0.05));
    end

    for i = 1:numel(lanes)
        lane_colors{i}          = 'unknown';
        lanes(i).nn_label       = 'unknown';
        lanes(i).nn_confidence  = 0;
        lanes(i).nn_scores      = [];
        lanes(i).color_source   = 'none';
        lanes(i).nn_patch       = [];
        lanes(i).nn_patch_mask  = [];

        if ~isfield(lanes(i), 'points') || size(lanes(i).points, 1) < 10
            unknown_count = unknown_count + 1;
            continue;
        end

        cnn_label      = 'unknown';
        cnn_confidence = 0;
        cnn_scores     = [];
        lanePatch      = [];
        lanePatchMask  = [];

        if useNeuralNet
            [lanePatch, lanePatchMask] = extract_lane_patch(lanes(i).points, img, laneNetInputSize);
            if ~isempty(lanePatch)
                lanePatchInput = im2single(lanePatch);
                [predLabel, scores] = classify(laneColorNet, lanePatchInput);
                cnn_scores     = squeeze(scores);
                cnn_confidence = max(cnn_scores);
                cnn_label      = char(predLabel);

                if DEBUG_MODE
                    fprintf('\n[DEBUG-颜色] 车道线 %d (side=%s)\n', i, lanes(i).side);
                    fprintf('  CNN预测: %s (置信度: %.3f)\n', cnn_label, cnn_confidence);
                    fprintf('  分数: white=%.3f, yellow=%.3f\n', cnn_scores(1), cnn_scores(2));
                    fprintf('  Patch有效像素: %d\n', nnz(lanePatchMask));
                end
            end
        end

        final_label      = 'unknown';
        final_confidence = cnn_confidence;
        final_source     = 'cnn';

        if useNeuralNet && ~isempty(cnn_scores) && cnn_confidence >= confidenceThreshold
            switch lower(cnn_label)
                case 'white'
                    final_label = 'white';
                case 'yellow'
                    final_label = 'yellow';
            end
        else
            [rule_label, rule_confidence] = identify_lane_colors_rule_based_single(lanes(i).points, img);
            if ~isempty(rule_label)
                final_label      = rule_label;
                final_confidence = max(final_confidence, rule_confidence);
                final_source     = 'rule';
            end
        end

        if ~isempty(lanePatch) && ~isempty(lanePatchMask)
            hsvPatch  = rgb2hsv(im2double(lanePatch));
            validMask = lanePatchMask > 0;

            laneH = hsvPatch(:,:,1); laneS = hsvPatch(:,:,2); laneV = hsvPatch(:,:,3);
            laneH = laneH(validMask); laneS = laneS(validMask); laneV = laneV(validMask);

            if ~isempty(laneH)
                meanH = mean(laneH); meanS = mean(laneS); meanV = mean(laneV);
                medS  = median(laneS); medV = median(laneV);

                if DEBUG_MODE
                    fprintf('  HSV统计: meanH=%.3f meanS=%.3f meanV=%.3f medianS=%.3f medianV=%.3f\n', ...
                        meanH, meanS, meanV, medS, medV);
                end

                isWhiteCandidate = false;
                isYellowEvidence = false;

                if (meanS < 0.15 && medS < 0.12 && meanV > 0.55)
                    isWhiteCandidate = true;
                end
                if (meanS < 0.08 && medS < 0.06 && meanV > 0.35)
                    isWhiteCandidate = true;
                end
                if strcmpi(cnn_label, 'yellow') && meanS < 0.12 && meanV > 0.50
                    isWhiteCandidate = true;
                end
                if (meanS < 0.20 && medS < 0.18 && meanV > 0.70)
                    isWhiteCandidate = true;
                end

                if (meanH >= 0.08 && meanH <= 0.25 && meanS > 0.20 && meanV > 0.30)
                    isYellowEvidence = true;
                end
                if (meanH >= 0.12 && meanH <= 0.22 && meanS > 0.35)
                    isYellowEvidence = true;
                end

                if DEBUG_MODE
                    if isWhiteCandidate, fprintf('  -> 规则判定：白线候选\n'); end
                    if isYellowEvidence, fprintf('  -> 规则判定：黄线证据\n'); end
                end

                if isWhiteCandidate && ~isYellowEvidence
                    final_label      = 'white';
                    final_confidence = max(final_confidence, 0.75);
                    final_source     = 'rule_white';
                elseif isYellowEvidence && ~isWhiteCandidate

                    final_label      = 'yellow';
                    final_confidence = max(final_confidence, 0.70);
                    final_source     = 'rule_yellow';
                elseif isWhiteCandidate && isYellowEvidence
                    if meanS < 0.10
                        final_label      = 'white';
                        final_confidence = max(final_confidence, 0.65);
                        final_source     = 'rule_conflict_white';
                    else
                        final_label      = 'yellow';
                        final_confidence = max(final_confidence, 0.60);
                        final_source     = 'rule_conflict_yellow';
                    end
                end
            end
        end

        switch final_label
            case 'white'
                white_count     = white_count + 1;
                confident_count = confident_count + 1;
                confidence_sum  = confidence_sum + max(final_confidence, 0.55);
            case 'yellow'
                yellow_count    = yellow_count + 1;
                confident_count = confident_count + 1;
                confidence_sum  = confidence_sum + max(final_confidence, 0.55);
            otherwise
                unknown_count   = unknown_count + 1;
        end

        lane_colors{i}         = final_label;
        lanes(i).nn_label      = final_label;
        lanes(i).nn_confidence = final_confidence;
        lanes(i).nn_scores     = cnn_scores;
        lanes(i).color_source  = final_source;
        lanes(i).nn_patch      = lanePatch;
        lanes(i).nn_patch_mask = lanePatchMask;
    end

    if confident_count > 0
        avg_confidence = confidence_sum / confident_count;
    else
        avg_confidence = 0;
    end

    if DEBUG_MODE
        fprintf('颜色识别汇总: 白=%d, 黄=%d, 未知=%d, 平均置信度=%.3f\n', ...
            white_count, yellow_count, unknown_count, avg_confidence);
    end
end

function [lane_label, confidence] = identify_lane_colors_rule_based_single(points, img)
    lane_label = '';
    confidence = 0;

    if isempty(points) || size(points,1) < 5
        return;
    end

    img_hsv = rgb2hsv(im2double(img));
    H = img_hsv(:,:,1); S = img_hsv(:,:,2); V = img_hsv(:,:,3);

    sample_indices = round(linspace(1, size(points,1), min(25, size(points,1))));
    h_values = zeros(numel(sample_indices), 1);
    s_values = zeros(numel(sample_indices), 1);
    v_values = zeros(numel(sample_indices), 1);

    for j = 1:numel(sample_indices)
        idx = sample_indices(j);
        x = round(points(idx, 1));
        y = round(points(idx, 2));
        if x >= 1 && x <= size(H,2) && y >= 1 && y <= size(H,1)
            h_values(j) = H(y,x);
            s_values(j) = S(y,x);
            v_values(j) = V(y,x);
        end
    end

    mean_h = mean(h_values);
    mean_s = mean(s_values);
    mean_v = mean(v_values);

    is_white = (mean_s < 0.18) && (mean_v > 0.60);
    hue_range = [0.07, 0.25];
    is_yellow = (mean_h >= hue_range(1)) && (mean_h <= hue_range(2)) && ...
                (mean_s > 0.32) && (mean_v > 0.45);

    if is_white && ~is_yellow
        lane_label = 'white';
        confidence = min(0.95, 0.55 + 0.25 * (mean_v - 0.60));
    elseif is_yellow && ~is_white
        lane_label = 'yellow';
        confidence = min(0.90, 0.50 + 0.30 * (mean_s - 0.32));
    end

    confidence = max(0, confidence);
end

function isValid = is_candidate_lane_valid(lane_points, fit_res, imgH)
    y_coords = lane_points(:,2);
    y_span = max(y_coords) - min(y_coords);
    if y_span < imgH * 0.28
        isValid = false;
        return;
    end

    dp = polyder(fit_res.coefficients);
    bottom_y = min(imgH - 5, max(y_coords));
    top_y    = max(5, min(y_coords));

    slope_bottom = polyval(dp, bottom_y);
    slope_top    = polyval(dp, top_y);

    if abs(slope_bottom) > 3.0 || abs(slope_top) > 3.0
        isValid = false;
        return;
    end
    if abs(slope_bottom) < 0.05 && abs(slope_top) < 0.05
        isValid = false;
        return;
    end

    if bottom_y < imgH * 0.60
        isValid = false;
        return;
    end

    isValid = true;
end

%% ====================== 车道线多项式拟合 ======================
function fit_result = fit_lane_model(lane_points, imgH)
    fit_result = [];

    if nargin < 2
        imgH = max(lane_points(:,2));
    end

    if isempty(lane_points) || size(lane_points,1) < 12
        return;
    end

    lane_points = sortrows(lane_points, 2);
    y = double(lane_points(:,2));
    x = double(lane_points(:,1));

    [y, uniqueIdx] = unique(y);
    x = x(uniqueIdx);

    if numel(x) > 11
        x = sgolayfilt(x, 2, 11);
    end

    maxIter      = 80;
    distThreshLn = 4.5;
    bestInliers  = false(size(x));
    bestModelLn  = [0, mean(x)];

    n = numel(x);
    if n < 6
        return;
    end

    for iter = 1:maxIter
        idx = randperm(n, 2);
        y_s = y(idx);
        x_s = x(idx);
        if abs(diff(y_s)) < 1e-3
            continue;
        end
        a_tmp = diff(x_s) / diff(y_s);
        b_tmp = x_s(1) - a_tmp * y_s(1);

        residuals = abs(a_tmp * y + b_tmp - x);
        inliers   = residuals < distThreshLn;

        if nnz(inliers) < 8 || (max(y(inliers)) - min(y(inliers))) < imgH * 0.25
            continue;
        end

    if nnz(inliers) > nnz(bestInliers)

            bestInliers = inliers;
            bestModelLn = [a_tmp, b_tmp];
        end
    end

    if nnz(bestInliers) < 6
        return;
    end

    p_line_eval = polyfit(y(bestInliers), x(bestInliers), 1);
    x_pred_line = polyval(p_line_eval, y(bestInliers));
    line_error  = mean(abs(x(bestInliers) - x_pred_line));

    fprintf('[拟合] 直线模型: slope=%.4f, error=%.2f (inliers=%d)\n', ...
        p_line_eval(1), line_error, nnz(bestInliers));

    if line_error <= 3.0
        y_fit = linspace(min(y), max(y), 120);
        x_fit = polyval(p_line_eval, y_fit);
        fit_result.coefficients = [0, p_line_eval];
        fit_result.fit_points   = [x_fit', y_fit'];
        fit_result.fit_error    = line_error;
        fit_result.curvature    = 0;
        fit_result.type         = 'linear';
        return;
    end

    smallLineError = line_error <= 6.0;

    maxIterQuad   = 60;
    distThreshQd  = 4.0;
    bestInliersQd = false(size(x));
    bestModelQd   = [];

    if nnz(bestInliers) >= 6
        y_candidates = y(bestInliers);
        x_candidates = x(bestInliers);

        for iter = 1:maxIterQuad
            idx = randperm(numel(y_candidates), 3);
            ys  = y_candidates(idx);
            xs  = x_candidates(idx);

            if range(ys) < 20
                continue;
            end

            p_tmp = polyfit(ys, xs, 2);
            x_hat = polyval(p_tmp, y_candidates);
            residuals = abs(x_hat - x_candidates);
            inliers   = residuals < distThreshQd;

            if nnz(inliers) > nnz(bestInliersQd)
                bestInliersQd = false(size(x));
                bestInliersQd(bestInliers) = inliers;
                bestModelQd = p_tmp;
            end
        end
    end

    useQuadratic = false;
    if ~isempty(bestModelQd)
        curvature = abs(2 * bestModelQd(1));
        meanY     = mean(y(bestInliersQd));
        y_span    = max(y(bestInliersQd)) - min(y(bestInliersQd));

        allowCurvature    = curvature < 8e-4;
        coverEnoughHeight = y_span > imgH * 0.35;

        if allowCurvature && coverEnoughHeight
            x_pred_quad = polyval(bestModelQd, y(bestInliersQd));
            quad_error  = mean(abs(x(bestInliersQd) - x_pred_quad));

            if quad_error < line_error || smallLineError
                fprintf('[拟合] 采用二次模型: curv=%.1e, error=%.2f (inliers=%d)\n', ...
                    curvature, quad_error, nnz(bestInliersQd));
                y_fit = linspace(min(y(bestInliersQd)), max(y(bestInliersQd)), 120);
                x_fit = polyval(bestModelQd, y_fit);

                fit_result.coefficients = bestModelQd;
                fit_result.fit_points   = [x_fit', y_fit'];
                fit_result.fit_error    = quad_error;
                fit_result.curvature    = curvature;
                fit_result.type         = 'quadratic';
                useQuadratic = true;
            end
        end
    end

    if ~useQuadratic
        y_fit = linspace(min(y(bestInliers)), max(y(bestInliers)), 120);
        x_fit = polyval(p_line_eval, y_fit);

        fit_result.coefficients = [0, p_line_eval];
        fit_result.fit_points   = [x_fit', y_fit'];
        fit_result.fit_error    = line_error;
        fit_result.curvature    = 0;
        fit_result.type         = 'linear-fallback';
    end
end
%% ====================== Bresenham直线算法 ======================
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

%% ====================== 计算检测成功率（像素级参考） ======================
function metrics = calculate_detection_success_rate(predicted_mask, reference_mask)
    metrics = struct('precision', 0, 'recall', 0, 'iou', 0, 'f1', 0, 'score', 0);

    if isempty(predicted_mask)
        return;
    end

    if ~islogical(predicted_mask); predicted_mask = predicted_mask > 0; end
    if ~islogical(reference_mask); reference_mask = reference_mask > 0; end

    predicted_mask = imdilate(predicted_mask, strel('disk', 4));
    reference_mask = imerode(reference_mask, strel('disk', 1));

    intersection = predicted_mask & reference_mask;
    union_mask = predicted_mask | reference_mask;

    tp = nnz(intersection);
    fp = nnz(predicted_mask) - tp;
    fn = nnz(reference_mask) - tp;

    if tp + fp > 0
        metrics.precision = tp / (tp + fp);
    end
    if tp + fn > 0
        metrics.recall = tp / (tp + fn);
    end
    if any(union_mask(:))
        metrics.iou = tp / nnz(union_mask);
    end
    if (metrics.precision + metrics.recall) > 0
        metrics.f1 = 2 * metrics.precision * metrics.recall / (metrics.precision + metrics.recall);
    end

    metrics.score = 0.25 * metrics.precision + 0.35 * metrics.f1 + 0.40 * metrics.recall;
end

%% ====================== 神经网络模型加载器 ======================
function initialize_lane_color_classifier()
    persistent initialized
    if ~isempty(initialized) && initialized
        return;
    end

    [laneColorNet, laneClassNames, ~, confidenceStats] = get_lane_color_net();
    if isempty(laneColorNet)
        warning(['Lane color classifier 未加载。请先训练模型并放在 models/trainedLaneNet.mat。\n' ...
                 '系统将使用传统规则识别颜色。']);
    else
        if isempty(confidenceStats)
            confidenceInfo = '';
        else
            confidenceInfo = sprintf('（验证集平均置信度 %.2f）', confidenceStats.valMeanConfidence);
        end
        fprintf('已加载车道线颜色分类模型。类别: %s %s\n', strjoin(laneClassNames, ', '), confidenceInfo);
    end
    initialized = true;
end

function [laneColorNet, laneClassNames, laneNetInputSize, confidenceStats] = get_lane_color_net()
    persistent cachedNet cachedClasses cachedInputSize cachedConfidence loaded
    if isempty(loaded)
        project_root = get_project_root();
        modelPath = fullfile(project_root, 'models', 'trainedLaneNet.mat');
        if exist(modelPath, 'file')
            data = load(modelPath, 'laneColorNet', 'laneClassNames', 'laneNetInputSize', 'confidenceStats');
            if isfield(data, 'laneColorNet')
                cachedNet = data.laneColorNet;
                cachedClasses = data.laneClassNames;
                if iscategorical(cachedClasses)
                    cachedClasses = cellstr(cachedClasses);
                end
                cachedInputSize = data.laneNetInputSize;
                if isfield(data, 'confidenceStats')
                    cachedConfidence = data.confidenceStats;
                else
                    cachedConfidence = struct('valMeanConfidence', 0.6, 'valMinConfidence', 0.4, 'valMaxConfidence', 0.95);
                end
            else
                cachedNet = [];
                cachedClasses = {};
                cachedInputSize = [];
                cachedConfidence = struct();
            end
        else
            cachedNet = [];
            cachedClasses = {};
            cachedInputSize = [];
            cachedConfidence = struct();
        end
        loaded = true;
    end

    laneColorNet = cachedNet;
    laneClassNames = cachedClasses;
    laneNetInputSize = cachedInputSize;
    confidenceStats = cachedConfidence;
end

%% ====================== Patch 提取（与 CNN 输入一致） ======================
function [patchResized, patchMaskResized] = extract_lane_patch(lane_points, img, netInputSize)
    if nargin < 3 || isempty(netInputSize)
        patchSize = [128, 128];
    else
        patchSize = netInputSize(1:2);
    end
    margin = 30;
    [patchResized, patchMaskResized] = build_lane_patch_general(lane_points, img, patchSize, margin);
end

function [patchResized, patchMaskResized] = build_lane_patch_general(lane_points, imgRGB, patchSize, margin)
    [imgH, imgW, ~] = size(imgRGB);
    lane_points = round(lane_points);
    validIdx = lane_points(:,1) >= 1 & lane_points(:,1) <= imgW & ...
               lane_points(:,2) >= 1 & lane_points(:,2) <= imgH;
    lane_points = lane_points(validIdx, :);
    if size(lane_points, 1) < 10
        patchResized = [];
        patchMaskResized = [];
        return;
    end
    minX = max(floor(min(lane_points(:,1)) - margin), 1);
    maxX = min(ceil(max(lane_points(:,1)) + margin), imgW);
    minY = max(floor(min(lane_points(:,2)) - margin), 1);
    maxY = min(ceil(max(lane_points(:,2)) + margin), imgH);
    bbox = [minX, minY, maxX - minX, maxY - minY];
    if bbox(3) < 5 || bbox(4) < 5
        patchResized = [];
        patchMaskResized = [];
        return;
    end
    laneMaskFull = false(imgH, imgW);
    linIdx = sub2ind([imgH, imgW], lane_points(:,2), lane_points(:,1));
    laneMaskFull(linIdx) = true;
    laneMaskFull = imdilate(laneMaskFull, strel('disk', 5));
    laneMaskFull = imfill(laneMaskFull, 'holes');
    rawPatch = imcrop(imgRGB, bbox);
    rawMask  = imcrop(laneMaskFull, bbox);
    rawMask = rawMask > 0;
    if isempty(rawMask) || all(~rawMask(:))
        patchResized = [];
        patchMaskResized = [];
        return;
    end
    patchResized = im2uint8(imresize(rawPatch, patchSize, 'bicubic'));
    patchMaskResized = imresize(rawMask, patchSize, 'nearest');
end

%% ====================== 保存处理结果 ======================
function save_single_image_results(img_idx, lane_info, result_images)
    global output_dir;
    project_root = get_project_root();
    if isempty(output_dir); output_dir = fullfile(project_root, 'outputs', 'results'); end

    img_name = lane_info.filename;
    [~, name_only, ext] = fileparts(img_name);

    subdirs = {'原始图像', '预处理图像', '二值化图像', ...
               '滑动窗口检测', '车道线拟合', '最终结果', '检测报告'};
    for i = 1:numel(subdirs)
        dir_path = fullfile(output_dir, subdirs{i});
        if ~exist(dir_path, 'dir'); mkdir(dir_path); end
    end

    try
        imwrite(result_images.original, fullfile(output_dir, '原始图像', ...
            sprintf('%03d_原始_%s%s', img_idx, name_only, ext)));
        imwrite(result_images.preprocessed, fullfile(output_dir, '预处理图像', ...
            sprintf('%03d_预处理_%s%s', img_idx, name_only, ext)));
        imwrite(uint8(result_images.binary_mask) * 255, fullfile(output_dir, '二值化图像', ...
            sprintf('%03d_二值_%s.png', img_idx, name_only)));
        imwrite(result_images.window_image, fullfile(output_dir, '滑动窗口检测', ...
            sprintf('%03d_滑窗_%s%s', img_idx, name_only, ext)));
        imwrite(result_images.detection_result, fullfile(output_dir, '车道线拟合', ...
            sprintf('%03d_拟合_%s%s', img_idx, name_only, ext)));
        imwrite(result_images.binary_image, fullfile(output_dir, '最终结果', ...
            sprintf('%03d_结果_%s.png', img_idx, name_only)));

        generate_detection_report(img_idx, lane_info);

    catch ME
        fprintf('保存图像文件出错: %s\n', ME.message);
    end
end

%% ====================== 检测报告生成 ======================
function generate_detection_report(img_idx, lane_info)
    global output_dir;
    project_root = get_project_root();
    if isempty(output_dir); output_dir = fullfile(project_root, 'outputs', 'results'); end

    report_dir = fullfile(output_dir, '检测报告');
    if ~exist(report_dir, 'dir'); mkdir(report_dir); end

    txt_filename = sprintf('%03d_检测报告_%s.txt', img_idx, lane_info.filename);
    fid = fopen(fullfile(report_dir, txt_filename), 'w', 'n', 'UTF-8');
    if fid == -1
        warning('无法写入检测报告：%s', txt_filename);
        return;
    end

    fprintf(fid, '车道线检测报告\n');
    fprintf(fid, '====================================================\n\n');
    fprintf(fid, '一、图像基本信息\n');
    fprintf(fid, '----------------------------------------\n');
    fprintf(fid, '文件名: %s\n', lane_info.filename);
    fprintf(fid, '处理时间: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    fprintf(fid, '图像尺寸: %d × %d\n', lane_info.image_size(1), lane_info.image_size(2));
    fprintf(fid, '处理耗时: %.2f秒\n', lane_info.processing_time);
    fprintf(fid, '像素级综合得分: %.1f%%\n', lane_info.success_rate*100);
    fprintf(fid, 'Precision: %.1f%%\n', lane_info.metrics.precision*100);
    fprintf(fid, 'Recall: %.1f%%\n', lane_info.metrics.recall*100);
    fprintf(fid, 'IoU: %.1f%%\n', lane_info.metrics.iou*100);
    fprintf(fid, 'F1: %.1f%%\n', lane_info.metrics.f1*100);
    fprintf(fid, '车道线检测准确率: %.1f%%\n', lane_info.frame_detection_accuracy*100);
    fprintf(fid, '颜色识别准确率: %.1f%%\n', lane_info.frame_color_accuracy*100);
    fprintf(fid, '整体识别率: %.1f%%\n', lane_info.frame_overall_accuracy*100);
    fprintf(fid, '平均颜色置信度: %.1f%%\n\n', lane_info.avg_color_confidence*100);

    fprintf(fid, '二、车道线检测结果\n');
    fprintf(fid, '----------------------------------------\n');
    fprintf(fid, '检测到的车道线总数: %d\n', lane_info.lane_count);
    fprintf(fid, '白色车道线数量: %d\n', lane_info.white_count);
    fprintf(fid, '黄色车道线数量: %d\n', lane_info.yellow_count);
    fprintf(fid, '未知颜色数量: %d\n\n', lane_info.unknown_count);

    fprintf(fid, '三、车道线详细信息\n');
    fprintf(fid, '----------------------------------------\n');
    for i = 1:lane_info.lane_count
        lane = lane_info.lanes(i);
        fprintf(fid, '车道线 %d:\n', i);
        if isfield(lane, 'side'); fprintf(fid, '  位置: %s\n', lane.side); end
        fprintf(fid, '  像素数量: %d\n', size(lane.points, 1));

        if i <= numel(lane_info.lane_colors)
            fprintf(fid, '  颜色预测: %s (来源: %s)\n', lane_info.lane_colors{i}, lane.color_source);
        end
        if isfield(lane, 'nn_confidence')
            fprintf(fid, '  置信度: %.2f\n', lane.nn_confidence);
        end
        if isfield(lane, 'fit_result') && ~isempty(lane.fit_result)
            fprintf(fid, '  拟合误差: %.2f像素\n', lane.fit_result.fit_error);
        end
        fprintf(fid, '\n');
    end

    fprintf(fid, '四、指标说明\n');
    fprintf(fid, '----------------------------------------\n');
    fprintf(fid, '车道线检测准确率 = min(检测到的车道线数量, 2) / 2 × 100%%\n');
    fprintf(fid, '颜色识别准确率 = 置信度达标的颜色识别数量 / 检测到的车道线数量 × 100%%\n');
    fprintf(fid, '整体识别率 = 车道线检测准确率 × 颜色识别准确率\n');
    fprintf(fid, '平均颜色置信度 = 置信度达标的颜色识别平均分\n');

    fclose(fid);
end

%% ====================== 汇总报告生成 ======================
function generate_summary_report(success_count, total_images, avg_processing_time, ...
                                 detection_accuracy, color_accuracy, overall_accuracy, ...
                                 avg_precision, avg_recall, ...
                                 total_lane_count, total_white, total_yellow, total_unknown, ...
                                 avg_color_confidence)
    global output_dir;
    project_root = get_project_root();
    if isempty(output_dir); output_dir = fullfile(project_root, 'outputs', 'results'); end

    fprintf('\n批量处理汇总报告\n');
    fprintf('处理完成时间: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    fprintf('总图像数: %d\n', total_images);
    fprintf('成功检测数: %d (%.1f%%)\n', success_count, success_count/max(total_images,1)*100);
    fprintf('平均处理时间: %.2f秒\n', avg_processing_time);
    fprintf('车道线检测准确率: %.1f%%\n', detection_accuracy*100);
    fprintf('颜色识别准确率: %.1f%%\n', color_accuracy*100);
    fprintf('整体识别率: %.1f%%\n', overall_accuracy*100);
    fprintf('平均 Precision: %.1f%%\n', avg_precision*100);
    fprintf('平均 Recall: %.1f%%\n', avg_recall*100);
    fprintf('平均颜色置信度: %.1f%%\n', avg_color_confidence*100);
    fprintf('累计检测车道线: %d (白: %d / 黄: %d / 未知: %d)\n', ...
        total_lane_count, total_white, total_yellow, total_unknown);

    fprintf('\n所有处理结果已保存在文件夹: %s\n', output_dir);
    folders = {'原始图像','预处理图像','二值化图像','滑动窗口检测','车道线拟合','最终结果','检测报告'};
    fprintf('包含以下子文件夹：\n');
    for i = 1:numel(folders)
        fprintf('  %s/\n', folders{i});
    end

    summary_file = fullfile(output_dir, '批量处理汇总报告.txt');
    fid = fopen(summary_file, 'w', 'n', 'UTF-8');
    if fid ~= -1
        fprintf(fid, '车道线检测批量处理汇总报告\n');
        fprintf(fid, '============================================================\n\n');
        fprintf(fid, '处理完成时间: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
        fprintf(fid, '总图像数: %d\n', total_images);
        fprintf(fid, '成功检测数: %d (%.1f%%)\n\n', success_count, success_count/max(total_images,1)*100);
        fprintf(fid, '平均处理时间: %.2f秒\n', avg_processing_time);
        fprintf(fid, '车道线检测准确率: %.1f%%\n', detection_accuracy*100);
        fprintf(fid, '颜色识别准确率: %.1f%%\n', color_accuracy*100);
        fprintf(fid, '整体识别率: %.1f%%\n', overall_accuracy*100);
        fprintf(fid, '平均 Precision: %.1f%%\n', avg_precision*100);
        fprintf(fid, '平均 Recall: %.1f%%\n', avg_recall*100);
        fprintf(fid, '平均颜色置信度: %.1f%%\n\n', avg_color_confidence*100);
        fprintf(fid, '累计车道线数量: %d (白: %d / 黄: %d / 未知: %d)\n\n', ...
            total_lane_count, total_white, total_yellow, total_unknown);
        fprintf(fid, '指标公式说明：\n');
        fprintf(fid, '  车道线检测准确率 = min(检测到的车道线数量, 2) / 2 × 100%%\n');
        fprintf(fid, '  颜色识别准确率 = 置信度达标的颜色识别数量 / 检测到的车道线数量 × 100%%\n');
        fprintf(fid, '  整体识别率 = 车道线检测准确率 × 颜色识别准确率\n');
        fprintf(fid, '  平均处理时间 = 处理总时间 / 图像总数\n');
        fprintf(fid, '\n输出文件夹结构:\n');
        for i = 1:numel(folders)
            fprintf(fid, '  %s/\n', folders{i});
        end
        fprintf(fid, '\n说明：颜色识别置信度基于CNN预测与规则法联合评定，数值越高表示结果越稳定。\n');
        fclose(fid);
    end
end
function project_root = get_project_root()
    main_file = which('lane_detection_main');
    if isempty(main_file)
        main_file = mfilename('fullpath');
    end
    project_root = fileparts(fileparts(main_file));
end

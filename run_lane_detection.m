% Entry point for the lane detection system.
projectRoot = fileparts(mfilename('fullpath'));
addpath(fullfile(projectRoot, 'src'));
addpath(fullfile(projectRoot, 'scripts'));
run(fullfile(projectRoot, 'src', 'lane_detection_main.m'));
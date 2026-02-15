%% MASTER_RUN_ALL.m
% =========================================================================
% 联合仿真主控脚本 (Final Version)
% 1. 动态仿真: RUN_NR_FDD_Simulate.m (AMC, 时延扫描)
% 2. 极限测试: run_extreme_collision_test.m (导频碰撞, RFO)
% =========================================================================

clear; clc; close all;

fprintf('======================================================\n');
fprintf('   Starting Batch Simulation...\n');
fprintf('======================================================\n');

%% --- Step 1: 运行综合动态仿真 ---
fprintf('\n>>> [Step 1/2] Running: RUN_NR_FDD_Simulate.m ...\n');
try
    RUN_NR_FDD_Simulate;
    
    fprintf('   > Step 1 Done. Saving figures...\n');
    savefig(findall(0, 'Type', 'figure'), 'Results_Dynamic.fig');
catch ME
    fprintf('   [Error] Step 1 Failed: %s\n', ME.message);
    return;
end

%% --- Step 2: 运行极限碰撞测试 ---
fprintf('\n>>> [Step 2/2] Running: run_extreme_collision_test.m ...\n');
try
    run_extreme_collision_test; % 调用您的最新脚本
    fprintf('   > Step 2 Done.\n');
catch ME
    fprintf('   [Error] Step 2 Failed: %s\n', ME.message);
end

%% --- Step 3: 恢复显示 ---
fprintf('\n>>> Restoring all figures...\n');
uiopen('Results_Dynamic.fig', 1);

% 窗口平铺整理
FigList = findall(0, 'Type', 'figure');
for i = 1:length(FigList)
    set(FigList(i), 'Position', [50 + (i-1)*50, 50 + (i-1)*50, 800, 600]);
end

fprintf('\n=== All Simulations Completed Successfully ===\n');
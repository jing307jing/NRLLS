% =========================================================================
% run_extreme_collision_test.m
% 星地网络融合：导频碰撞解耦测试 (基于 异PCI 基准)
% =========================================================================
% 核心逻辑：
% 固定干扰能量 (INR=3dB)，仅改变干扰的“结构”（PCI/CellID）。
% 基准线：异 PCI 干扰 (Orthogonal Interference)。
% 对照组：同 PCI/CRS 碰撞 (Collision Interference)。
% =========================================================================

clear; clc; close all;

disp('=== 启动导频碰撞代价分析 (基准: 异PCI干扰) ===');

%% 1. 初始化
[SysParam, ~, Default_CHParam] = initialize_configure_parameters();

% --- 全局控制 ---
SysParam.slot_num = 1000;            
SysParam.Modulation = 'QPSK';      
SysParam.TargetCodeRate = 308/1024; % MCS 4

% 扫描范围
SNR_vec = -10 : 1 : 20;                
bler_results = zeros(4, length(SNR_vec)); 

% --- 固定环境 (控制变量) ---
Default_CHParam.Fixed_Delay_Samples = 0;   % 必须 0 时延，否则碰撞不成立
Default_CHParam.Enable_AMC = false;        % 锁定 QPSK
Target_INR = 3;                            % 所有 Case 干扰功率完全一致

% 服务小区 ID (NR)
Serving_NR_ID = 114; 
SysParam.ServingCellID = Serving_NR_ID; 

%% 2. 核心测试循环
% 我们构造 4 种干扰结构，能量完全相同，仅 ID 不同

TestConfig = struct('Name', {}, 'LTE_ID', {}, 'NR_ID', {}, 'Tag', {});

% Case 1: [基准] 异 PCI 干扰 (Safe Interference)
% LTE ID=200 (mod 6 != 0) -> CRS 错开
% NR ID=201 (!= 114) -> DMRS 正交
TestConfig(1).Name = 'Benchmark (Diff PCI, Safe)';
TestConfig(1).LTE_ID = 200; 
TestConfig(1).NR_ID  = 201; 
TestConfig(1).Tag = 'Benchmark';

% Case 2: 仅 LTE CRS 碰撞 (LTE Collision)
% LTE ID=120 (mod 6 = 0) -> CRS 撞击 NR DMRS
% NR ID=201 (安全)
TestConfig(2).Name = 'LTE Collision Only';
TestConfig(2).LTE_ID = 120; 
TestConfig(2).NR_ID  = 201; 
TestConfig(2).Tag = 'LTE_Col';

% Case 3: 仅 NR DMRS 碰撞 (NR Collision)
% LTE ID=200 (安全)
% NR ID=114 (同 PCI) -> 致命欺骗
TestConfig(3).Name = 'NR Collision Only';
TestConfig(3).LTE_ID = 200; 
TestConfig(3).NR_ID  = 114; 
TestConfig(3).Tag = 'NR_Col';

% Case 4: 混合双打 (All Collision)
% LTE ID=120 (撞) + NR ID=114 (撞)
TestConfig(4).Name = 'Combined Collision';
TestConfig(4).LTE_ID = 120; 
TestConfig(4).NR_ID  = 114; 
TestConfig(4).Tag = 'All_Col';

%% 3. 执行测试
for i = 1:length(TestConfig)
    case_cfg = TestConfig(i);
    fprintf('\n>>> Testing Case %d: %s \n', i, case_cfg.Name);
    
    % 构建参数
    SysParam_Run = SysParam;
    CHParam_Run  = Default_CHParam;
    
    % 统一设置 INR (所有组能量一致)
    CHParam_Run.Target_INR_dB = Target_INR;
    
    % 设置干扰 ID
    SysParam_Run.Interference.LTE_CellID = case_cfg.LTE_ID;
    SysParam_Run.Interference.NR_CellID  = case_cfg.NR_ID;
    
    CHParam_Run.Log_Tag = case_cfg.Tag;
    
    % 运行仿真
    [bler_results(i,:), ~, ~] = NR_Advanced_Process(SysParam_Run, CHParam_Run, SNR_vec);
end

%% 4. 科学绘图 (线性坐标 + 明确对比)
figure('Name', 'Pilot Collision Cost Analysis', 'Color', 'w', 'Position', [150, 150, 800, 600]);

% 1. 基准线 (蓝色实线 - 你的参考标准)
plot(SNR_vec, bler_results(1,:), 'o-', 'LineWidth', 2, 'Color', [0 0.4470 0.7410], ...
    'DisplayName', 'Benchmark (Diff PCI)');
hold on; grid on;

% 2. LTE 碰撞 (绿色 - 污染效应)
plot(SNR_vec, bler_results(2,:), 's--', 'LineWidth', 2, 'Color', [0.4660 0.6740 0.1880], ...
    'DisplayName', 'LTE CRS Collision');

% 3. NR 碰撞 (橙色 - 欺骗效应)
plot(SNR_vec, bler_results(3,:), '^--', 'LineWidth', 2, 'Color', [0.9290 0.6940 0.1250], ...
    'DisplayName', 'NR Same-PCI Collision');

% 4. 混合碰撞 (红色 - 极限压力)
plot(SNR_vec, bler_results(4,:), 'd-', 'LineWidth', 2.5, 'Color', [0.8500 0.3250 0.0980], ...
    'MarkerFaceColor', [0.8500 0.3250 0.0980], ...
    'DisplayName', 'Combined Collision');

% 辅助线
yline(0.1, '--k', 'Target 10%', 'HandleVisibility', 'off');
xline(0, ':k', 'HandleVisibility', 'off');

xlabel('SNR (dB)', 'FontSize', 12, 'FontWeight', 'bold');
ylabel('BLER (Linear)', 'FontSize', 12, 'FontWeight', 'bold');
title(sprintf('Cost of Pilot Collision (INR=%ddB, RFO=600Hz)', Target_INR), 'FontSize', 14);
legend('Location', 'northeast', 'FontSize', 10);

ylim([-0.05 1.1]); 
xlim([min(SNR_vec) max(SNR_vec)]);

fprintf('\n=== Analysis Complete ===\n');
fprintf('Interpretation Guide:\n');
fprintf('1. Gap between Blue and Green: Cost of LTE CRS pollution.\n');
fprintf('2. Gap between Blue and Orange: Cost of NR DMRS deception.\n');
fprintf('3. If Orange line stays flat (Error Floor), it proves system failure due to Pilot Spoofing.\n');
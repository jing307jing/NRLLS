%% RUN_PerfectCollision_Test.m (纯粹导频冲突影响评估)
clear; clc; close all;

%% 1. 初始化系统参数
[SysParam, ~, Default_CHParam] = initialize_configure_parameters();
SysParam.NRB_gnd = SysParam.NRB; 
SysParam.slot_num = 100; % 增加 Slot 数量以平滑高精度曲线

% [关键 1]：高精度扫描“瀑布区”，这是观测导频污染损失的唯一窗口
SNR_axis = -6 : 1 : 20; 

% 锁定服务小区 PCI
SysParam.ServingCellID = 114; % NR DMRS Type 1: 114 mod 2 = 0 -> 占用偶数子载波 0, 2, 4, 6...

%% 2. 精确配置冲突场景 (PCI 数学对齐)
TestCases = struct('Name', {}, 'LTE_PCI', {}, 'NR_PCI', {});

% Case 1: Baseline (无冲突)
% 干扰 LTE: 121 mod 6 = 1 -> CRS 在 1, 7, 13... (避开偶数)
% 干扰 NR : 115 mod 2 = 1 -> DMRS在 1, 3, 5... (避开偶数)
TestCases(1).Name    = 'Baseline (No Pilot Collision)';
TestCases(1).LTE_PCI = 121; TestCases(1).NR_PCI  = 115;

% Case 2: LTE CRS 部分冲突
% 干扰 LTE: 120 mod 6 = 0 -> CRS 在 0, 6, 12... (精准砸中服务小区 NR DMRS 的部分 RE)
TestCases(2).Name    = 'LTE CRS Partial Collision';
TestCases(2).LTE_PCI = 120; TestCases(2).NR_PCI  = 115;

% Case 3: NR DMRS 完全冲突
% 干扰 NR : 114 -> DMRS 时频位置与伪随机序列与服务小区 100% 完全相同
TestCases(3).Name    = 'NR DMRS Full Collision';
TestCases(3).LTE_PCI = 121; TestCases(3).NR_PCI  = 114;

Results_Collision = struct('Name', [], 'BLER', []);

%% 3. 核心仿真循环
% [关键 2]：维持你要求的合理干扰强度
Fixed_INR = 3; 

for i = 1:length(TestCases)
    current_case = TestCases(i);
    fprintf('\n--- [Testing: %s] ---\n', current_case.Name);
    
    SysParam_Test = SysParam;
    SysParam_Test.Interference.LTE_CellID = current_case.LTE_PCI; 
    SysParam_Test.Interference.NR_CellID  = current_case.NR_PCI; 
    
    CHParam_Test = Default_CHParam;
    CHParam_Test.Target_INR_dB = Fixed_INR; 
    CHParam_Test.Enable_AMC = false; % 强制使用 QPSK
    
    % ==========================================================
    % [关键 3]：缔造理论上最完美的重叠环境 (消除一切错位)
    % 1. 时域完美对齐
    CHParam_Test.Fixed_Delay_Samples = 0; 
    
    % 2. 频域完美对齐（彻底关闭卫星和干扰的多普勒，确保相对频差为绝对的 0 Hz）
    % 这样干扰子载波就能 100% 精准砸中信号子载波，没有任何能量弥散！
    CHParam_Test.Sat.MaxDoppler = 0; 
    CHParam_Test.Int.MaxDoppler = 0; 
    % ==========================================================
    
    [bler, ~, ~] = NR_Advanced_Process(SysParam_Test, CHParam_Test, SNR_axis);
    Results_Collision(i).Name = current_case.Name;
    Results_Collision(i).BLER = bler;
end

%% 4. 绘图：导频冲突代价分析
figure('Name', 'Impact of Pilot Collision (Perfect Alignment)', 'Color', 'w', 'Position', [100, 100, 700, 500]);
hold on; box on; grid on;
colors = [0 0.4470 0.7410; 0.9290 0.6940 0.1250; 0.8500 0.3250 0.0980]; 
markers = {'o', 's', '^'};

for i = 1:length(Results_Collision)
    plot(SNR_axis, Results_Collision(i).BLER, 'Color', colors(i,:), 'LineWidth', 2.5, ...
         'Marker', markers{i}, 'DisplayName', Results_Collision(i).Name);
end

% 标记 10% BLER 门限，用于观察 SNR 损失
yline(0.1, '--k', 'Target BLER=10%', 'LineWidth', 1.5);
ylim([1e-3, 1]);
set(gca, 'YScale', 'log'); % 对数坐标更能看清底部的分离

title(sprintf('Impact of Pilot Collision on Demodulation (INR = %d dB, Doppler = 0)', Fixed_INR));
xlabel('SNR (dB)'); 
ylabel('Block Error Rate (BLER)'); 
legend('Location', 'SouthWest', 'FontSize', 11);
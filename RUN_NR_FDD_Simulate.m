%% RUN_NR_FDD_Simulate.m
% =========================================================================
% 星地融合网络仿真：卫星链路抗干扰性能评估 (全物理时延扫描版)
% 
% 实验设计：
%   Exp A: 固定时延(0)，扫描 INR。
%   Exp B: 固定 INR(3dB)，扫描 8 个关键物理时延点 (0, CP倍数, 符号倍数, 真实时延)。
% =========================================================================

clear; clc; close all;

%% === 1. 初始化与配置 ===
[SysParam, ~, Default_CHParam] = initialize_configure_parameters();

% [关键物理参数]
Default_CHParam.Sat.MaxDoppler = 600;   % 强制残留频偏 600Hz
Default_CHParam.Enable_AMC = true;      % 开启 AMC
Default_CHParam.AMC_Type = 'Continuous';

% [仿真控制]
SysParam.slot_num = 1000;            % 仿真时长
SysParam.SNR_dB_min = -10;          % SNR 扫描起点
SysParam.SNR_dB_max = 20;          % SNR 扫描终点
SysParam.granularity = 1;        % 扫描步长

SNR_axis = SysParam.SNR_dB_min : SysParam.granularity : SysParam.SNR_dB_max;

fprintf('=== Simulation Start (Detailed Delay Analysis) ===\n');

%% === 2. 动态计算物理层时延参数 ===
% 基于 30kHz SCS 精确计算 CP 和 符号长度
tmpCarrier = nrCarrierConfig('SubcarrierSpacing', 30); 
tmpInfo = nrOFDMInfo(tmpCarrier);
SR = tmpInfo.SampleRate; 

Samples_CP = double(tmpInfo.CyclicPrefixLengths(2)); 
Samples_Symbol = double(tmpInfo.Nfft + Samples_CP);

Time_CP_ms = (Samples_CP / SR) * 1000;
Time_Symbol_ms = (Samples_Symbol / SR) * 1000;

fprintf('   [Phy Info] 1 CP = %.4f ms | 1 Symbol = %.4f ms\n', Time_CP_ms, Time_Symbol_ms);

% 数据容器
Results_Exp1 = struct('INR', [], 'BLER', [], 'MCS', []);
Results_Exp2 = struct('Delay', [], 'BLER', [], 'MCS', [], 'Label', []);

%% =============================================================
%% 实验 A：固定时延 (最差碰撞)，扫描 INR
%% =============================================================
fprintf('\n>>> Exp A: Varying INR (Fixed Delay = 0) <<<\n');

INR_Values = [-100, -3, 0, 3, 6]; 
Delay_Samples_A = 0; 

for i = 1:length(INR_Values)
    current_INR = INR_Values(i);
    CHParam_Run = Default_CHParam;
    CHParam_Run.Target_INR_dB = current_INR;
    CHParam_Run.Fixed_Delay_Samples = Delay_Samples_A;
    if current_INR == -100, CHParam_Run.Log_Tag = 'Ideal'; else, CHParam_Run.Log_Tag = sprintf('INR=%d', current_INR); end
    
    [bler_sat, mcs_log] = NR_Advanced_Process(SysParam, CHParam_Run, SNR_axis);
    
    Results_Exp1(i).INR = current_INR;
    Results_Exp1(i).BLER = bler_sat;
    Results_Exp1(i).MCS = mcs_log;
end

%% =============================================================
%% 实验 B：固定 INR=3dB，扫描 8 个特征时延
%% =============================================================
fprintf('\n>>> Exp B: Varying Delay (Fixed INR = 3 dB) <<<\n');

Fixed_INR = 3; 

% [核心修改] 8 个关键测试点
Delay_Config = [
    struct('val', 0,                'desc', '0 (Aligned)');       % 1. 最差
    struct('val', Time_CP_ms * 0.5, 'desc', '0.5 x CP');          % 2. 保护内 (预期最好)
    struct('val', Time_CP_ms * 1.0, 'desc', '1.0 x CP');          % 3. 临界点
    struct('val', Time_CP_ms * 1.5, 'desc', '1.5 x CP');          % 4. 崩溃区
    struct('val', Time_CP_ms * 2.0, 'desc', '2.0 x CP');          % 5. 深崩溃区
    struct('val', Time_Symbol_ms,   'desc', '1 Symbol');          % 6. 白化起点
    struct('val', Time_Symbol_ms*2, 'desc', '2 Symbols');         % 7. 深度白化
    struct('val', 1.83,             'desc', '1.83ms (Large)');    % 8. 真实物理时差
];

Samples_Per_ms = SysParam.sampling_rate / 1000;

for i = 1:length(Delay_Config)
    t_ms = Delay_Config(i).val;
    desc = Delay_Config(i).desc;
    
    current_samples = round(t_ms * Samples_Per_ms);
    CHParam_Run = Default_CHParam;
    CHParam_Run.Target_INR_dB = Fixed_INR;
    CHParam_Run.Fixed_Delay_Samples = current_samples;
    CHParam_Run.Log_Tag = sprintf('D=%.3f', t_ms);
    
    fprintf('   Testing: %-15s -> %.4f ms (%d samples)\n', desc, t_ms, current_samples);
    
    [bler_sat, mcs_log] = NR_Advanced_Process(SysParam, CHParam_Run, SNR_axis);
    
    Results_Exp2(i).Delay = t_ms;
    Results_Exp2(i).Label = desc;
    Results_Exp2(i).BLER = bler_sat;
    Results_Exp2(i).MCS = mcs_log;
end

%% =============================================================
%% 绘图分析 (线性坐标 0-1.1)
%% =============================================================
fprintf('\n>>> Rendering Final Plots... <<<\n');
mcs_map = containers.Map({'QPSK', '16QAM', '64QAM'}, [1, 2, 3]);

figure('Name', 'Satellite Link Performance Analysis', 'Color', 'w', 'Position', [100, 100, 1200, 800]);

% --- 面板 1: Exp A (Power Domain) ---
ax1_top = subplot(2, 2, 1); hold on; grid on; box on;
title('(a-1) BLER vs SNR (Varying INR)', 'FontSize', 11, 'FontWeight', 'bold');
ylabel('Sat BLER'); xlabel('Sat SNR (dB)');
ylim([-0.02 1.1]); 
colors_a = lines(length(Results_Exp1));

for i = 1:length(Results_Exp1)
    res = Results_Exp1(i);
    txt = sprintf('INR=%d dB', res.INR); if res.INR==-100, txt='Ideal (No Int)'; end
    plot(ax1_top, SNR_axis, res.BLER, 'Color', colors_a(i,:), 'LineWidth', 1.5, 'Marker', 'o', 'DisplayName', txt);
end
legend(ax1_top, 'Location', 'SouthWest', 'FontSize', 8);

% --- 面板 2: Exp B (Time Domain) ---
ax2_top = subplot(2, 2, 2); hold on; grid on; box on;
title('(b-1) BLER vs SNR (Detailed Delay Scan)', 'FontSize', 11, 'FontWeight', 'bold');
ylabel('Sat BLER'); xlabel('Sat SNR (dB)');
ylim([-0.02 1.1]); 
% 使用 jet 颜色表来区分 8 条线
colors_b = jet(length(Results_Exp2));

for i = 1:length(Results_Exp2)
    res = Results_Exp2(i);
    plot(ax2_top, SNR_axis, res.BLER, 'Color', colors_b(i,:), 'LineWidth', 1.5, 'DisplayName', res.Label);
end
legend(ax2_top, 'Location', 'SouthWest', 'FontSize', 8);

% --- 面板 3 & 4: AMC Response ---
ax1_bot = subplot(2, 2, 3); hold on; grid on; box on;
title('(a-2) AMC Response (INR)', 'FontSize', 11, 'FontWeight', 'bold');
yticks([1 2 3]); yticklabels({'QPSK', '16QAM', '64QAM'}); ylim([0.5 3.5]);

for i = 1:length(Results_Exp1)
    mcs_vals = zeros(1, length(Results_Exp1(i).MCS));
    for k=1:length(mcs_vals), if isKey(mcs_map, Results_Exp1(i).MCS{k}), mcs_vals(k)=mcs_map(Results_Exp1(i).MCS{k}); end; end
    stairs(ax1_bot, SNR_axis, mcs_vals, 'Color', colors_a(i,:), 'LineWidth', 2);
end

ax2_bot = subplot(2, 2, 4); hold on; grid on; box on;
title('(b-2) AMC Response (Delay)', 'FontSize', 11, 'FontWeight', 'bold');
yticks([1 2 3]); yticklabels({'QPSK', '16QAM', '64QAM'}); ylim([0.5 3.5]);

for i = 1:length(Results_Exp2)
    mcs_vals = zeros(1, length(Results_Exp2(i).MCS));
    for k=1:length(mcs_vals), if isKey(mcs_map, Results_Exp2(i).MCS{k}), mcs_vals(k)=mcs_map(Results_Exp2(i).MCS{k}); end; end
    stairs(ax2_bot, SNR_axis, mcs_vals, 'Color', colors_b(i,:), 'LineWidth', 2);
end

fprintf('\nDone. Analysis Complete.\n');
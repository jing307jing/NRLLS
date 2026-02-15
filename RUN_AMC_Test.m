%% RUN_AMC_Test.m
% 5G NTN 自适应调制 (AMC) 策略对比验证
%
% 场景：强干扰下 (INR=6dB)，对比以下两种策略的 BLER 性能：
% 1. Sporadic (偶发干扰): 忽略干扰，盲目使用高阶 MCS (基于 SNR)。
% 2. Continuous (连续干扰): 感知干扰，自适应降级 MCS (基于 SINR)。

clear; clc; close all;

% === 1. 初始化 ===
[SysParam, ~, ~] = initialize_configure_parameters();

% 仿真范围 (SNR -10~20dB)
SysParam.SNR_dB_min = -10;
SysParam.SNR_dB_max = 20;     
SysParam.granularity = 2;
SNR_axis = SysParam.SNR_dB_min : SysParam.granularity : SysParam.SNR_dB_max;
SysParam.slot_num = 100; 

% 干扰设置 (强干扰)
Fixed_INR = 6; 

fprintf('=== AMC Strategy Comparison (INR = %d dB) ===\n', Fixed_INR);

% 基础信道参数
CHParam_Base = struct();
CHParam_Base.Target_INR_dB = Fixed_INR;
CHParam_Base.Fixed_Delay_Samples = 0; 
% 【关键】开启 AMC 模式 (必须开启此开关，否则使用固定MCS)
CHParam_Base.Enable_AMC = true; 

%% === 2. 策略 A: 偶发干扰 (盲目自信) ===
fprintf('\n>>> Strategy A: Sporadic Mode (Use SNR) <<<\n');
CHParam_A = CHParam_Base;
CHParam_A.Interference_Type = 'Sporadic';

[bler_A, ~] = NR_Advanced_Process(SysParam, CHParam_A);

%% === 3. 策略 B: 连续干扰 (智能自适应) ===
fprintf('\n>>> Strategy B: Continuous Mode (Use SINR) <<<\n');
CHParam_B = CHParam_Base;
CHParam_B.Interference_Type = 'Continuous';

[bler_B, ~] = NR_Advanced_Process(SysParam, CHParam_B);

%% === 4. 绘图对比 ===
figure('Name', 'AMC Strategy Impact', 'Color', 'w');
plot(SNR_axis, bler_A, 'r-o', 'LineWidth', 2, 'MarkerFaceColor', 'r'); hold on;
plot(SNR_axis, bler_B, 'b-s', 'LineWidth', 2, 'MarkerFaceColor', 'b');
grid on;

title(sprintf('Impact of AMC Strategy under High Interference (INR=%ddB)', Fixed_INR));
xlabel('SNR (dB)');
ylabel('BLER');
legend('Sporadic (Metric=SNR)', 'Continuous (Metric=SINR)', 'Location', 'SouthWest');
ylim([-0.05 1.1]);
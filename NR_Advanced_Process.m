function [bler_sat, mcs_log, sinr_log] = NR_Advanced_Process(SysParam, CHParam, SNR_vec) 
% NR_ADVANCED_PROCESS (最终修复版：支持强制关闭 AMC)

    if nargin >= 3 && ~isempty(SNR_vec)
        SNR_dB_vec = SNR_vec;
    else
        SNR_dB_vec = SysParam.SNR_dB_min : SysParam.granularity : SysParam.SNR_dB_max;
    end
    
    bler_sat = zeros(1, length(SNR_dB_vec));
    mcs_log = cell(1, length(SNR_dB_vec)); 
    sinr_log = zeros(1, length(SNR_dB_vec));
    
    % === 1. 检查 AMC 开关 ===
    % 默认为开启，除非显式关闭
    Is_AMC_On = true;
    if isfield(CHParam, 'Enable_AMC') && ~CHParam.Enable_AMC
        Is_AMC_On = false;
    end

    % === 参数设置 ===
    alpha = 0.1;           
    dwell_limit = 10;      
    
    for SNR_index = 1 : length(SNR_dB_vec)
        current_SNR = SNR_dB_vec(SNR_index);
        
        current_INR = -100; 
        if isfield(CHParam, 'Target_INR_dB'), current_INR = CHParam.Target_INR_dB; end
        
        % === 状态初始化 ===
        % 1. 初始 SINR
        smooth_sinr = current_SNR;
        if current_INR > -90
             smooth_sinr = 10*log10(10^(current_SNR/10) / (1 + 10^(current_INR/10)));
        end
        
        % 2. 初始 MCS (分两种情况)
        if Is_AMC_On
            % 情况 A: AMC 开启 -> 查表决定初始值
            [current_mod, current_rate] = adaptive_mcs_selector(smooth_sinr);
        else
            % 情况 B: AMC 关闭 -> 强制使用 SysParam 里设定的固定值
            current_mod = SysParam.Modulation;
            current_rate = SysParam.TargetCodeRate;
        end
        
        dwell_timer = 0;   
        stats_sat = struct('total', 0, 'error', 0);
        
        log_str = 'Sat-Link';
        if isfield(CHParam, 'Log_Tag'), log_str = CHParam.Log_Tag; end
        fprintf(' Run: SNR=%5.1f | %-12s ... ', current_SNR, log_str);

        % === Slot 循环 ===
        SysParam_Run = SysParam;
        
        for slot_idx = 0 : SysParam.slot_num - 1
            
            % --- A. 应用 MCS ---
            SysParam_Run.Modulation = current_mod;
            SysParam_Run.TargetCodeRate = current_rate;
            
            % --- B. 物理层仿真 ---
            [TxData_Sat, TxConfig_Sat] = generate_nr_scheduling(SysParam_Run, slot_idx);
            [tx_waveform, ~] = tx_process_nr(TxData_Sat, TxConfig_Sat);
            
            [wave_lte, TxData_LTE] = generate_lte_interference(SysParam_Run, slot_idx);
            [wave_nr, ~]  = generate_nr_interference(SysParam_Run, slot_idx);
            
            [rx_waveform, ~] = channel_process_nr(tx_waveform, wave_lte, wave_nr, ...
                                                  SysParam_Run, CHParam, current_SNR, slot_idx);
            
            lte_tbs = 0; if isfield(TxData_LTE, 'tbs'), lte_tbs = TxData_LTE.tbs; end
            [res_sat, ~] = rx_process_nr(rx_waveform, SysParam_Run, ...
                                          TxConfig_Sat.carrier, TxConfig_Sat.pdsch, ...
                                          TxData_Sat.trblk_len, 0, lte_tbs);
            
            % --- C. 统计 ---
            stats_sat.total = stats_sat.total + 1;
            if res_sat.blkerr, stats_sat.error = stats_sat.error + 1; end
            
            % --- D. AMC 核心逻辑 (仅当开启时执行) ---
            if Is_AMC_On
                % 1. 测量
                snr_lin = 10^(current_SNR/10);
                if current_INR <= -90, inr_lin = 0; else, inr_lin = 10^(current_INR/10); end
                inst_sinr_dB = 10 * log10(snr_lin / (1 + inr_lin));
                
                % 2. 滤波与惩罚 (OLLA)
                if res_sat.blkerr
                    smooth_sinr = smooth_sinr - 3.0; 
                    dwell_timer = 0; 
                else
                    smooth_sinr = alpha * inst_sinr_dB + (1 - alpha) * smooth_sinr;
                end
                
                % 3. 切换判决
                if dwell_timer > 0
                    dwell_timer = dwell_timer - 1; 
                else
                    [target_mod, target_rate] = adaptive_mcs_selector(smooth_sinr);
                    
                    if ~strcmp(target_mod, current_mod) || target_rate ~= current_rate
                        current_mod = target_mod;
                        current_rate = target_rate;
                        dwell_timer = dwell_limit;
                    end
                end
            end % End of AMC Check
            
        end % End Slot Loop
        
        if stats_sat.total > 0
            bler_sat(SNR_index) = stats_sat.error / stats_sat.total;
        end
        mcs_log{SNR_index} = current_mod; 
        sinr_log(SNR_index) = smooth_sinr;
        
        fprintf('Est.SINR=%5.2f dB | MCS=%-5s | BLER=%.4f\n', ...
            smooth_sinr, current_mod, bler_sat(SNR_index));
        
    end 
end
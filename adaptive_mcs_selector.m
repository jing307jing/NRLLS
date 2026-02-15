function [mod_scheme, code_rate] = adaptive_mcs_selector(sinr_db)
% ADAPTIVE_MCS_SELECTOR (无状态查表版)
% 只负责根据输入的 SINR 返回对应的 MCS，不负责滤波和防抖。

    % 定义带有保护余量的门限 (针对 RFO 优化)
    % QPSK(0.12) -> QPSK(0.3) -> QPSK(0.6) -> 16QAM(0.48) -> 16QAM(0.64) -> 64QAM
    thresholds = [-4.0, 4.5, 11.5, 16.5, 24.0];
    
    if sinr_db < thresholds(1)
        mod_scheme = 'QPSK'; code_rate = 120/1024;
    elseif sinr_db < thresholds(2)
        mod_scheme = 'QPSK'; code_rate = 308/1024;
    elseif sinr_db < thresholds(3)
        mod_scheme = 'QPSK'; code_rate = 602/1024;
    elseif sinr_db < thresholds(4)
        mod_scheme = '16QAM'; code_rate = 490/1024;
    elseif sinr_db < thresholds(5)
        mod_scheme = '16QAM'; code_rate = 658/1024;
    else
        mod_scheme = '64QAM'; code_rate = 772/1024;
    end
end
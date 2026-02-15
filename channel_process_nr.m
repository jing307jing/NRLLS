function [rx_waveform, CHParam] = channel_process_nr(tx_waveform, wave_lte, wave_nr, SysParam, CHParam, SNR_dB, slot_index)
% CHANNEL_PROCESS_NR (最终多径版)
% 
% 功能：
% 1. 卫星信道：TDL-D 多径 + 几何大频偏 + 相位噪声
% 2. 干扰信道：瑞利衰落 + 随机/固定时延
% 3. 噪声：AWGN

    %% 1. 预处理
    tx_waveform = tx_waveform(:);
    L_sig = length(tx_waveform);
    
    %% 2. 卫星信道模拟 (已升级为 TDL-D 多径)
    
    % --- [A] 几何多普勒 (大频偏) ---
    % 模拟卫星高速运动导致的中心频率偏移 (几十 kHz)
    if isfield(CHParam, 'Sat') && isfield(CHParam.Sat, 'MaxDoppler') && CHParam.Sat.MaxDoppler > 0
        main_doppler = CHParam.Sat.MaxDoppler;
        % 加入微小随机扰动
        residual_doppler = main_doppler * 0.005 * (rand - 0.5); 
        total_doppler = main_doppler + residual_doppler;
        
        t = (0:L_sig-1).' / SysParam.sampling_rate;
        doppler_phasor = exp(1i * 2 * pi * total_doppler * t);
        
        % 记录实际频偏供接收机 (Genie) 使用
        CHParam.actual_doppler = main_doppler; 
    else
        doppler_phasor = ones(L_sig, 1);
        CHParam.actual_doppler = 0;
    end
    
    % --- [B] 多径衰落 (TDL Channel) ---
    % 检查参数是否存在，存在则使用 TDL，否则回退到平坦衰落(兼容旧代码)
    if isfield(CHParam, 'Sat') && isfield(CHParam.Sat, 'DelayProfile')
        
        % 1. 创建信道对象
        ntnChan = nrTDLChannel;
        ntnChan.DelayProfile = CHParam.Sat.DelayProfile; % 'TDL-D'
        ntnChan.DelaySpread = CHParam.Sat.DelaySpread;   % 100e-9
        ntnChan.TransmissionDirection = 'Downlink';
        ntnChan.NumTransmitAntennas = 1;
        ntnChan.NumReceiveAntennas = 1;
        ntnChan.SampleRate = SysParam.sampling_rate;
        
        % 2. 配置 K 因子
        if isfield(CHParam.Sat, 'K_factor_dB')
            ntnChan.KFactorScaling = true;
            ntnChan.KFactor = 10^(CHParam.Sat.K_factor_dB/10); 
        end
        
        % 3. 多普勒设置 (此处设为0，大频偏由外部 phasor 处理)
        ntnChan.MaximumDopplerShift = 0; 
        
        % 4. 通过信道
        % 加上保护间隔防止截断
        [tx_faded, ~] = ntnChan([tx_waveform; zeros(100,1)]);
        
        % 截取回原始长度
        tx_faded = tx_faded(1:L_sig);
        
    else
        % === 回退模式 (平坦衰落) ===
        % 如果 initialize 里没配 TDL 参数，就用这个旧逻辑
        if isfield(CHParam.Sat, 'K_factor_dB')
            K = 10^(CHParam.Sat.K_factor_dB/10);
            h_sat = (sqrt(K/(K+1)) + sqrt(1/(K+1)) * (randn+1i*randn)/sqrt(2));
        else
            h_sat = 1; 
        end
        tx_faded = tx_waveform * h_sat;
    end
    
    % --- [C] 叠加效应 (衰落 * 频偏 * 相噪) ---
    pn_level = 0.003; 
    phase_noise = cumsum(pn_level * randn(L_sig, 1)); 
    pn_phasor = exp(1i * phase_noise);
    
    rx_signal_sat = tx_faded .* doppler_phasor .* pn_phasor;
    
    %% 3. 计算功率基准
    % 计算信号功率 (用于定噪)
    p_sig = mean(abs(rx_signal_sat).^2);
    p_noise = p_sig / (10^(SNR_dB/10));
    
    %% 4. 干扰叠加 (保持原逻辑，兼容不同 INR)
    target_int_total_power = 0;
    if isfield(CHParam, 'Target_INR_dB')
        target_int_total_power = p_noise * 10^(CHParam.Target_INR_dB/10);
    end
    
    interference_accum = zeros(size(rx_signal_sat));
    wave_list = {wave_lte, wave_nr};
    valid_waves = {};
    
    for k = 1:length(wave_list)
        w = wave_list{k};
        if ~isempty(w)
            w = w(:);
            L = min(length(w), L_sig);
            w = w(1:L);
            if mean(abs(w).^2) > 1e-20, valid_waves{end+1} = w; end
        end
    end
    
    num_int = length(valid_waves);
    % --- [新增] 初始化干扰信道对象 ---
    % 仅当参数存在时创建，否则回退到平坦衰落
    use_int_tdl = isfield(CHParam, 'Int') && isfield(CHParam.Int, 'DelayProfile');
    if use_int_tdl && num_int > 0
        intChan = nrTDLChannel;
        intChan.DelayProfile = CHParam.Int.DelayProfile; % 'TDL-A'
        intChan.DelaySpread = CHParam.Int.DelaySpread;   % 300e-9
        intChan.TransmissionDirection = 'Downlink';
        intChan.NumTransmitAntennas = 1;
        intChan.NumReceiveAntennas = 1;
        intChan.SampleRate = SysParam.sampling_rate;
        intChan.MaximumDopplerShift = CHParam.Int.MaxDoppler; 
    end
    
    if num_int > 0 && target_int_total_power > 0
        p_per_int = target_int_total_power / num_int;
        
        for k = 1:num_int
            w = valid_waves{k};
            
            % 1. 时延模式处理 (宏观时延)
            if isfield(CHParam, 'Fixed_Delay_Samples')
                delay_samples = mod(CHParam.Fixed_Delay_Samples, length(w));
            else
                delay_samples = randi([0, length(w)-1]);
            end
            w_shifted = circshift(w, delay_samples);
            
            % 2. 通过信道 (微观多径)
            if use_int_tdl
                % 重置信道状态，确保不同干扰源/Slot 之间的独立性
                reset(intChan); 
                
                % 加保护间隔通过信道
                [w_faded_int, ~] = intChan([w_shifted; zeros(50,1)]);
                
                % 截断回原长度
                w_faded_int = w_faded_int(1:length(w_shifted));
            else
                % [回退] 旧的平坦瑞利衰落
                h_int = (randn + 1i*randn) / sqrt(2);
                w_faded_int = w_shifted * h_int;
            end
            
            % 3. 功率归一化与叠加
            p_raw = mean(abs(w_faded_int).^2);
            if p_raw > 0
                scale = sqrt(p_per_int / p_raw);
                L_w = length(w_faded_int);
                interference_accum(1:L_w) = interference_accum(1:L_w) + w_faded_int * scale;
            end
        end
        rx_signal_combined = rx_signal_sat + interference_accum;
    else
        rx_signal_combined = rx_signal_sat;
    end

    
    %% 5. 添加 AWGN
    scale_noise = sqrt(p_noise / 2); 
    noise = scale_noise * (randn(size(rx_signal_combined)) + 1i * randn(size(rx_signal_combined)));
    
    rx_waveform = rx_signal_combined + noise;

end
function PhysConfig = calculate_physical_scenarios(verbose)
    % CALCULATE_PHYSICAL_SCENARIOS (服务级真实版)
    % 
    % 场景定义：
    % 1. 卫星配置：高性能 LEO (EIRP = 75 dBm)
    % 2. 覆盖策略：服务仰角 30° ~ 90° (舍弃了极其恶劣的 15° 边缘)
    % 3. 目标：获得一个"手持终端能稳定入网"的真实 SNR 范围
    
    if nargin < 1, verbose = true; end 

    %% 1. 物理常数
    p.c = 299792458;        
    p.f_c = 2.0e9;          % 2GHz (S-Band)
    p.h_sat = 550;          % 550km 轨道
    p.R_e = 6371;           
    
    %% 2. 链路预算参数
    % 卫星发射能力 (High Power for Direct-to-Cell)
    p.tx_pow_sat_dbm = 75.0;  
    
    p.bw_mhz = 10;          
    p.nf_db = 7;            % 手机噪声系数
    p.noise_floor = -174 + 10*log10(p.bw_mhz*1e6) + p.nf_db; % ~ -97 dBm

    %% 3. 动力学计算
    G = 6.674e-11; M = 5.972e24;
    R_orbit = (p.R_e + p.h_sat) * 1000;
    v_sat = sqrt(G*M / R_orbit); 
    max_doppler = (v_sat/p.c) * p.f_c;

    %% 4. SNR 边界计算
    
    % === 场景 A: 理想情况 (Best Case / Center Beam) ===
    % 条件: 90度仰角 (头顶), LOS, 无人体损耗
    el_best = deg2rad(90);
    d_best_m = p.h_sat * 1000;
    fspl_best = 20*log10(d_best_m) + 20*log10(p.f_c) - 147.55;
    
    % 损耗: 大气(1dB)
    rx_best = p.tx_pow_sat_dbm - fspl_best - 1.0; 
    snr_max = rx_best - p.noise_floor;

    % === 场景 B: 业务边界 (Service Edge) ===
    % [修改] 将最低仰角提升至 30度 (符合这一仰角下树木遮挡减少的物理特性)
    el_worst = deg2rad(30);
    
    d_worst = sqrt((p.R_e*sin(el_worst))^2 + 2*p.R_e*p.h_sat + p.h_sat^2) - p.R_e*sin(el_worst);
    fspl_worst = 20*log10(d_worst*1000) + 20*log10(p.f_c) - 147.55;
    
    % 损耗修正: 
    % 30度仰角相对于15度，穿透树木的概率降低，杂波损耗(Clutter)从15dB下调至12dB
    % 人体损耗保持 3dB (手持)
    % 大气保持 1dB
    % 接收天线增益 -3dB (手机天线效率)
    loss_clutter_30deg = 12.0; 
    total_loss_worst = 1.0 + 3.0 + loss_clutter_30deg - (-3.0); 
    
    rx_worst = p.tx_pow_sat_dbm - fspl_worst - total_loss_worst;
    snr_min = rx_worst - p.noise_floor;

    %% 5. 打包输出
    PhysConfig.h_sat = p.h_sat;
    PhysConfig.velocity = v_sat;
    PhysConfig.max_doppler = max_doppler;
    
    % 取整输出
    PhysConfig.SNR_min = floor(snr_min); 
    PhysConfig.SNR_max = ceil(snr_max);
    PhysConfig.f_c = p.f_c;
    
    %% 6. 打印验证
    if verbose
        fprintf('\n=== 物理层计算 (服务级真实版) ===\n');
        fprintf('  Target Elev   : [30 deg, 90 deg]\n');
        fprintf('  EIRP Config   : %.1f dBm\n', p.tx_pow_sat_dbm);
        fprintf('------------------------------------------------\n');
        fprintf('  [Best Case]  El=90, LOS  -> SNR = %5.2f dB\n', snr_max);
        fprintf('  [Edge Case]  El=30, NLOS -> SNR = %5.2f dB\n', snr_min);
        fprintf('------------------------------------------------\n');
        fprintf('  >> Final Output Range: [%d, %d] dB\n', PhysConfig.SNR_min, PhysConfig.SNR_max);
    end
end
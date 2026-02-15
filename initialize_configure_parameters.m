function [ SysParam, AntParam, CHParam ] = initialize_configure_parameters()
% INITIALIZE_CONFIGURE_PARAMETERS (残留频偏版)

    %% 0. 获取真实的物理计算数据
    Phys = calculate_physical_scenarios(false); 

    %% 1. 卫星轨道与物理常数
    SysParam.version = '5G-NR-NTN-Residual-CFO'; 
    SysParam.Carrier_Frequency = Phys.f_c / 1e9; 
    
    SysParam.Sat.h = Phys.h_sat;             
    SysParam.Sat.R = 6371;            
    SysParam.Sat.velocity = Phys.velocity;   
    SysParam.Sat.fc = Phys.f_c;
    
    %% 2. 5G NR 物理层基础
    SysParam.SCS_kHz = 30; 
    SysParam.bandwidth = 10; 
    SysParam.NRB = 24;       
    SysParam.NRB_gnd = 24;   
    
    tmp = nrCarrierConfig; 
    tmp.SubcarrierSpacing = SysParam.SCS_kHz; 
    tmp.NSizeGrid = SysParam.NRB;
    SysParam.sampling_rate = nrOFDMInfo(tmp).SampleRate;
    SysParam.subframe_length = 1e-3;
    
    SysParam.Modulation = '16QAM'; 
    SysParam.TargetCodeRate = 490/1024; 
    SysParam.ServingCellID = 114; 
    SysParam.Interference.LTE_CellID = 200; 
    SysParam.Interference.NR_CellID  = 201; 

    %% 3. 天线配置
    AntParam.BS_ant_port_num = 1;       
    AntParam.UE_ant_port_num = 1;       
    
    %% 4. 信道模型配置 (TDL-D)
    CHParam.channel_model = 'Satellite_Hybrid'; 
    CHParam.Target_INR_dB = 0; 
    
    CHParam.Sat.DelayProfile = 'TDL-D';
    CHParam.Sat.DelaySpread = 100e-9; 
    CHParam.Sat.K_factor_dB = 3; 
    
    % ==========================================================
    % [核心修改点]：不再使用物理计算出的极高多普勒
    % 模拟网络侧已经做了理想预补偿，终端只剩下 600 Hz 的残留频偏
    % ==========================================================
    % 原代码: CHParam.Sat.MaxDoppler = Phys.max_doppler;
    CHParam.Sat.MaxDoppler = 600; 
    
    % 地面干扰信道配置 
    CHParam.Int.DelayProfile = 'TDL-A'; 
    CHParam.Int.DelaySpread = 300e-9; 
    CHParam.Int.MaxDoppler = 5;
    
    SysParam.Recommended_SNR_Min = Phys.SNR_min;
    SysParam.Recommended_SNR_Max = Phys.SNR_max;
end
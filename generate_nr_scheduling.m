function [TxData, TxConfig] = generate_nr_scheduling(SysParam, slot_index)
% GENERATE_NR_SCHEDULING (R2024b 适配版)
% 功能：生成 MAC 层调度信息（DCI, PDSCH 配置, 原始比特）

    %% 1. 载波配置
    carrier = nrCarrierConfig;
    carrier.SubcarrierSpacing = SysParam.SCS_kHz;
    carrier.NSizeGrid = SysParam.NRB;
    carrier.NSlot = slot_index; 
    % 使用服务小区 ID
    carrier.NCellID = SysParam.ServingCellID;

    %% 2. PDCCH (控制信道) 配置
    % CORESET 配置
    coreset = nrCORESETConfig;
    coreset.CORESETID = 1;
    coreset.Duration = 2;
    coreset.REGBundleSize = 6;
    coreset.CCEREGMapping = 'noninterleaved';
    % 频域资源：全带宽
    rbGroups = ceil(carrier.NSizeGrid / 6);
    coreset.FrequencyResources = [ones(1, rbGroups), zeros(1, 45-rbGroups)];
    
    % SearchSpace 配置
    ss = nrSearchSpaceConfig;
    ss.SearchSpaceID = 1;
    ss.CORESETID = 1;
    ss.SearchSpaceType = 'ue';
    ss.SlotPeriodAndOffset = [1, 0];
    ss.NumCandidates = [0 0 2 0 0]; % Aggregation Level 4
    
    % PDCCH 配置
    pdcch = nrPDCCHConfig;
    pdcch.NStartBWP = 0;
    pdcch.NSizeBWP = carrier.NSizeGrid;
    pdcch.CORESET = coreset;
    pdcch.SearchSpace = ss;
    pdcch.RNTI = 1;
    pdcch.AggregationLevel = 4;
    pdcch.AllocatedCandidate = 1;
    
    % 生成 DCI 比特 (根据资源量自适应)
    [pdcchInd, ~] = nrPDCCHResources(carrier, pdcch);
    if isempty(pdcchInd)
        dci_bits = [];
    else
        % QPSK: 2 bits per RE
        dci_bits = randi([0 1], length(pdcchInd) * 2, 1);
    end

    %% 3. PDSCH (数据信道) 配置
    pdsch = nrPDSCHConfig;
    pdsch.Modulation = SysParam.Modulation; 
    pdsch.NID = carrier.NCellID;
    pdsch.RNTI = pdcch.RNTI;
    
    % 资源分配 (避开 CORESET)
    pdsch.SymbolAllocation = [coreset.Duration, 14-coreset.Duration]; 
    pdsch.PRBSet = 0 : SysParam.NRB-1;
    
    pdsch.DMRS.DMRSConfigurationType = 1;
    pdsch.DMRS.DMRSAdditionalPosition = 1;
    
    % 计算传输块大小 (TBS)
    [~, pdschInfo] = nrPDSCHIndices(carrier, pdsch);
    if pdschInfo.G > 0
        trblklen = nrTBS(pdsch.Modulation, pdsch.NumLayers, ...
                         length(pdsch.PRBSet), pdschInfo.NREPerPRB, ...
                         SysParam.TargetCodeRate);
        trblk_bits = randi([0 1], trblklen, 1);
    else
        trblklen = 0;
        trblk_bits = [];
    end

    %% 4. SSB 配置 (每20ms发送)
    if mod(slot_index, 20) == 0
        ssb = struct();
        ssb.NCellID = carrier.NCellID;
        ssb.SSBIndex = 0; 
        ssb.DMRSTypeAPosition = 2; 
    else
        ssb = [];
    end

    %% 5. 输出打包
    TxData.trblk_bits = trblk_bits;
    TxData.trblk_len  = trblklen;
    TxData.dci_bits   = dci_bits;
    
    TxConfig.carrier = carrier;
    TxConfig.pdsch   = pdsch;
    TxConfig.pdcch   = pdcch;
    TxConfig.ssb     = ssb;
end
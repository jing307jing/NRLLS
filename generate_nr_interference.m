function [wave_nr, info_nr] = generate_nr_interference(SysParam, slot_index)
    %% 1. 载波配置 (对齐 24 RB)
    carrier = nrCarrierConfig;
    carrier.SubcarrierSpacing = 30; 
    carrier.NSizeGrid = SysParam.NRB_gnd; 
    carrier.NSlot = slot_index;
    
    % 优先读取解耦后的 ID，确保 Case 循环生效
    if isfield(SysParam.Interference, 'NR_CellID')
        carrier.NCellID = SysParam.Interference.NR_CellID;
    else
        carrier.NCellID = 201; 
    end

    grid = nrResourceGrid(carrier);

    %% 2. PDCCH 配置 (修复 BWP 报错关键点)
    pdcch = nrPDCCHConfig;
    % [关键修复]：显式限制 BWP 大小等于载波网格大小
    pdcch.NSizeBWP = carrier.NSizeGrid; 
    pdcch.NStartBWP = 0;
    
    % CORESET 配置 (确保频率资源不越界)
    coreset = nrCORESETConfig;
    coreset.Duration = 2;
    % 24 RB 对应 4 个 RB Group (每个 Group 6 RB)
    rbGroups = floor(carrier.NSizeGrid / 6);
    coreset.FrequencyResources = [ones(1, rbGroups), zeros(1, 45-rbGroups)];
    pdcch.CORESET = coreset;
    pdcch.RNTI = 65519;
    
    % 映射 PDCCH 资源 (含 DMRS)
    [ind, dmrsSym, dmrsInd] = nrPDCCHResources(carrier, pdcch);
    if ~isempty(ind)
        grid(ind) = nrPDCCH(randi([0 1], length(ind)*2, 1), carrier.NCellID, pdcch.RNTI);
        grid(dmrsInd) = dmrsSym;
    end

    %% 3. PDSCH 配置 (满载填充：触发 DMRS 序列碰撞)
    pdsch = nrPDSCHConfig;
    pdsch.NID = carrier.NCellID; 
    pdsch.PRBSet = 0 : carrier.NSizeGrid-1;
    pdsch.SymbolAllocation = [coreset.Duration, 14-coreset.Duration];
    
    % 强制对齐 DMRS 结构以触发碰撞
    pdsch.DMRS.DMRSConfigurationType = 1;
    pdsch.DMRS.DMRSAdditionalPosition = 1;
    
    % A. 映射 PDSCH DMRS (序列重叠的核心)
    dInd = nrPDSCHDMRSIndices(carrier, pdsch);
    dSym = nrPDSCHDMRS(carrier, pdsch);
    grid(dInd(dInd <= numel(grid))) = dSym(dInd <= numel(grid));
    
    % B. 填充随机 PDSCH 数据 RE (制造连续干扰压力)
    pInd = nrPDSCHIndices(carrier, pdsch);
    pSym = (1/sqrt(2))*(sign(randn(length(pInd),1)) + 1i*sign(randn(length(pInd),1)));
    grid(pInd(pInd <= numel(grid))) = pSym(pInd <= numel(grid));

    %% 4. OFDM 调制
    [wave_nr, info_nr] = nrOFDMModulate(carrier, grid);
end
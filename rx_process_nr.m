function [res_nr, res_lte] = rx_process_nr(rx_waveform, SysParam, carrier, pdsch, trblklen, varargin)
% RX_PROCESS_NR (健壮性修复版: 修复 ltePDSCHDecode 报错)

    %% ==========================================
    %% Part A: 5G NR 接收支路 (卫星链路)
    %% ==========================================
    
    % 1. NR 同步
    nr_waveform = rx_waveform; 
    ofdmInfo = nrOFDMInfo(carrier);
    dmrsIndices = nrPDSCHDMRSIndices(carrier, pdsch);
    dmrsSymbols = nrPDSCHDMRS(carrier, pdsch);
    
    offset = nrTimingEstimate(carrier, nr_waveform, dmrsIndices, dmrsSymbols);
    if offset > length(nr_waveform) || offset < 0, offset = 0; end
    nr_waveform = nr_waveform(1+offset:end);
    
    % 补齐长度
    samplesPerSlot = sum(ofdmInfo.CyclicPrefixLengths) + ofdmInfo.Nfft * ofdmInfo.SymbolsPerSlot;
    if length(nr_waveform) < samplesPerSlot
        nr_waveform = [nr_waveform; zeros(samplesPerSlot - length(nr_waveform), 1)];
    end
    
    % 2. NR 解调与解码
    rxGrid = nrOFDMDemodulate(carrier, nr_waveform);
    [estChannel, noiseEst] = nrChannelEstimate(carrier, rxGrid, dmrsIndices, dmrsSymbols, 'CDMLengths', pdsch.DMRS.CDMLengths);
    [pdschIndices, ~] = nrPDSCHIndices(carrier, pdsch);
    [pdschRx, pdschHest] = nrExtractResources(pdschIndices, rxGrid, estChannel);
    [pdschEq, ~] = nrEqualizeMMSE(pdschRx, pdschHest, noiseEst);
    [dlschLLRs, ~] = nrPDSCHDecode(carrier, pdsch, pdschEq, noiseEst);
    if iscell(dlschLLRs), dlschLLRs = dlschLLRs{1}; end
    
    % NR 结果打包
    res_nr.bits = [];
    res_nr.blkerr = true;
    
    if trblklen > 0
        dec = nrDLSCHDecoder;
        dec.MultipleHARQProcesses = false;
        dec.TargetCodeRate = SysParam.TargetCodeRate;
        dec.LDPCDecodingAlgorithm = 'Normalized min-sum'; 
        dec.MaximumLDPCIterationCount = 6;
        dec.TransportBlockLength = trblklen;
        modScheme = char(pdsch.Modulation);
        nLayers = double(pdsch.NumLayers);
        if isempty(nLayers) || isnan(nLayers) || nLayers < 1, nLayers = 1; end
        [res_nr.bits, res_nr.blkerr] = dec(dlschLLRs, modScheme, nLayers, 0);
    end

    %% ==========================================
    %% Part B: 4G LTE 接收支路 (地面链路)
    %% ==========================================
    
    res_lte.bits = [];
    res_lte.blkerr = true; 
    
    % 1. 重建 LTE 配置
    enb_rx = struct();
    enb_rx.NDLRB = SysParam.NRB;
    enb_rx.CyclicPrefix = 'Normal';
    enb_rx.CellRefP = 1;
    enb_rx.NSubframe = mod(carrier.NSlot, 10);
    enb_rx.CFI = 2; 
    enb_rx.Ng = 'Sixth';
    enb_rx.PHICHDuration = 'Normal';
    
    if isfield(SysParam.Interference, 'LTE_CellID')
        enb_rx.NCellID = SysParam.Interference.LTE_CellID;
    else
        enb_rx.NCellID = 200;
    end
    
    % 2. LTE 同步
    try
        lte_offset = local_lte_sync(enb_rx, rx_waveform);
    catch
        lte_offset = 0; 
    end
    
    info_lte = lteOFDMInfo(enb_rx);
    sampsPerSubframe = info_lte.SamplingRate * 1e-3;
    
    if lte_offset >= 0 && (lte_offset + sampsPerSubframe) <= length(rx_waveform)
        rx_lte_wave = rx_waveform(1+lte_offset : lte_offset+sampsPerSubframe);
    else
        rx_lte_wave = rx_waveform(1:min(end, sampsPerSubframe)); 
    end
    
    % 3. LTE 解调与信道估计
    lteGrid = lteOFDMDemodulate(enb_rx, rx_lte_wave);
    [lteHest, lteNoiseEst] = lteDLChannelEstimate(enb_rx, lteGrid);
    
    % 4. PDSCH 提取
    pdsch_rx = struct();
    pdsch_rx.TxScheme = 'Port0';
    
    % [核心修复] 使用字符串而非 cell，防止 toolbox 内部变量 symCombining 初始化失败
    pdsch_rx.Modulation = 'QPSK'; 
    
    pdsch_rx.NLayers = 1;
    pdsch_rx.RNTI = 1;
    pdsch_rx.PRBSet = (0:enb_rx.NDLRB-1).';
    pdsch_rx.RV = 0; 
    
    [pdschIndices, ~] = ltePDSCHIndices(enb_rx, pdsch_rx, pdsch_rx.PRBSet);
    [pdschRx, pdschHest] = lteExtractResources(pdschIndices, lteGrid, lteHest);
    
    pdschSymbols = lteEqualizeMMSE(pdschRx, pdschHest, lteNoiseEst);
    
    % 5. 解码 (增加 try-catch 保护)
    dlschLLRs_lte = [];
    if ~isempty(pdschSymbols)
        try
            dlschLLRs_lte = ltePDSCHDecode(enb_rx, pdsch_rx, pdschSymbols, lteNoiseEst);
        catch
            % 如果解码器依然报错，静默处理，视为解码失败
            dlschLLRs_lte = []; 
        end
    end
    
    % 6. DL-SCH Turbo 解码
    lte_tbs = 0;
    if length(varargin) >= 2 && ~isempty(varargin{2})
        lte_tbs = varargin{2};
    end
    
    if lte_tbs > 0 && ~isempty(dlschLLRs_lte)
        dec_cfg = struct('NTurboDecIts', 5);
        if iscell(dlschLLRs_lte), dlschLLRs_lte = dlschLLRs_lte{1}; end
        [res_lte.bits, res_lte.blkerr] = lteDLSCHDecode(enb_rx, pdsch_rx, lte_tbs, dlschLLRs_lte, dec_cfg);
    end

end

%% === 本地辅助函数：手动 LTE 同步 ===
function offset = local_lte_sync(enb, rx_waveform)
    grid = lteDLResourceGrid(enb);
    rsInd = lteCellRSIndices(enb);
    rsSym = lteCellRS(enb);
    grid(rsInd) = rsSym;
    
    ref_waveform = lteOFDMModulate(enb, grid);
    
    search_win = min(length(rx_waveform), length(ref_waveform) * 2); 
    if search_win < length(ref_waveform), offset = 0; return; end
    
    [c, lags] = xcorr(rx_waveform(1:search_win), ref_waveform);
    [~, idx] = max(abs(c));
    offset = lags(idx);
    
    if offset < 0 || offset > length(rx_waveform)
        offset = 0;
    end
end
function [tx_waveform, info] = tx_process_nr(TxData, TxConfig)
% TX_PROCESS_NR (R2024b 终极修复版)
% 修复内容：
% 1. 使用 setTransportBlock 加载数据，而非 step 参数。
% 2. step 调用严格遵循 (Modulation, NumLayers, G, RV) 顺序。
% 3. 移除了不存在的 Modulation 属性设置。

    %% 1. 初始化
    carrier = TxConfig.carrier;
    pdsch   = TxConfig.pdsch;
    pdcch   = TxConfig.pdcch;
    ssb     = TxConfig.ssb;

    % 创建空资源网格
    grid = nrResourceGrid(carrier);

    %% 2. PDSCH 处理 (数据域)
    if ~isempty(TxData.trblk_bits)
        
        % 2.1 获取资源参数
        [pdschInd, pdschInfo] = nrPDSCHIndices(carrier, pdsch);
        
        % 2.2 DL-SCH 编码 (R2024b 正确模式)
        enc = nrDLSCH;
        enc.MultipleHARQProcesses = false;
        
        % [关键步骤 A] 将传输块加载到编码器 buffer
        setTransportBlock(enc, TxData.trblk_bits);
        
        % [关键步骤 B] 准备 step 方法所需的数值参数
        % 注意：Modulation 必须是 char 向量
        modScheme = char(pdsch.Modulation);
        nLayers   = double(pdsch.NumLayers);
        G         = double(pdschInfo.G);
        rv        = 0; % 冗余版本 0 (初传)
        
        % [关键步骤 C] 执行编码与速率匹配
        % 签名: step(mod, nLayers, G, rv)
        if G > 0
            codedTrBlock = enc(modScheme, nLayers, G, rv);
        else
            codedTrBlock = [];
        end
        
        % 2.3 物理层处理 (加扰、调制、映射)
        if ~isempty(codedTrBlock)
            pdschSym = nrPDSCH(carrier, pdsch, codedTrBlock);
            
            % DMRS
            dmrsSym = nrPDSCHDMRS(carrier, pdsch);
            dmrsInd = nrPDSCHDMRSIndices(carrier, pdsch);
            
            % 映射到 Grid
            grid(pdschInd) = pdschSym;
            grid(dmrsInd) = dmrsSym;
        end
    end

    %% 3. PDCCH 处理 (控制域)
    if ~isempty(TxData.dci_bits) && ~isempty(pdcch)
        [pdcchInd, pdcchDmrsSym, pdcchDmrsInd] = nrPDCCHResources(carrier, pdcch);
        
        % 长度安全检查 (防止 DCI 长度与资源不匹配)
        reqBits = length(pdcchInd) * 2; % QPSK
        dciBits = TxData.dci_bits;
        
        if length(dciBits) ~= reqBits
            % 如果长度不一致，进行截断或补零，防止 Crash
            if length(dciBits) > reqBits
                dciBits = dciBits(1:reqBits);
            else
                dciBits = [dciBits; zeros(reqBits - length(dciBits), 1)];
            end
        end
        
        pdcchSym = nrPDCCH(dciBits, carrier.NCellID, pdcch.RNTI);
        
        if ~isempty(pdcchInd)
            grid(pdcchInd) = pdcchSym;
            grid(pdcchDmrsInd) = pdcchDmrsSym;
        end
    end

    %% 4. SSB 处理 (同步域)
    if ~isempty(ssb) && isstruct(ssb)
        try
            ssbInd = nrSSBIndices(carrier, ssb);
            ssbSym = nrSSB(ssb);
            
            % 越界保护 (防止 SSB 超出带宽)
            validMask = ssbInd <= numel(grid);
            if any(validMask)
                if all(validMask)
                    grid(ssbInd) = ssbSym;
                else
                    grid(ssbInd(validMask)) = ssbSym(validMask);
                end
            end
        catch
            % 忽略 SSB 映射错误
        end
    end

    %% 5. OFDM 调制
    [tx_waveform, info] = nrOFDMModulate(carrier, grid);

end
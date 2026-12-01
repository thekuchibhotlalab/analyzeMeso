%% Input: intAct is condition x animal; each cell is neuron x time x trial.
% Keep the same tracked neurons in the same order across all conditions.
% These labels assume Int-only rows S1L, S2R, S3L, S4R; edit to match your data.

%conditions=table(["T1_S1_L";"T1_S2_R";"T2_S3_L";"T2_S4_R"], ...
%    ["L";"R";"L";"R"],["T1";"T1";"T2";"T2"], ...
%    'VariableNames',{'conditionName','action','task'});

%conditions=table(["T1_S1_L";"T1_S2_R";"T2_S3_L";"T2_S4_R"], ...
%    ["L";"R";"L";"R"],["T1";"T1";"T2";"T2"], ...
%    'VariableNames',{'conditionName','action','task'});

%conditions=table(["Int_S1_L";"Int_S2_R";"Int_S3_L";"Int_S4_R"], ...
%    ["L";"R";"L";"R"],["T1";"T1";"T2";"T2"], ...
%    'VariableNames',{'conditionName','action','task'});

conditions=table(["T1_S1_L";"T1_S2_R";"T2_S3_L";"T2_S4_R";"Int_S1_L";"Int_S2_R";"Int_S3_L";"Int_S4_R"], ...
    ["L";"R";"L";"R";"L";"R";"L";"R"],["T1";"T1";"T2";"T2";"T1";"T1";"T2";"T2"], ...
    ["L";"L";"L";"L";"Int";"Int";"Int";"Int"], ...
    'VariableNames',{'conditionName','action','task','learning'});

%conditions=table(["T1L_S1_L";"T1L_S2_R";"T2E_S3_L";"T2E_S4_R";"T2L_S1_L";"T2L_S2_R";"T2L_S3_L";"T2L_S4_R";...
%    "Int_S1_L";"Int_S2_R";"Int_S3_L";"Int_S4_R"], ...
%    ["L";"R";"L";"R";"L";"R";"L";"R";"L";"R";"L";"R"],["T1";"T1";"T2";"T2";"T1";"T1";"T2";"T2";"T1";"T1";"T2";"T2"], ...
%    ["E";"E";"E";"E";"L";"L";"L";"L";"Int";"Int";"Int";"Int"], ...
%    'VariableNames',{'conditionName','action','task','learning'});

% Add the external MATLAB UMAP package once (adjust to your installation):
% add%path(genpath('C:\Users\zzhu34\Documents\GitHub\umap'));
% javaaddpath('C:\Users\zzhu34\Documents\GitHub\umap\util\suh.jar');

[cfg,plotCfg]=fn_neuralEmbeddingConfig();
% Legend/colorbars default to unique conditions.learning values, in row order.
% Optional display-name override (one name per unique learning phase):
%plotCfg.learningLabels=["Late","Interleaved"];
cfg.nComponents=2; % Choose 2 or 3: UMAP fits this many dimensions.
cfg.timeWindow=[-1.0 4.0];           % Whole trial, or e.g. [-0.5 1].
cfg.frameRate=15; cfg.eventFrame=31;
cfg.normalization='zscore';    % Already normalized input.
cfg.nNeighbors=160; cfg.minDist=0.4; cfg.metric='correlation';
plotCfg.layout='combined'; % Separate learning/time, task, and action panels.
plotCfg.taskActionTimeWindow=[-1 4]; % Plot-only filter; does not change UMAP fitting.
plotCfg.connectTime=false;   % Set true to join time bins within each condition.
% plotCfg.visible=false; plotCfg.savePath='B:\analysis\neuralEmbedding';

%plotCfg.savePath = 'B:\analysis\Int_T2E\neuralEmbedding';
%plotCfg.visible = false; % Save without displaying; true to also display
%plotCfg.prefix = 'Int_T2E'; % Optional filename prefix
cfg.nEpochs = 5000;
cfg.randomize = true; % Reproducible initialization

[embedding,figures]=fn_analyzeNeuralEmbedding(intAct,conditions,cfg,plotCfg);


% All panels reuse these coordinates; labels never influence the fit.
xyz=embedding.embedding;     % (nCondition*nSelectedTime) x 3
pointInfo=embedding.pointInfo;
pointLabels=embedding.pointLabels;
% [figures,files]=fn_plotNeuralEmbedding(embedding,plotCfg); % Replot without fitting.
% save('neuralEmbedding.mat','embedding'); % No graphics or trial arrays inside.
%save([plotCfg.savePath filesep 'embedding.mat'],'embedding');

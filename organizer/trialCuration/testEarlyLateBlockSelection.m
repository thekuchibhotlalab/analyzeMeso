function tests=testEarlyLateBlockSelection
tests=functiontests(localfunctions);
end
function setupOnce(t)
root=fileparts(mfilename('fullpath'));
t.applyFixture(matlab.unittest.fixtures.PathFixture(genpath(root)));
end
function testAcrossHistoryAndFilters(t)
T=fixture(); [cfg,B]=fn_earlyLateBlockTrialSelectionConfig(T);
verifyEqual(t,find(B.E_T1),[1;3]); verifyEqual(t,find(B.E_T2),[2;4]);
verifyEqual(t,find(B.E_Int),[5;8]); verifyEqual(t,find(B.L_T1),[6;9]);
verifyEqual(t,find(B.L_T2),[7;10]); verifyEqual(t,find(B.L_Int),[8;11]);
verifyEqual(t,numel(cfg.conditionDef),16);
verifyEqual(t,string({cfg.conditionDef([1 5 9 13]).name}),["E_T1_s1_L","E_Int_s1_L","L_T1_s1_L","L_Int_s1_L"]);
T.RT(1)=10; cfg.useRTFilter=true;
S=fn_selectTrialsByCondition(T,cfg.conditionDef,cfg);
verifyFalse(t,ismember(1,S(1).trials.sourceTrialRow));
verifyTrue(t,all(ismember(string(S(1).trials.sessionName),["1","3"])));
% Block keys survive table reordering; they are not fragile row indices.
U=T(end:-1:1,:); [cfg2,B2]=fn_earlyLateBlockTrialSelectionConfig(U);
verifyEqual(t,B2.sessionName,B.sessionName);
S2=fn_selectTrialsByCondition(U,cfg.conditionDef,cfg);
verifyEqual(t,sort(S2(1).trials.sessionName),sort(S(1).trials.sessionName));
verifyEqual(t,cfg2.conditionDef(1).blockKeys,cfg.conditionDef(1).blockKeys);
end
function testMissingBlocksAndNoInt(t)
T=fixture(); T=T(ismember(T.sessionName,["1","2","5"]),:);
[cfg,B]=fn_earlyLateBlockTrialSelectionConfig(T);
verifyEqual(t,sum(B.E_T1),1); verifyEqual(t,sum(B.L_T1),0);
S=fn_selectTrialsByCondition(T,cfg.conditionDef,cfg);
verifyEmpty(t,S(9).trials);
T=T(T.taskLabel~="Int",:);
verifyError(t,@()fn_earlyLateBlockTrialSelectionConfig(T),'trialCuration:NoIntBlocks');
end
function T=fixture()
labels=["T1","T2","T1","T2","Int","T1","T2","Int","T1","T2","Int"];
T=table();
for b=1:numel(labels)
    stimuli=repmat((1:4)',3,1); action=1+mod(stimuli+1,2); n=numel(stimuli);
    date=repmat(20260101,n,1); sessionName=repmat(string(b),n,1);
    sessionRec=repmat(b,n,1); trialInSession=(1:n)'; taskLabel=repmat(labels(b),n,1);
    dayLabel=repmat("Int",n,1); if b<5, dayLabel(:)="T2E"; end
    RT=repmat(.4,n,1); correct=true(n,1); miss=false(n,1);
    rows=table(date,sessionName,sessionRec,trialInSession,taskLabel,dayLabel,stimuli,action,RT,correct,miss);
    if isempty(T), T=rows; else, T=[T;rows]; end
end
end

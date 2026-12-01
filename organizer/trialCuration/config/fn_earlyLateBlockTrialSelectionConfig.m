function [cfg,blockAudit]=fn_earlyLateBlockTrialSelectionConfig(T,varargin)
%FN_EARLYLATEBLOCKTRIALSELECTIONCONFIG First/last blocks across ONE animal.
% Build this configuration separately for each animal's full trialInfo table.
% A block = date + sessionName; taskLabel identifies T1, T2 or Int.
% First T1/T2 blocks: before the first Int block, across all learning phases.
% Late blocks: within dayLabel Int (configurable InterleavedDayLabels).
p=inputParser;
addParameter(p,'NumBlocks',2,@(x)isnumeric(x)&&isscalar(x)&&isfinite(x)&&x>=1&&fix(x)==x);
addParameter(p,'InterleavedDayLabels',"Int",@(x)ischar(x)||isstring(x)||iscellstr(x));
parse(p,varargin{:}); n=p.Results.NumBlocks;
required={'date','sessionName','taskLabel','dayLabel','stimuli','action'};
assert(istable(T)&&all(ismember(required,T.Properties.VariableNames)), ...
    'trialCuration:BlockMetadata','Supply the full trialInfo with date, sessionName, taskLabel, dayLabel, stimuli and action.');
keys=table(string(T.date),string(T.sessionName),'VariableNames',{'date','sessionName'});
assert(all(~ismissing(keys.date)&~ismissing(keys.sessionName)), ...
    'trialCuration:BlockMetadata','Block date/sessionName cannot be missing.');
[blockAudit,first,group]=unique(keys,'rows','stable');
nb=height(blockAudit); blockAudit.firstTrialRow=first;
blockAudit.nTrials=accumarray(group,1,[nb 1]);
blockAudit.taskLabel=strings(nb,1); blockAudit.dayLabel=strings(nb,1);
for b=1:nb
    ix=group==b;
    task=unique(strtrim(string(T.taskLabel(ix)))); day=unique(strtrim(string(T.dayLabel(ix))));
    assert(numel(task)==1&&numel(day)==1,'trialCuration:BlockLabels', ...
        'Each date/sessionName block must have one taskLabel and one dayLabel.');
    blockAudit.taskLabel(b)=task; blockAudit.dayLabel(b)=day;
end
% Natural numeric session ordering avoids session 10 sorting before session 2.
order=nan(nb,1);
for b=1:nb
    digits=regexp(char(blockAudit.sessionName(b)),'\d+','match');
    if ~isempty(digits), order(b)=str2double(digits{end}); end
end
% Preserve date's native type for chronological ordering; row order breaks ties.
sortKey=table(T.date(first,:),order,first,'VariableNames',{'date','sessionOrder','firstRow'});
[~,ix]=sortrows(sortKey,{'date','sessionOrder','firstRow'}); blockAudit=blockAudit(ix,:);
blockAudit.blockRank=(1:nb)';
task=lower(blockAudit.taskLabel); firstInt=find(task=="int",1);
assert(~isempty(firstInt),'trialCuration:NoIntBlocks','No taskLabel Int block was found.');
late=ismember(lower(blockAudit.dayLabel),lower(string(p.Results.InterleavedDayLabels)));
flags={'E_T1','E_T2','E_Int','L_T1','L_T2','L_Int'};
types=["t1","t2","int","t1","t2","int"];
for k=1:6
    if k<=2, eligible=find(task==types(k)&blockAudit.blockRank<firstInt);
    elseif k==3, eligible=find(task=="int");
    else, eligible=find(task==types(k)&late); end
    if k<=3, chosen=eligible(1:min(n,numel(eligible)));
    else, chosen=eligible(max(1,numel(eligible)-n+1):end); end
    blockAudit.(flags{k})=false(nb,1); blockAudit.(flags{k})(chosen)=true;
    if numel(chosen)<n
        warning('trialCuration:FewerBlocks','%s: found %d of %d requested blocks; using those available.',flags{k},numel(chosen),n);
    end
end
for k=1:3
    if any(blockAudit.(flags{k})&blockAudit.(flags{k+3}))
        warning('trialCuration:OverlappingBlocks','%s and %s overlap; inspect blockAudit.',flags{k},flags{k+3});
    end
end
cfg=fn_T2E_Int_TrialSelectionConfig(); cfg.conditionDef=[];
% Two blocks may span only one learning phase or one day.
cfg.minSessionsPerStage=1;
% Keep all eligible blocks by default, while retaining normal tracking ranking.
% Switch back to 'auto' or set numSessions to intentionally trim this selection.
cfg.sessionCountMethod='fixed'; cfg.numSessions=Inf;
for k=1:6
    use=blockAudit.(flags{k});
    if types(k)=="t1", stimuli=[1 2]; elseif types(k)=="t2", stimuli=[3 4]; else, stimuli=1:4; end
    for stim=stimuli
        action=1+mod(stim+1,2); side="L"; if action==2, side="R"; end
        name=string(flags{k})+"_s"+stim+"_"+side;
        d=fn_trialCondition(name,unique(blockAudit.dayLabel(use),'stable'),[],stim,action);
        d.blockKeys=blockAudit(use,{'date','sessionName'});
        if isempty(cfg.conditionDef), cfg.conditionDef=d; else, cfg.conditionDef(end+1)=d; end
    end
end
% Persist the chronological behavioral-block audit with curated.cfg.
cfg.blockAudit=blockAudit;
end

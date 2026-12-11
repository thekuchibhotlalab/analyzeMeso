# Behavior: execution workflows, mathematical definitions, and Python dependencies

Source snapshot reviewed: 2026-12-10. This folder loads historical 2AFC behavior, separates training segments and plots performance/bias summaries. It is distinct from the organizer's neural-trial curation layer. Related guides: [organizer](../organizer/PYTHON_REBUILD_REFERENCE.md), [analysis](../analysis/PYTHON_REBUILD_REFERENCE.md), [preprocess](../preprocess/PYTHON_REBUILD_REFERENCE.md).

## Behavior schema

The table adapter in `fn_plotMesoBehavIndvidual` expects the numeric matrix's first 13 columns to be:

| Column | Field | Meaning |
|---:|---|---|
| 1 | date | Recording date |
| 2 | day | Training-day index |
| 3 | session | Within-day session identifier |
| 4 | trialNum | Original trial number |
| 5 | stimulus | Stimulus ID; S1/S2 belong to T1, S3/S4 to T2 |
| 6 | action | Actual response side |
| 7 | responseType | Outcome code; distinguish reward, probe, error and miss |
| 8–9 | stimulusTime, responseTime | Behavioral event times |
| 10–12 | stimulusFrame, responseFrame, rewardFrame | Imaging event-frame metadata |
| 13 | context | Experiment context |

The organizer's trialInfo uses some different names (for example `stimuli` rather than `stimulus`). Write an explicit schema adapter; do not depend on column position after a pandas join. Do not overwrite original session/trial IDs when creating sequential indices.

## Pipeline 1: one animal's complete learning history

1. Set `mouse` and a path to either `<mouse>_beh.mat` or raw `<mouse>_*_2AFCsession*.mat` files.
2. Call `[beh,summaryStatT1,summaryStatT2,summaryStatT1_interleave,summaryStatT2_interleave,block,blockType] = fn_plotMesoBehavIndvidual(mouse,datapath,plotFlag)`.
3. Its local `loadBehaviorTable` loads `beh`, or invokes `helper/fn_loadBehav` on raw sessions, converts numeric data to the 13-field table and checks required variables.
4. `fn_selBehavByTrial(...,'all',...)` computes the full-history summary and block/session representation. Additional calls for task1, task2 and interleave populate the separate returned summaries without extra figures.
5. Save tables and summary arrays separately from graphics. Use `plotMesoBehavior.m` as an editable driver, not as a generic batch API.

## Pipeline 2: raw-session consolidation and selection

1. `fn_loadBehav(ops)` finds files using mouse and datapath, applies optional date filters, removes invalid raw rows and prepends date/day/session identifiers. It pads unequal column counts with NaN before concatenation.
2. The older `fn_getBehav(ops)` uses `ops.behavPath` and can also generate legacy plots; its path field is not interchangeable with `fn_loadBehav`'s `datapath`.
3. `fn_selBehavByTrial` computes each day's stimulus composition. A day with >.65 T1 stimulus fraction is assigned to the T1 training subset; >.65 T2 fraction gives T2; neither gives the interleaved subset. This day-level rule differs from detecting every T1/T2/Int block within Int training days in organizer.
4. Select all, task1, task2, interleave or retrain. Local plotting/statistics helpers call the accuracy/bias and start/end utilities, using the global `learningCurveBin` (default100) and selected trial order.
5. Check short sequences and retraining boundaries explicitly. The current retraining split contains fragile indexing/control flow around `tempBreak`, and some summaries index the first 1000 entries unconditionally. These are observed porting risks, not validated behavior for all animals.

The local `fn_getStartEnd` takes the first 300 trials for its early summary, locates maximum smoothed accuracy in the interval from 1000 to 200 trials before the end, then evaluates a ±150-trial inclusive window around that location. `fn_getStartEndInterleave` locates peak accuracy smoothed with a 30-trial window and summarizes a clipped ±30-trial neighborhood. These are performance-selected summaries, not fixed unbiased estimates of the final training day. Its nested `getAcc` uses responseType==1 as correct, responseType==0 as miss, absolute bias and mean responseTime−stimulusTime among nonmiss trials.

**Ordering warning:** raw filenames/session suffixes are parsed in the loaders; some code reads only the last character of a session token. Verify multi-digit session order and IDs with test files before migrating. Explicit natural sorting and full numeric suffix parsing should be a deliberate compatibility decision, with any correction documented.

## Pipeline 3: across-animal summaries

1. Collect the seven outputs of `fn_plotMesoBehavIndvidual` for each animal.
2. Pad variable-length learning curves with NaN using `fn_cell2matFillNan` or a tested equivalent, retaining animal identity on the replicate dimension.
3. Plot individual curves and the cross-animal mean with ziyiFunction plotting helpers. Define whether errors represent animals, sessions or blocks before combining them.
4. `plotMesoBehavior.m` contains dataset-specific block exclusions and figure sections. Its multi-animal cellfun call requests six outputs although the current individual function returns seven with `beh` first; output positions must be reconciled before treating that section as a working batch analysis. The single-animal call above uses the current signature.

## Mathematical definitions and missing dependencies

- Side accuracy is correct responses divided by eligible responses for that side; misses/probes and outcome coding must follow the original helper, not an inferred convention.
- Choice-bias measure used by the current analysis family is Acc_L−Acc_R. It is not the same as the fraction of left choices minus right choices. The older behavior functions call `fn_getAccBiasSmooth` and related helpers, whose exact implementation is **not present in either checked-out repository** at this review. Their window edge behavior, eligibility and signal-detection corrections must be recovered before claiming exact behavior parity.
- Balanced accuracy is (Acc_L+Acc_R)/2 where the helper uses that convention. Action-rate displays often average arL and arR. Verify helper output ordering: older code uses different output positions in different calls.
- Reaction time should be defined from the actual event fields and units (usually responseTime−stimulusTime); compare to the organizer's RT rather than assuming equivalence.
- Conventional d′ = Φ⁻¹(hit rate)−Φ⁻¹(false-alarm rate) and criterion = −[Φ⁻¹(hit)+Φ⁻¹(false alarm)]/2 are mathematical background only. The missing helper's task mapping and extreme-rate correction are not verified here.
- SEM = sample SD/√N uses the actual count of nonmissing independent replicates. `ziyiFunction/math/fn_nansem` must be inspected for dimension and NaN counting; a NaN-padded curve's N varies with trial ordinal.
- A moving behavior window introduces serial dependence. Trial-level smoothed points are not independent animal replicates for statistical inference.

## Other files and execution notes

`testMesoBehavior.m` is an exploratory script with hard-coded dates/trial boundaries and plotting helpers; its name does not make it a MATLAB unit-test suite. `cutBehavioralData.m` crops a video between configured start/end seconds using VideoReader/VideoWriter, preserving frame rate. It does not filter behavior-table trials; replace with a tested video I/O utility in Python.

## Python rebuild sequence

1. Freeze raw-session fixtures, expected table rows and ID parsing.
2. Implement schema adapters and date/session ordering.
3. Locate the unresolved behavior statistics helpers in the original MATLAB environment (`which NAME -all`) and pin their algorithms/edge behavior.
4. Replace global learningCurveBin and workspace scripts with explicit configs and pure functions.
5. Port day/block selection and test short, missing, multi-digit-session and retraining cases.
6. Build across-animal summaries and plotting from returned tables; correct output-position mismatches explicitly.

The inventory below includes every file and local function in this folder and a directly/transitively reached ziyiFunction checklist. Plotting helpers can usually be replaced by Matplotlib; numerical, NaN, sorting and indexing behavior needs reference tests rather than name-only substitutions.


## Source inventory and coverage

This catalogue covers 7 non-archive source files. Any directory whose name contains `archive` (case-insensitive, including `archive_oldAnalysis` and `trialSelection_archive`) is excluded. `oldAnalysis`, `legacy`, and `_old` files outside archive directories remain listed and are labelled by their paths. Tests and scripts are included to expose fixtures and execution dependencies; they are not all analysis entry points.

The per-file ledger is derived from source declarations, leading contracts and selected executable statements. Mathematical family explanations above are reviewed descriptions; statement excerpts below are evidence, not complete algorithms. Named dependency edges are static candidates, not proof of runtime resolution. MATLAB can shadow functions on the path or dispatch methods dynamically.

| File | Role | Declared functions/methods |
|---|---|---:|
| [behavior/cutBehavioralData.m](cutBehavioralData.m) | MATLAB script | 0 |
| [behavior/fn_plotMesoBehavIndvidual.m](fn_plotMesoBehavIndvidual.m) | function | 2 |
| [behavior/helper/fn_getBehav.m](helper/fn_getBehav.m) | function | 3 |
| [behavior/helper/fn_loadBehav.m](helper/fn_loadBehav.m) | function | 2 |
| [behavior/helper/fn_selBehavByTrial.m](helper/fn_selBehavByTrial.m) | function | 10 |
| [behavior/plotMesoBehavior.m](plotMesoBehavior.m) | MATLAB script | 1 |
| [behavior/testMesoBehavior.m](testMesoBehavior.m) | MATLAB script | 2 |

## ziyiFunction translation checklist

Direct = referenced from a source file in this folder. Transitive = reached through another indexed source file, including helpers elsewhere in analyzeMeso. Examples/tests/legacy scripts also contribute dependencies; the shortest chain identifies why each helper is listed. This is a conservative static inventory, not a claim that every function runs in every configuration. Plotting helpers usually need behavioral replacement, not literal translation.

| ziyiFunction source | Reachability | Shortest dependency chain | Translation role |
|---|---|---|---|
| [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) | Direct | `fn_getBehav` → `fn_cell2mat` | Data structure, indexing or I/O parity |
| [ziyiFunction/cell/fn_cell2matFillNan.m](../../ziyiFunction/cell/fn_cell2matFillNan.m) | Direct | `plotMesoBehavior` → `fn_cell2matFillNan` | Data structure, indexing or I/O parity |
| [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m) | Direct | `plotMesoBehavior` → `fn_nansem` | Numerical/statistical or file-format implementation |
| [ziyiFunction/plot/bar/fn_plotComparison.m](../../ziyiFunction/plot/bar/fn_plotComparison.m) | Direct | `plotMesoBehavior` → `fn_plotComparison` | Visualization/export equivalent |
| [ziyiFunction/plot/color/fn_colorAlpha.m](../../ziyiFunction/plot/color/fn_colorAlpha.m) | Transitive | `fn_selBehavByTrial` → `matlabColors` → `fn_colorAlpha` | Visualization/export equivalent |
| [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) | Direct | `fn_selBehavByTrial` → `matlabColors` | Visualization/export equivalent |
| [ziyiFunction/plot/fn_plotMeanSampleLine.m](../../ziyiFunction/plot/fn_plotMeanSampleLine.m) | Direct | `plotMesoBehavior` → `fn_plotMeanSampleLine` | Visualization/export equivalent |
| [ziyiFunction/plot/refLine/fn_plotVertLine.m](../../ziyiFunction/plot/refLine/fn_plotVertLine.m) | Direct | `fn_selBehavByTrial` → `fn_plotVertLine` | Visualization/export equivalent |

### ziyiFunction contracts and numerical details

### `../ziyiFunction/cell/fn_cell2mat.m`

**Role:** function. **Source:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [mat,cellSize] = fn_cell2mat(C,dim)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_cell2mat`**, L1: `function [mat,cellSize] = fn_cell2mat(C,dim)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/cell/fn_cell2matFillNan.m`

**Role:** function. **Source:** [ziyiFunction/cell/fn_cell2matFillNan.m](../../ziyiFunction/cell/fn_cell2matFillNan.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [mat] = fn_cell2matFillNan(C)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_cell2matFillNan`**, L1: `function [mat] = fn_cell2matFillNan(C)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/math/fn_nansem.m`

**Role:** function. **Source:** [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function sem = fn_nansem(mat,dim)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L3
nanCount = sum(~isnan(mat));
% L4
sem = nanstd(mat)/sqrt(nanCount);
% L10
nanCount = sum(~isnan(mat),dim);
% L11
sem = nanstd(mat,0,dim)./sqrt(nanCount);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_nansem`**, L1: `function sem = fn_nansem(mat,dim)`
  - Operations: L3 `nanCount = sum(~isnan(mat));`; L4 `sem = nanstd(mat)/sqrt(nanCount);`; L10 `nanCount = sum(~isnan(mat),dim);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `../ziyiFunction/plot/bar/fn_plotComparison.m`

**Role:** function. **Source:** [ziyiFunction/plot/bar/fn_plotComparison.m](../../ziyiFunction/plot/bar/fn_plotComparison.m).

**Purpose / source contract:**

> p = inputParser;
> p.KeepUnmatched = true;
> p.addParameter('dotType', 'random')
> p.addParameter('lineType', 'line')
> p.addParameter('barType', 'none')
> p.addParameter('errorbarType', 'errorBar')
> p.addParameter('paired', false)
> p.addParameter('test', 'ttest')
> p.addParameter('barplotArgIn', {0.4,'EdgeColor',[0.2 0.2 0.2],'FaceColor','None','LineWidth',0.5})
> p.addParameter('errorbarArgIn', {'Color',[0.2 0.2 0.2],'LineWidth',1.5})
> p.addParameter('scatterArgIn', {15, [0.6 0.6 0.6],'filled'})
> p.addParameter('plotArgIn', {'Color',[0.6 0.6 0.6],'LineWidth',0.5})
> p.parse(varargin{:});

**Inputs → outputs (MATLAB signature):**

```matlab
function [p] = fn_plotComparison(data,varargin)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2matFillNan.m](../../ziyiFunction/cell/fn_cell2matFillNan.m); [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L18
p.KeepUnmatched = true;
% L19
p.addParameter('meanType', 'mean')
% L20
p.addParameter('dotType', '')
% L21
p.addParameter('lineType', 'line')
% L22
p.addParameter('barType', 'none')
% L23
p.addParameter('compType', 'errorbar')
% L24
p.addParameter('paired', false)
% L25
p.addParameter('test', 'auto')
% L26
p.addParameter('barplotArgIn', {0.4,'EdgeColor',[0.2 0.2 0.2],'FaceColor','None','LineWidth',0.5})
% L27
p.addParameter('errorbarArgIn', {'Color',[0.2 0.2 0.2],'LineWidth',1.5})
% L28
p.addParameter('boxplotArgIn', {'Whisker',3})
% L29
p.addParameter('scatterArgIn', {15, [0.6 0.6 0.6],'filled'})
% L30
p.addParameter('plotArgIn', {'Color',[0.6 0.6 0.6],'LineWidth',0.5})
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L48
plotSEM = cellfun(@(x)(iqr(x)/sqrt(numel(x))*1.57),dataCell,'UniformOutput',true); %#ok<*NANMEAN>
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotComparison`**, L1: `function [p] = fn_plotComparison(data,varargin)` — p = inputParser; p.KeepUnmatched = true; p.addParameter('dotType', 'random') p.addParameter('lineType', 'line')
  - Operations: L48 `plotSEM = cellfun(@(x)(iqr(x)/sqrt(numel(x))*1.57),dataCell,'UniformOutput',true); %#ok<*NANMEAN>`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `../ziyiFunction/plot/color/fn_colorAlpha.m`

**Role:** function. **Source:** [ziyiFunction/plot/color/fn_colorAlpha.m](../../ziyiFunction/plot/color/fn_colorAlpha.m).

**Purpose / source contract:**

> color = [color colorAlpha];

**Inputs → outputs (MATLAB signature):**

```matlab
function color = fn_colorAlpha(color,colorAlpha)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_colorAlpha`**, L1: `function color = fn_colorAlpha(color,colorAlpha)` — color = [color colorAlpha];
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/plot/color/matlabColors.m`

**Role:** function. **Source:** [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function color = matlabColors(i, colorAlpha)
```

**Direct named dependencies:** [ziyiFunction/plot/color/fn_colorAlpha.m](../../ziyiFunction/plot/color/fn_colorAlpha.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`matlabColors`**, L1: `function color = matlabColors(i, colorAlpha)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/plot/fn_plotMeanSampleLine.m`

**Role:** function. **Source:** [ziyiFunction/plot/fn_plotMeanSampleLine.m](../../ziyiFunction/plot/fn_plotMeanSampleLine.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [f_mean, f_sample] = fn_plotMeanSampleLine(xdata,ydata, meanArg, lineArg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L7
yMean = nanmean(ydata,1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotMeanSampleLine`**, L1: `function [f_mean, f_sample] = fn_plotMeanSampleLine(xdata,ydata, meanArg, lineArg)`
  - Operations: L7 `yMean = nanmean(ydata,1);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `../ziyiFunction/plot/refLine/fn_plotVertLine.m`

**Role:** function. **Source:** [ziyiFunction/plot/refLine/fn_plotVertLine.m](../../ziyiFunction/plot/refLine/fn_plotVertLine.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotVertLine(xLoc,ylimm)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotVertLine`**, L1: `function fn_plotVertLine(xLoc,ylimm)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

## Unresolved custom dependencies

The following `fn_*` calls are not resolved to non-archive source files in either checkout. They may be missing, provided by another toolbox/repository, or dynamically bound. Do not implement them from the name alone. Validate with MATLAB `which NAME -all` in the original environment.

| Name | Referenced by |
|---|---|
| `fn_getAccBias` | [behavior/helper/fn_selBehavByTrial.m](helper/fn_selBehavByTrial.m); [behavior/testMesoBehavior.m](testMesoBehavior.m) |
| `fn_getAccBiasSmooth` | [behavior/helper/fn_getBehav.m](helper/fn_getBehav.m); [behavior/helper/fn_selBehavByTrial.m](helper/fn_selBehavByTrial.m); [behavior/testMesoBehavior.m](testMesoBehavior.m) |

## Per-file reference

### `behavior/cutBehavioralData.m`

**Role:** MATLAB script. **Source:** [behavior/cutBehavioralData.m](cutBehavioralData.m).

**Purpose / source contract:**

> --- 1. 参数设置 ---

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `VideoReader`: OpenCV/imageio/FFmpeg.
- `VideoWriter`: OpenCV/imageio/FFmpeg.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `behavior/fn_plotMesoBehavIndvidual.m`

**Role:** function. **Source:** [behavior/fn_plotMesoBehavIndvidual.m](fn_plotMesoBehavIndvidual.m).

**Purpose / source contract:**

> FN_PLOTMESOBEHAVINDVIDUAL Load and optionally plot one animal's behavior.
>   DATAPATH may be either:
>     1) a folder containing <mouse>_beh.mat, or
>     2) a folder containing the raw <mouse>_*_2AFCsession*.mat files.
> 
>   The returned BEH is always a table. Legacy numeric behavior matrices
>   are converted to the table layout expected by fn_selBehavByTrial.

**Inputs → outputs (MATLAB signature):**

```matlab
function [beh,summaryStatT1,summaryStatT2,summaryStatT1_interleave,  summaryStatT2_interleave,block,blockType] =  fn_plotMesoBehavIndvidual(mouse,datapath,plotFlag)
```

**Direct named dependencies:** [behavior/helper/fn_loadBehav.m](helper/fn_loadBehav.m); [behavior/helper/fn_selBehavByTrial.m](helper/fn_selBehavByTrial.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L49
ops.mouse = mouse;
% L50
ops.datapath = datapath;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L42: `loaded = load(behaviorFile,'beh');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotMesoBehavIndvidual`**, L1: `function [beh,summaryStatT1,summaryStatT2,summaryStatT1_interleave,  summaryStatT2_interleave,block,blockType] =  fn_plotMesoBehavIndvidual(mouse,datapath,plotFlag)` — FN_PLOTMESOBEHAVINDVIDUAL Load and optionally plot one animal's behavior.   DATAPATH may be either:     1) a folder containing <mouse>_beh.mat, or     2) a folder containing the raw <mouse>_*_2AFCsession*.mat files.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadBehaviorTable`**, L34: `function beh = loadBehaviorTable(mouse,datapath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `behavior/helper/fn_getBehav.m`

**Role:** function. **Source:** [behavior/helper/fn_getBehav.m](helper/fn_getBehav.m).

**Purpose / source contract:**

> ops.mouse (required) -- mouse name, 'zz142'
> ops.behavPath (required) -- location of data ['G:\ziyi\mesoData\' mouse '_behavior\matlab\']
> ops.plot -- flag for plotting
> ops.date -- date to plot, a cell of {}
> ops.dayRange -- range of dates to plot, an array of doubles [20231016, 20231104]

**Inputs → outputs (MATLAB signature):**

```matlab
function beh = fn_getBehav(ops)
```

**Direct named dependencies:** [helper_function/fn_catFillNan.m](../helper_function/fn_catFillNan.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L33: `load([ops.behavPath filesep filename{i}],'allData');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getBehav`**, L1: `function beh = fn_getBehav(ops)` — ops.mouse (required) -- mouse name, 'zz142' ops.behavPath (required) -- location of data ['G:\ziyi\mesoData\' mouse '_behavior\matlab\'] ops.plot -- flag for plotting ops.date -- date to plot, a cell of {}
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`makePlot`**, L91: `function  makePlot (beh)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`processAllData`**, L106: `function allData = processAllData(allData,dayCount,sessionCount,day)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `behavior/helper/fn_loadBehav.m`

**Role:** function. **Source:** [behavior/helper/fn_loadBehav.m](helper/fn_loadBehav.m).

**Purpose / source contract:**

> THIS IS THE OLDER VERSION OF beh = fn_getBehav(ops)

**Inputs → outputs (MATLAB signature):**

```matlab
function beh = fn_loadBehav(ops)
```

**Direct named dependencies:** [helper_function/fn_catFillNan.m](../helper_function/fn_catFillNan.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L9: `load([ops.datapath filesep filename{i}],'allData');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_loadBehav`**, L1: `function beh = fn_loadBehav(ops)` — THIS IS THE OLDER VERSION OF beh = fn_getBehav(ops)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`processAllData`**, L51: `function allData = processAllData(allData,dayCount,sessionCount,day)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `behavior/helper/fn_selBehavByTrial.m`

**Role:** function. **Source:** [behavior/helper/fn_selBehavByTrial.m](helper/fn_selBehavByTrial.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [selBeh,trialSelFlag, varargout] = fn_selBehavByTrial(beh,criteria,varargin)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/plot/refLine/fn_plotVertLine.m](../../ziyiFunction/plot/refLine/fn_plotVertLine.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L4
addParameter(p, 'plot', true);
% L5
addParameter(p, 'learningCurveBin', 100);
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
task1Stim(i) = mean(tempStim==1 | tempStim==2);
% L19
task2Stim(i) = mean(tempStim==3 | tempStim==4);
% L83
summaryStat.biasPre = max(abs(summaryStat.bias(1:1000)));
% L157
summaryStat.biasPre = max(abs(summaryStat.bias(1:1000)));
% L250
arPre = arL/2 + arR/2; rt = tempBeh.responseTime - tempBeh.stimulusTime; rtPre = mean(rt(tempBeh.responseType~=0));
% L251
biasPre = abs(biasPre);
% L265
arPre = arL/2 + arR/2; rtPre = tempBeh.responseTime - tempBeh.stimulusTime; rtPre = mean(rtPre(tempBeh.responseType~=0));
% L266
biasPre = abs(biasPre);
% L324
hasT1 = mean(ismember(stimuliInBlock, [1, 2]))>0.25;
% L327
hasT2 = mean(ismember(stimuliInBlock, [3, 4]))>0.25;
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_selBehavByTrial`**, L1: `function [selBeh,trialSelFlag, varargout] = fn_selBehavByTrial(beh,criteria,varargin)`
  - Operations: L18 `task1Stim(i) = mean(tempStim==1 | tempStim==2);`; L19 `task2Stim(i) = mean(tempStim==3 | tempStim==4);`

- **`makePlotTask1`**, L76: `function summaryStat = makePlotTask1(beh,daySplitFlag,plotFlag)`
  - Operations: L83 `summaryStat.biasPre = max(abs(summaryStat.bias(1:1000)));`

- **`makePlotRetrain`**, L115: `function summaryStat = makePlotRetrain(beh,daySplitFlag,plotFlag)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`makePlotTask2`**, L150: `function summaryStat = makePlotTask2(beh,daySplitFlag,plotFlag)`
  - Operations: L157 `summaryStat.biasPre = max(abs(summaryStat.bias(1:1000)));`

- **`makePlotInterleave`**, L188: `function [summaryStatT1, summaryStatT2,block,varargout] = makePlotInterleave(beh,daySplitFlag,plotFlag)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_getStartEnd`**, L235: `function [accPre, arPre, rtPre,accPost, arPost, rtPost,biasPost] = fn_getStartEnd(beh,acc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getAcc`**, L247: `function [accPre, arPre, rtPre,biasPre] = getAcc(beh, idx)`
  - Operations: L250 `arPre = arL/2 + arR/2; rt = tempBeh.responseTime - tempBeh.stimulusTime; rtPre = mean(rt(tempBeh.responseType~=0));`; L251 `biasPre = abs(biasPre);`

- **`fn_getStartEndInterleave`**, L255: `function [acc, ar, rt,bias] = fn_getStartEndInterleave(beh,task)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getAcc`**, L262: `function [accPre, arPre, rtPre,biasPre] = getAcc(beh, idx)`
  - Operations: L265 `arPre = arL/2 + arR/2; rtPre = tempBeh.responseTime - tempBeh.stimulusTime; rtPre = mean(rtPre(tempBeh.responseType~=0));`; L266 `biasPre = abs(biasPre);`

- **`parseBlocksByTask`**, L270: `function [parsedBlocks, blockTypes, trialIndices] = parseBlocksByTask(dataMatrix)` — Parses a [trials x features] data matrix into blocks based on day and block number, then classifies each block by its task type based on the stimuli present. INPUT:
  - Operations: L324 `hasT1 = mean(ismember(stimuliInBlock, [1, 2]))>0.25;`; L327 `hasT2 = mean(ismember(stimuliInBlock, [3, 4]))>0.25;`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `behavior/plotMesoBehavior.m`

**Role:** MATLAB script. **Source:** [behavior/plotMesoBehavior.m](plotMesoBehavior.m).

**Purpose / source contract:**

> PLOT single mouse behavior

**Execution sections (source order):**

1. L1: PLOT single mouse behavior
2. L29: Interleaved summary stats
3. L66: get summary data
4. L75: plot learning curve
5. L89: plot learning curve
6. L100: plot
7. L110: functions 

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2matFillNan.m](../../ziyiFunction/cell/fn_cell2matFillNan.m); [behavior/helper/fn_loadBehav.m](helper/fn_loadBehav.m); [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m); [ziyiFunction/plot/bar/fn_plotComparison.m](../../ziyiFunction/plot/bar/fn_plotComparison.m); [ziyiFunction/plot/fn_plotMeanSampleLine.m](../../ziyiFunction/plot/fn_plotMeanSampleLine.m); [behavior/fn_plotMesoBehavIndvidual.m](fn_plotMesoBehavIndvidual.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L18
ops.mouse = mouse{i};
% L19
ops.datapath = ['G:\ziyi\mesoData\' ops.mouse '_behavior\matlab\'];
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L63
bar([nanmean(tempAcc(tempAccType1)) nanmean(tempAcc(tempAccType2)) nanmean(tempAcc(tempAccType3))]); ylim([0.4 1]); hold on;
% L64
errorbar([nanmean(tempAcc(tempAccType1)) nanmean(tempAcc(tempAccType2)) nanmean(tempAcc(tempAccType3))],...
% L69
biasT1 = fn_cell2matFillNan(cellfun(@(x)(abs(x.bias)),summaryStatT1,'UniformOutput',false));
% L70
biasT2 = fn_cell2matFillNan(cellfun(@(x)(abs(x.bias)),summaryStatT2,'UniformOutput',false));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`plotPrePost`**, L112: `function plotPrePost(keyword,summaryStatT1,summaryStatT2)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `behavior/testMesoBehavior.m`

**Role:** MATLAB script. **Source:** [behavior/testMesoBehavior.m](testMesoBehavior.m).

**Purpose / source contract:**

> LOAD DATA INTO EACH DAY

**Execution sections (source order):**

1. L1: LOAD DATA INTO EACH DAY
2. L46: FILL IN MISSING ENTRIES AND CONCATENATE ALL DAYS
3. L57: PLOT PERFORMANCE
4. L60: plot two task separately
5. L69: see probe data
6. L73: FUNCTIONS

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [behavior/helper/fn_getBehav.m](helper/fn_getBehav.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L11: `load([datapath filesep filename{i}],'allData');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`makeAccPlot`**, L74: `function makeAccPlot(beh, selIdx,windowSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`processAllData`**, L86: `function allData = processAllData(allData,dayCount,sessionCount,day)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

## Rebuild acceptance checklist

1. Freeze input MAT/HDF5 metadata and representative trial arrays; preserve original IDs.
2. Port dependency contracts before numerical consumers. Resolve the unresolved-name table in the original MATLAB environment.
3. Compare inclusion masks, exact trial order, session ranking, tracked-neuron masks and event indices before comparing final curves.
4. Compare reduced responses and deterministic fits with identical splits; then compare stochastic summaries over seeds.
5. Reproduce NaN/empty/singleton behavior, ddof, reshape order and covariance assumptions.
6. Verify plot labels against saved numeric fields and error-bar replication units.
7. Run the relevant MATLAB tests listed above to generate reference expectations; translate assertions to pytest. Documentation generation did not run scientific analyses.

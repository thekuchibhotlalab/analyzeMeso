# Organizer: data contracts, execution pipeline, mathematics and Python dependencies

Source snapshot reviewed: 2026-12-10. This folder bridges raw/processed recordings and analysis-ready, provenance-preserving trial arrays. Read this before porting the analysis layer. Related guides: [preprocess](../preprocess/PYTHON_REBUILD_REFERENCE.md), [analysis](../analysis/PYTHON_REBUILD_REFERENCE.md), [behavior](../behavior/PYTHON_REBUILD_REFERENCE.md).

## Persistent objects and data products

- `object_organzier/Animal.m` is the current metadata-oriented API. Its constructor loads per-animal parameter scripts, uses available saved/parsed metadata, and defers large neural arrays to disk-backed loading. Preserve the original misspelling `object_organzier` when resolving source links.
- `ExperimentManager.m` manages collections; it is not a replacement for per-animal provenance. `Copy_of_Animal_old.m` is an older class implementation outside an archive directory and is documented, but should not shadow the current Animal class.
- `*_trialInfo.mat`: one behavioral trial per row, with global source identity and session-local indices. `*_sessionInfoBeh.mat`: lightweight session metadata. `*_parsedTrial.mat`: neural-bearing sessionInfo. Verify actual variable names with `fn_loadTrialTable` and Animal paths.
- A curated result contains configuration, condition definitions, all-session selection, chosen-session selection, tracking decisions and audits. Neural preparation adds `neuralSelection`, `byCondition`, aligned activity, normalization records, trial-drop reasons and QC. Graphics handles are separate outputs.
- Never equate metadata row index with neural session row index or a behavioral trial number. Session keys, `trialInSession` and `sourceTrialRow` serve different purposes.

## Working pipeline A: construct an Animal and parse trials

1. Configure the animal/area script in `ops_param` and tuning parameters in `tuning_param`. These are executable assignments with dataset-specific paths, overrides and exceptions; translate them into explicit validated configuration objects rather than `eval`/workspace state.
2. Read behavior/wheel data with `behavLoader/fn_organizeTxt`, `fn_readWheel` and `readSaveWheelData` as required. Keep date/session identity when combining files.
3. `fn_readAnimalImaging` maps imaging products to session records. `fn_getBehTrialInfo` constructs behavior trial information. `fn_encodeTrainingLabels` adds accuracy and task/day labels.
4. The Animal methods orchestrate parsing and persistence. Continuous traces are aligned by `fn_parseTrialTC` or the older `fn_parseTrial` path; they are not interchangeable entry points with identical input schemas.
5. Save metadata separately from large neural arrays. Reuse parsed products for curation rather than reparsing every analysis.

**Label mathematics:** taskLabel identifies a session/block's task composition; dayLabel describes training stage at the date level. `fn_encodeTrainingLabels` computes task-specific accuracy/counts and labels session composition using its thresholds; manual day labels bypass automatic stage assignment but retain accuracy/task computation. Do not confuse the same-day T1/T2/Int blocks with the day's Int training label.

**Alignment:** ordinary parsing starts 30 frames before stimulus or choice and pads shorter trial segments with NaNs. The event is index 31. `fn_parseTrialTC` ends a trial at the next stimulus minus one (last trial ends at recording end). Reward alignment in this function is a fixed shift relative to choice, not a universally measured reward timestamp. The older parser includes dataset-specific remapping/interpolation exceptions; keep an explicit exception audit when porting.

## Working pipeline B: select trials without loading fluorescence

1. Create `cfg` using a preset in `trialCuration/config`, then edit `conditionDef` entries made by `fn_trialCondition(name,dayLabels,taskLabels,stimulus,action,responseTypes)`.
2. Call `[curated,figures]=fn_prepareTrialData(trialInfo,sessionInfoBeh,cfg,...)`, directly or through Animal.
3. `fn_selectTrialsByCondition` intersects day labels, optional task labels, stimulus, actual action, optional response type and configured behavioral filters; RT filtering follows and both before/after masks are retained.
4. `fn_rankTrialSessions` checks session metadata and ranks sessions via tracking. `fn_selectTrackingSessionCount` chooses a cutoff. `fn_chooseTrackedSessions` applies the ranked prefix without reranking or loading neural arrays.
5. Inspect trial counts, session survival and RT QC. Only then load neural activity.

Multiple day labels within one condition use membership/OR, while filters across fields combine with AND. `taskLabels=[]` means accept any block label. A condition label itself does not implement a filter.

### Manual trial numbers

- A numeric `TrialNumbers` vector without grouping makes one ManualTrials condition.
- A cell of vectors supplies one explicit list per condition. Explicit-list selection replaces ordinary behavioral/RT selection; it still passes through session/tracking checks.
- A numeric pool with `GroupManualTrialsByCondition=true` is split by the condition's day/task labels and stimulus/action. This is the mode for restricting to a date and still separating T1, T2 and Int blocks. It does not mean that every automatic filter is re-applied: verify manual selection semantics independently of normal selection.
- `TrialNumberField` may select an explicit unique numeric ID column; otherwise supplied numbers are trialInfo row positions. Preserve stable source IDs in Python before pandas filtering resets indices.

### Early/late block selection

`fn_earlyLateBlockTrialSelectionConfig(T,...)` must be built per animal from full chronological trialInfo. A block is date + sessionName. It chooses the first requested T1 and T2 blocks before the first Int block, first Int blocks, and last T1/T2/Int blocks within interleaved training. Counts span the animal's history, not each day. Inspect `blockAudit`, shortages and overlaps. Preserve natural session-number order (2 before 10), and verify how the resulting exact block restrictions are applied by the selector; do not replace them with broad dayLabel membership.

**Observed implementation gap:** this preset stores exact selections in `conditionDef.blockKeys`, but neither `fn_selectTrialsByCondition` nor `fn_selectManualTrials` reads `blockKeys` in this source snapshot. Therefore the preset alone does not enforce its exact block audit through those selectors. Resolve and regression-test this contract before using it as a Python reference; no code behavior was changed during documentation.

## Working pipeline C: rank sessions and track a common neuron set

1. `fn_evaluateTrialTracking` ranks the sessions represented by selected trials using ops/availability data; duplicate trials shared by conditions count once.
2. `fn_evaluateTrialTrackingBalanced` adds learning-phase rounds and requested quotas. Missing/unachievable phase quotas are reported rather than creating fictitious sessions.
3. Candidate prefixes have retained trial counts and the intersection of neuron availability masks. If S_k is the chosen session set, the common mask is m_n(k)=∧_{s∈S_k}ishere(s,n), and C(k)=Σ_nm_n(k).
4. Methods such as error, greedy and lookahead trade alignment quality and common-neuron retention. Their exact tie-breaking and candidate scores are in the source ledger; they are different algorithms, not interchangeable sorting labels.
5. Fixed/manual/automatic count selection is applied after ranking. Auto mode smooths losses C(k)−C(k+1) inside the allowed search range, locates a peak and shifts the cutoff earlier by floor(window/2), while preserving achievable phase minima.

**Python requirements:** keep deterministic candidate ordering, NaN/error handling, deduplicated trial identity, quotas and mask intersections. Regression-test complete selected session sequences, not just final neuron counts.

## Working pipeline D: load selected neural trials and build QC

1. Call `fn_prepareNeuralData(curated,sessionInfoFile,...)`, or the Animal wrapper. Loading follows trial/session decisions.
2. `fn_extractSelectedNeuralTrials` maps session and local trial IDs into the requested aligned neural field, retaining neural row provenance and standardized dropped-trial records.
3. `fn_makeDffStimChoice` optionally constructs the composite field from dffStim and dffChoice. MATLAB slices are `stim(:,2:33,:)` followed by `choice(:,28:95,:)`: 32+68=100 frames. Composite stimulus=30, choice=36; Python slices are `stim[:,1:33,:]` and `choice[:,27:95,:]`.
4. `fn_normalizeNeuralData` applies the configured normalization interface. With no normalization function configured, do not assume z-scoring is automatic. Preserve raw and normalized arrays and the recorded normalization label.
5. `fn_organizeConditionData` builds named condition access. Trial-count, session-audit and dropped-trial helpers create tables. `fn_trackedNeuronQC` is descriptive availability QC and does not itself filter neurons.
6. Plot tracking, RT, raw session amplitudes and mean traces using the corresponding helpers. Pass curated activity, the common neuron mask and exact condition metadata to analysis.

## Data-format and Python rebuild decisions

Use dataclasses for Animal/config/results and pandas tables for trial/session metadata; keep neural arrays in an explicit neuron × time × trial schema. HDF5/zarr or a documented NPZ layout can replace MATLAB object persistence, but object/table MAT v7.3 decoding requires a compatibility reader and cannot be assumed equivalent to `scipy.io.loadmat` on older MAT files. Preserve single precision where intentionally used. Never silently squeeze a singleton trial dimension.

The parameter scripts are not portable library functions; migrate their paths, manual day labels, per-animal counts and exception rules into versioned configuration. Keep method wrappers thin around pure functions so trial/session selection can be tested without opening large neural files.

Port order: schema/ID validation → label/condition rules → trial masks → session ranking/cutoff → neural extraction/alignment → normalization → audit tables → plots. Tests in this folder and `object_organzier/tests` document expected edge cases. The dependency checklist below identifies the ziyiFunction utilities needed by these stages, including indirect calls through other repo files.


## Source inventory and coverage

This catalogue covers 79 non-archive source files. Any directory whose name contains `archive` (case-insensitive, including `archive_oldAnalysis` and `trialSelection_archive`) is excluded. `oldAnalysis`, `legacy`, and `_old` files outside archive directories remain listed and are labelled by their paths. Tests and scripts are included to expose fixtures and execution dependencies; they are not all analysis entry points.

The per-file ledger is derived from source declarations, leading contracts and selected executable statements. Mathematical family explanations above are reviewed descriptions; statement excerpts below are evidence, not complete algorithms. Named dependency edges are static candidates, not proof of runtime resolution. MATLAB can shadow functions on the path or dispatch methods dynamically.

| File | Role | Declared functions/methods |
|---|---|---:|
| [organizer/behavLoader/fn_organizeTxt.m](behavLoader/fn_organizeTxt.m) | function | 1 |
| [organizer/behavLoader/fn_readWheel.m](behavLoader/fn_readWheel.m) | function | 1 |
| [organizer/behavLoader/readSaveWheelData.m](behavLoader/readSaveWheelData.m) | function | 1 |
| [organizer/example.m](example.m) | MATLAB script | 3 |
| [organizer/object_organzier/Animal.m](object_organzier/Animal.m) | class | 54 |
| [organizer/object_organzier/Copy_of_Animal_old.m](object_organzier/Copy_of_Animal_old.m) | class | 40 |
| [organizer/object_organzier/ExperimentManager.m](object_organzier/ExperimentManager.m) | class | 3 |
| [organizer/object_organzier/fn_encodeTrainingLabels.m](object_organzier/fn_encodeTrainingLabels.m) | function | 8 |
| [organizer/object_organzier/fn_getBehTrialInfo.m](object_organzier/fn_getBehTrialInfo.m) | function | 4 |
| [organizer/object_organzier/fn_parseTrial.m](object_organzier/fn_parseTrial.m) | function | 4 |
| [organizer/object_organzier/fn_parseTrialTC.m](object_organzier/fn_parseTrialTC.m) | function | 1 |
| [organizer/object_organzier/fn_readAnimalImaging.m](object_organzier/fn_readAnimalImaging.m) | function | 2 |
| [organizer/object_organzier/fn_selSession.m](object_organzier/fn_selSession.m) | function | 1 |
| [organizer/object_organzier/tests/testAnimalH5.m](object_organzier/tests/testAnimalH5.m) | function | 12 |
| [organizer/object_organzier/tests/testAnimalTrialCuration.m](object_organzier/tests/testAnimalTrialCuration.m) | function | 23 |
| [organizer/ops_param/dealExceptions.m](ops_param/dealExceptions.m) | function | 1 |
| [organizer/ops_param/zz151_AC1_param.m](ops_param/zz151_AC1_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz151_AC2_param.m](ops_param/zz151_AC2_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz153_AC_param.m](ops_param/zz153_AC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz153_PPC_param.m](ops_param/zz153_PPC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz159_AC_param.m](ops_param/zz159_AC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz159_PPC_param.m](ops_param/zz159_PPC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz170_AC1_param.m](ops_param/zz170_AC1_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz170_AC2_param.m](ops_param/zz170_AC2_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz172_PPC1_param.m](ops_param/zz172_PPC1_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz172_PPC2_param.m](ops_param/zz172_PPC2_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz173_AC_param.m](ops_param/zz173_AC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz173_PPC_param.m](ops_param/zz173_PPC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz177_PPC_param.m](ops_param/zz177_PPC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz180_AC_param.m](ops_param/zz180_AC_param.m) | MATLAB script | 0 |
| [organizer/ops_param/zz180_PPC_param.m](ops_param/zz180_PPC_param.m) | MATLAB script | 0 |
| [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m](trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](trialCuration/config/fn_earlyT1TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_earlyT2TrialSelectionConfig.m](trialCuration/config/fn_earlyT2TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_expertTrialSelectionConfig.m](trialCuration/config/fn_expertTrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_Int_TrialSelectionConfig.m](trialCuration/config/fn_Int_TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_T2L_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2L_Int_TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/config/fn_TCA_TrialSelectionConfig.m](trialCuration/config/fn_TCA_TrialSelectionConfig.m) | function | 1 |
| [organizer/trialCuration/example/example_animalTrialSelection.m](trialCuration/example/example_animalTrialSelection.m) | MATLAB script | 0 |
| [organizer/trialCuration/example/example_compareTrackingMethods.m](trialCuration/example/example_compareTrackingMethods.m) | MATLAB script | 0 |
| [organizer/trialCuration/example/example_trialSelection.m](trialCuration/example/example_trialSelection.m) | MATLAB script | 0 |
| [organizer/trialCuration/fn_evaluateTrialTracking.m](trialCuration/fn_evaluateTrialTracking.m) | function | 1 |
| [organizer/trialCuration/fn_evaluateTrialTrackingBalanced.m](trialCuration/fn_evaluateTrialTrackingBalanced.m) | function | 1 |
| [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m) | function | 3 |
| [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m) | function | 1 |
| [organizer/trialCuration/helper/fn_extractSelectedNeuralTrials.m](trialCuration/helper/fn_extractSelectedNeuralTrials.m) | function | 2 |
| [organizer/trialCuration/helper/fn_loadTrialTable.m](trialCuration/helper/fn_loadTrialTable.m) | function | 1 |
| [organizer/trialCuration/helper/fn_makeDffStimChoice.m](trialCuration/helper/fn_makeDffStimChoice.m) | function | 1 |
| [organizer/trialCuration/helper/fn_makeDroppedTrialReport.m](trialCuration/helper/fn_makeDroppedTrialReport.m) | function | 1 |
| [organizer/trialCuration/helper/fn_makeSessionAuditTable.m](trialCuration/helper/fn_makeSessionAuditTable.m) | function | 3 |
| [organizer/trialCuration/helper/fn_makeTrialCountQCTable.m](trialCuration/helper/fn_makeTrialCountQCTable.m) | function | 1 |
| [organizer/trialCuration/helper/fn_normalizeNeuralData.m](trialCuration/helper/fn_normalizeNeuralData.m) | function | 1 |
| [organizer/trialCuration/helper/fn_organizeConditionData.m](trialCuration/helper/fn_organizeConditionData.m) | function | 1 |
| [organizer/trialCuration/helper/fn_plotMeanTCQC.m](trialCuration/helper/fn_plotMeanTCQC.m) | function | 1 |
| [organizer/trialCuration/helper/fn_plotRTQC.m](trialCuration/helper/fn_plotRTQC.m) | function | 2 |
| [organizer/trialCuration/helper/fn_plotSessionAmplitudeQC.m](trialCuration/helper/fn_plotSessionAmplitudeQC.m) | function | 1 |
| [organizer/trialCuration/helper/fn_plotTrackingQC.m](trialCuration/helper/fn_plotTrackingQC.m) | function | 2 |
| [organizer/trialCuration/helper/fn_plotTrialCountQC.m](trialCuration/helper/fn_plotTrialCountQC.m) | function | 1 |
| [organizer/trialCuration/helper/fn_selectManualTrials.m](trialCuration/helper/fn_selectManualTrials.m) | function | 1 |
| [organizer/trialCuration/helper/fn_selectTrialsByCondition.m](trialCuration/helper/fn_selectTrialsByCondition.m) | function | 1 |
| [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m) | function | 1 |
| [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) | function | 1 |
| [organizer/trialCuration/testDffStimChoice.m](trialCuration/testDffStimChoice.m) | function | 4 |
| [organizer/trialCuration/testEarlyLateBlockSelection.m](trialCuration/testEarlyLateBlockSelection.m) | function | 5 |
| [organizer/trialCuration/testPrepareNeuralDataPlots.m](trialCuration/testPrepareNeuralDataPlots.m) | function | 14 |
| [organizer/trialCuration/testTrackingSessionCount.m](trialCuration/testTrackingSessionCount.m) | function | 11 |
| [organizer/trialCuration/testTrialCuration.m](trialCuration/testTrialCuration.m) | function | 20 |
| [organizer/trialCuration/testTrialSelectionPresets.m](trialCuration/testTrialSelectionPresets.m) | function | 10 |
| [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m) | function | 1 |
| [organizer/trialCuration/tracking/fn_rankTrialSessions.m](trialCuration/tracking/fn_rankTrialSessions.m) | function | 2 |
| [organizer/trialCuration/tracking/fn_selectTrackingSessionCount.m](trialCuration/tracking/fn_selectTrackingSessionCount.m) | function | 1 |
| [organizer/trialCuration/tracking/fn_trackedNeuronQC.m](trialCuration/tracking/fn_trackedNeuronQC.m) | function | 4 |
| [organizer/tuning_param/tuningParamMesoExpTone.m](tuning_param/tuningParamMesoExpTone.m) | MATLAB script | 0 |
| [organizer/tuning_param/tuningParamMesoPT_15rep.m](tuning_param/tuningParamMesoPT_15rep.m) | MATLAB script | 0 |
| [organizer/tuning_param/tuningParamMesoPT.m](tuning_param/tuningParamMesoPT.m) | MATLAB script | 0 |
| [organizer/tuning_param/tuningParamSbxPT.m](tuning_param/tuningParamSbxPT.m) | MATLAB script | 0 |

## ziyiFunction translation checklist

Direct = referenced from a source file in this folder. Transitive = reached through another indexed source file, including helpers elsewhere in analyzeMeso. Examples/tests/legacy scripts also contribute dependencies; the shortest chain identifies why each helper is listed. This is a conservative static inventory, not a claim that every function runs in every configuration. Plotting helpers usually need behavioral replacement, not literal translation.

| ziyiFunction source | Reachability | Shortest dependency chain | Translation role |
|---|---|---|---|
| [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) | Direct | `example` → `fn_cell2mat` | Data structure, indexing or I/O parity |
| [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m) | Direct | `Animal` → `fn_textOnPlot` | Visualization/export equivalent |
| [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) | Direct | `example` → `subplot_tight` | Visualization/export equivalent |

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

### `../ziyiFunction/figure/fn_textOnPlot.m`

**Role:** function. **Source:** [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_textOnPlot(textStr, ax, myFontSize)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_textOnPlot`**, L1: `function fn_textOnPlot(textStr, ax, myFontSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/figure/subplot_tight.m`

**Role:** function. **Source:** [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m).

**Purpose / source contract:**

> subplot_tight
> A subplot function substitude with margins user tunabble parameter.
> 
> Syntax
>  h=subplot_tight(m, n, p);
>  h=subplot_tight(m, n, p, margins);
>  h=subplot_tight(m, n, p, margins, subplotArgs...);
> 
> Description
> Our goal is to grant the user the ability to define the margins between neighbouring
>  subplots. Unfotrtunately Matlab subplot function lacks this functionality, and the
>  margins between subplots can reach 40% of figure area, which is pretty lavish. While at
>  the begining the function was implememnted as wrapper function for Matlab function
>  subplot, it was modified due to axes del;etion resulting from what Matlab subplot
>  detected as overlapping. Therefore, the current implmenetation makes no use of Matlab
>  subplot function, using axes instead. This can be problematic, as axis and subplot
>  parameters are quie different. Set isWrapper to "True" to return to wrapper mode, which
>  fully supports subplot format.

**Inputs → outputs (MATLAB signature):**

```matlab
function vargout=subplot_tight(m, n, p, margins, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`subplot_tight`**, L1: `function vargout=subplot_tight(m, n, p, margins, varargin)` — subplot_tight A subplot function substitude with margins user tunabble parameter. Syntax
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

## Unresolved custom dependencies

The following `fn_*` calls are not resolved to non-archive source files in either checkout. They may be missing, provided by another toolbox/repository, or dynamically bound. Do not implement them from the name alone. Validate with MATLAB `which NAME -all` in the original environment.

| Name | Referenced by |
|---|---|
| `fn_getAccBias` | [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [organizer/object_organzier/Copy_of_Animal_old.m](object_organzier/Copy_of_Animal_old.m); [organizer/object_organzier/fn_encodeTrainingLabels.m](object_organzier/fn_encodeTrainingLabels.m) |
| `fn_getAccBiasTwoTask` | [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [organizer/object_organzier/Copy_of_Animal_old.m](object_organzier/Copy_of_Animal_old.m) |
| `fn_getDff` | [organizer/object_organzier/fn_parseTrial.m](object_organzier/fn_parseTrial.m) |

## Per-file reference

### `organizer/behavLoader/fn_organizeTxt.m`

**Role:** function. **Source:** [organizer/behavLoader/fn_organizeTxt.m](behavLoader/fn_organizeTxt.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function sessionTable = fn_organizeTxt(filePath)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_organizeTxt`**, L1: `function sessionTable = fn_organizeTxt(filePath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/behavLoader/fn_readWheel.m`

**Role:** function. **Source:** [organizer/behavLoader/fn_readWheel.m](behavLoader/fn_readWheel.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [wheelFrame, wheelTime] = fn_readWheel(filename)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L3: `tempFrame = load([filename '_frame.txt']);`
- L7: `tempTimer = load([filename '_timer.txt']);`
- L11: `tempWheel  = load([filename '_wheel.txt']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_readWheel`**, L1: `function [wheelFrame, wheelTime] = fn_readWheel(filename)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/behavLoader/readSaveWheelData.m`

**Role:** function. **Source:** [organizer/behavLoader/readSaveWheelData.m](behavLoader/readSaveWheelData.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function readSaveWheelData(mouseName)
```

**Direct named dependencies:** [organizer/behavLoader/fn_organizeTxt.m](behavLoader/fn_organizeTxt.m); [organizer/behavLoader/fn_readWheel.m](behavLoader/fn_readWheel.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L15: `save([datapath filesep mouseName '_wheelData.mat'],'sessionTable')`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`readSaveWheelData`**, L1: `function readSaveWheelData(mouseName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/example.m`

**Role:** MATLAB script. **Source:** [organizer/example.m](example.m).

**Purpose / source contract:**

> 
> select behavior and dff days that allow tracking of 
> first plot one day to compare between spk and dff, PCA
> plot multiple days, using spk only. 
> 

**Execution sections (source order):**

1. L6: select behavior and dff days that allow tracking of 
2. L14: first plot one day to compare between spk and dff, PCA
3. L27: plot multiple days, using spk only. 

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [analysis/oldAnalysis/fn_plotPSTH.m](../analysis/oldAnalysis/fn_plotPSTH.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
[~,sortIdx] = sort(nanmean(nanmean(selAct{dayPlot}(:,25:30,tempFlag),3),2),'descend');
% L30
[~,sortIdx] = sort(nanmean(nanmean(selAct{sortByDay}(:,25:30,tempFlag),3),2),'descend');
% L54
xline(31); xline(nanmean(RTshift));yticks([]);
% L57
psth = nanmean(tempAct(:,:,flag),3);
% L58
plot(nanmean(psth,1));xlim([1 75]);
% L59
xline(31); xline(nanmean(RTshift)); yticks([]);
% L63
xline(31); xline(nanmean(RTshift)); yticks([]);
% L69
plot(nanmean(psth_wheel,2));xlim([1 75]);
% L70
xline(31); xline(nanmean(RTshift));yticks([]);
% L87
xline(31); xline(nanmean(RTshift));yticks([]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`plotOneDay`**, L42: `function plotOneDay(tempAct,tempWheel,tempBehav,maxPlot,pos,sortIdx,plotMargin)`
  - Operations: L54 `xline(31); xline(nanmean(RTshift));yticks([]);`; L57 `psth = nanmean(tempAct(:,:,flag),3);`; L58 `plot(nanmean(psth,1));xlim([1 75]);`

- **`plotOneDayPCA`**, L75: `function plotOneDayPCA(tempAct,tempWheel,tempBehav,maxPlot,pos,sortIdx)`
  - Operations: L87 `xline(31); xline(nanmean(RTshift));yticks([]);`; L90 `psth = nanmean(tempAct(:,:,flag),3);`; L91 `[COEFF, SCORE, LATENT, TSQUARED, EXPLAINED] = pca(psth);`

- **`plotPC`**, L105: `function plotPC(idx)`
  - Operations: L108 `xline(31); xline(nanmean(RTshift)); yticks([]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/object_organzier/Animal.m`

**Role:** class. **Source:** [organizer/object_organzier/Animal.m](object_organzier/Animal.m).

**Purpose:** Stateful data/API container; see the methods listed below.

**Direct named dependencies:** [organizer/ops_param/dealExceptions.m](ops_param/dealExceptions.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/object_organzier/fn_encodeTrainingLabels.m](object_organzier/fn_encodeTrainingLabels.m); [organizer/object_organzier/fn_getBehTrialInfo.m](object_organzier/fn_getBehTrialInfo.m); [organizer/object_organzier/fn_parseTrialTC.m](object_organzier/fn_parseTrialTC.m); [analysis/oldAnalysis/fn_plotPSTH.m](../analysis/oldAnalysis/fn_plotPSTH.m); [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L20
addParameter(p,'loadNeural',true);
% L21
addParameter(p,'actType','spk');
% L22
addParameter(p,'parseTrial',true);
% L23
addParameter(p,'parseDay',false);
% L24
addParameter(p,'tracking',false);
% L115
cfg.sessionInfoFile=obj.ops.sessionInfoName;
% L116
cfg.animalID=string(obj.ID);
% L133
p.KeepUnmatched=true;
% L134
addParameter(p,'Config',[]);
% L138
cfg.animalID=string(obj.ID);
% L379
addParameter(p,'trackingMode','stageBalanced');
% L380
addParameter(p,'minSessionsPerLearningPeriod',8);
% L607
addParameter(p,'minSessionsPerLearningPeriod',8);
% L608
addParameter(p,'SessionInfo',obj.sessionInfoBeh,@istable);
% L763
addParameter(p, 'selProp', 'chunkedDayInfo');
% L764
addParameter(p, 'selNeuron', []);
% L765
addParameter(p, 'selTime', []);
% L766
addParameter(p, 'replace', false);
% L885
addParameter(p, 'selProp', 'dayInfo');
% L886
addParameter(p, 'stim', []);
% L887
addParameter(p, 'choice', []);
% L888
addParameter(p, 'selectedVar', []);
% L889
addParameter(p, 'trialSelCriteria', 'none');
% L890
addParameter(p, 'trialStart', 30);
% L1008
addParameter(p, 'chunkDays', []);
% L1009
addParameter(p, 'selProp', 'chunkedDayInfo');
% L1010
addParameter(p, 'stim', [1,1,2,2,3,3,4,4]);
% L1011
addParameter(p, 'choice', [1,2,1,2,1,2,1,2]);
% L1012
addParameter(p, 'selTime', []);
% L1013
addParameter(p, 'trialSelCriteria', 'none');
% L1146
p = inputParser; addParameter(p,'missFlag',false); addParameter(p,'closeupFlag',false); parse(p,varargin{:});
```

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L431
dayInfo.isheresum{i} = sum(tempHere);
% L464
sum(explicitExclude));
% L497
sum(~excludeFlag),nSession);
% L631
avgOffset = squeeze(nanmean(nanmean(offsetMap,1),2))...
% L636
singleSessionCount = sum(ishereMat,2);
% L664
sessionCount(k) = sum(currentHere);
% L687
stageAvailable(stageIdx) = sum(strcmp(dayLabel,stageLabels{stageIdx}));
% L721
sessionCount(k) = sum(currentHere);
% L737
nSelected = sum(strcmp(dayLabel(selectedIdx),stageLabels{stageIdx}));
% L745
candidateCount(c) = sum(currentHere & ishereMat(candidateIdx(c),:));
```

**File / serialization boundaries:**

- L44: `cached=load(obj.ops.animalObjectFile,'ani');`
- L56: `b=load(obj.ops.sessionInfoBehFile,'sessionInfoBeh');`
- L57: `t=load(obj.ops.trialInfoFile,'trialInfo');`
- L158: `d=load(obj.ops.sessionInfoName,'sessionInfo');`
- L213: `load([matDir filesep filename{i}],'allData');`
- L259: `temp = load([obj.ops.behavPath filesep animalName '_wheelData.mat']);`
- L1132: `save(['GLMFit_day' int2str(day) '.mat'],'regParam','intercepts','regRvalue');`
- L1362: `temp = load(TCname,keyField);`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`Animal`**, L17: `function obj = Animal(id,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`saveobj`**, L102: `function saved=saveobj(obj)` — Save only canonical metadata, independent of derived properties.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_prepareTrialData`**, L109: `function [curated,figures]=fn_prepareTrialData(obj,cfg,varargin)` — Query the object's metadata; loadNeural defaults to false. Second output contains figure handles, separate from saved data. 'MakePlot',true displays RT and tracking plots (default false).
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_prepareNeuralData`**, L120: `function [curated,figures]=fn_prepareNeuralData(obj,curated,varargin)` — Activity is returned to the caller and never retained in Animal. Second output contains figure handles, separate from saved data. Optional: 'ShowPlots',false, 'PlotSavePath','' (PNG folder). 'DataPath': local MAT file or folder overriding ops.sessionInfoName.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_loadSessionInfo`**, L155: `function sessionInfo=fn_loadSessionInfo(obj)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_saveSessionInfo`**, L164: `function obj=fn_saveSessionInfo(obj,sessionInfo)` — Explicitly persist neural changes and refresh matching metadata.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_updateTrialMetadata`**, L172: `function obj=fn_updateTrialMetadata(obj,sessionInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_saveMetadata`**, L177: `function fn_saveMetadata(obj)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_saveObject`**, L182: `function fn_saveObject(obj)` — Saved variable name is ani. Neural results/derived day arrays are not saved.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getBehav`**, L187: `function [obj,sessionInfo] = getBehav(obj,sessionInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseTrial`**, L278: `function [obj,sessionInfo] = parseTrial(obj,sessionInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trimTC`**, L346: `function mat = trimTC(mat,trimFrame)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trimBehToRecording`**, L350: `function [behTrim,keepTrial] = trimBehToRecording(beh,nFrames)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trimBehSel`**, L366: `function behSelTrim = trimBehSel(behSel,keepTrial)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseDay`**, L371: `function obj = parseDay(obj,trackingStr,varargin)`
  - Operations: L431 `dayInfo.isheresum{i} = sum(tempHere);`

- **`catData`**, L444: `function dayInfo = catData(sessionInfo,dayInfo, fieldStr,selDay, idx,catDim)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`filterNeuralSessions`**, L455: `function filteredSessionInfo = filterNeuralSessions(sessionInfo)`
  - Operations: L464 `sum(explicitExclude));`; L497 `sum(~excludeFlag),nSession);`

- **`getBehaviorTrialCount`**, L501: `function nTrial = getBehaviorTrialCount(behaviorData)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getNeuralTrialCount`**, L510: `function nTrial = getNeuralTrialCount(neuralData)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getNumericTableValue`**, L517: `function value = getNumericTableValue(inputTable,fieldName,rowIdx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getDayLabel`**, L529: `function label = getDayLabel(sessionInfo,selDay)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`reshapeEmptyTrialArrays`**, L551: `function temp = reshapeEmptyTrialArrays(temp)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`applyManualChunkLabels`**, L569: `function dayInfo = applyManualChunkLabels(dayInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isTextScalar`**, L595: `function tf = isTextScalar(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isParseDayParameter`**, L598: `function tf = isParseDayParameter(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selTracking`**, L604: `function [ishereSession,sessionCount,sessionSel] = selTracking(obj,trackingMode,varargin)`
  - Operations: L631 `avgOffset = squeeze(nanmean(nanmean(offsetMap,1),2))...`; L636 `singleSessionCount = sum(ishereMat,2);`

- **`selectUnrestrainedDays`**, L647: `function [ishereSession,sessionCount,sessionSel] = selectUnrestrainedDays()`
  - Operations: L664 `sessionCount(k) = sum(currentHere);`

- **`selectStageBalanced`**, L671: `function [ishereSession,sessionCount,sessionSel] = selectStageBalanced()`
  - Operations: L687 `stageAvailable(stageIdx) = sum(strcmp(dayLabel,stageLabels{stageIdx}));`; L721 `sessionCount(k) = sum(currentHere);`; L737 `nSelected = sum(strcmp(dayLabel(selectedIdx),stageLabels{stageIdx}));`

- **`chooseBestCandidate`**, L742: `function bestIdx = chooseBestCandidate(candidateIdx,currentHere)`
  - Operations: L745 `candidateCount(c) = sum(currentHere & ishereMat(candidateIdx(c),:));`

- **`selNeuronTime`**, L759: `function [obj,selTable] = selNeuronTime(obj,varargin)` — selectVar: e.g. {'choice','behSel'} varargin:selProp, selTime, selNeuron
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`chunkDays`**, L790: `function obj = chunkDays(obj,selectedVar,chunks)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getLabelChunks`**, L856: `function [chunks,chunkLabels] = getLabelChunks(dayInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selTrialType`**, L883: `function [obj,trialTypeInfo] = selTrialType(obj,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`validateTrialMaskLengths`**, L970: `function validateTrialMaskLengths(dataCell,flagCell,varName,trialTypeIdx,tempContent)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`chunkDaysByTrialType`**, L1004: `function [obj,chunkedDayInfo,trialTypeInfo] = chunkDaysByTrialType(obj,selVar,varargin)` — selectVar: e.g. {'choice','behSel'} varargin: selTime, chunkDays,selProp,stim,choice
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`buildGLM`**, L1037: `function obj = buildGLM(obj)`
  - Operations: L1092 `regressorSetZ = reshape(regressorSet,size(regressorSet,1)*size(regressorSet,2),[]);`; L1093 `regressorSetZ = zscore(regressorSetZ,0,1);regressorSetZ = reshape(regressorSetZ,size(regressorSet,1),size(regressorSet,2),[]);`; L1094 `X = reshape(regressorSetZ, [], size(regressorSet,3));`

- **`shiftReg`**, L1135: `function newReg = shiftReg(reg,shiftStart,shiftEnd)`
  - Operations: L1139 `newReg(:,:,k) = circshift(reg,nReg(k),1);`

- **`visualizePSTH`**, L1145: `function visualizePSTH(obj, stim,choice, varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadobj`**, L1156: `function obj=loadobj(saved)` — MATLAB passes a struct when an older class has removed properties.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`computePSTH`**, L1190: `function selAct = computePSTH(obj,alignStr,missFlag,closeupFlag)` — plot PSTH function
  - Operations: L1210 `tempMeanColorAxis = cellfun(@(x)(nanmean(x,3)),selAct,'UniformOutput',false);`; L1211 `tempMeanColorAxis = max(cellfun(@(x)(prctile(x(:),99)),tempMeanColorAxis));`; L1213 `[~,sortIdx] = sort(nanmean(nanmean(selAct{19}(:,31:40,:),3),2),'descend');`

- **`loadTC`**, L1360: `function actCell = loadTC(TCname,keyField)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`spkNorm`**, L1369: `function actCell = spkNorm(actCell)`
  - Operations: L1376 `temp = norm(tempTrace);`; L1382 `b = b./ sum(b);`; L1386 `fprintf('spkNorm: %d neurons had zero/invalid normalization; leaving those neurons unscaled.\n',sum(badNorm));`

- **`reportActCellNan`**, L1396: `function reportActCellNan(actCell,keyField,stageName)`
  - Operations: L1410 `nNan = nNan + sum(isnan(actCell{i}(:)));`

- **`getSessionInfo`**, L1420: `function [sessionInfo, alignmentOps] =getSessionInfo(infoName,actCell,trackingName,alignOpsPath,obj)` — load sessionInfo
  - Operations: L1453 `cellFlag = cellfun(@(x)(nanmean(x,2)) > 0.4,sessionInfo.ishere,'UniformOutput',true);`

- **`normalizeSessionInfo`**, L1461: `function sessionInfo = normalizeSessionInfo(sessionInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`renameSessionInfoVar`**, L1473: `function sessionInfo = renameSessionInfoVar(sessionInfo,oldName,newName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_animalManualDayLabels`**, L1481: `function labels=fn_animalManualDayLabels(ops)` — Explicit labels take priority over a label file, then automatic detection.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_animalStorageOptions`**, L1494: `function ops=fn_animalStorageOptions(ops,id)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_stripAnimalNeuralFields`**, L1517: `function metadata=fn_stripAnimalNeuralFields(metadata)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_compactAnimalAlignment`**, L1524: `function alignment=fn_compactAnimalAlignment(fullOps)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_loadAnimalAlignment`**, L1531: `function alignment=fn_loadAnimalAlignment(folder)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_animalCurationPath`**, L1544: `function fn_animalCurationPath()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_saveAnimalVariable`**, L1551: `function fn_saveAnimalVariable(file,name,value)` — Write beside the target, then replace only after a successful save.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_removeAnimalTemporary`**, L1564: `function fn_removeAnimalTemporary(file)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/object_organzier/Copy_of_Animal_old.m`

**Role:** class. **Source:** [organizer/object_organzier/Copy_of_Animal_old.m](object_organzier/Copy_of_Animal_old.m).

**Purpose:** Stateful data/API container; see the methods listed below.

**Direct named dependencies:** [organizer/ops_param/dealExceptions.m](ops_param/dealExceptions.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [organizer/object_organzier/fn_encodeTrainingLabels.m](object_organzier/fn_encodeTrainingLabels.m); [organizer/object_organzier/fn_getBehTrialInfo.m](object_organzier/fn_getBehTrialInfo.m); [organizer/object_organzier/fn_parseTrial.m](object_organzier/fn_parseTrial.m); [organizer/object_organzier/fn_parseTrialTC.m](object_organzier/fn_parseTrialTC.m); [analysis/oldAnalysis/fn_plotPSTH.m](../analysis/oldAnalysis/fn_plotPSTH.m); [organizer/object_organzier/fn_selSession.m](object_organzier/fn_selSession.m); [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L17
addParameter(p, 'loadNeural', true);
% L18
addParameter(p, 'actType', 'spk');
% L19
addParameter(p, 'parseTrial', true);
% L20
addParameter(p, 'saveParseTrial', true);
% L21
addParameter(p, 'parseDay', false);
% L22
addParameter(p, 'tracking', false);
% L334
addParameter(p,'trackingMode','stageBalanced');
% L335
addParameter(p,'minSessionsPerLearningPeriod',8);
% L568
addParameter(p,'minSessionsPerLearningPeriod',8);
% L718
addParameter(p, 'selProp', 'chunkedDayInfo');
% L719
addParameter(p, 'selNeuron', []);
% L720
addParameter(p, 'selTime', []);
% L721
addParameter(p, 'replace', false);
% L840
addParameter(p, 'selProp', 'dayInfo');
% L841
addParameter(p, 'stim', []);
% L842
addParameter(p, 'choice', []);
% L843
addParameter(p, 'selectedVar', []);
% L844
addParameter(p, 'trialSelCriteria', 'none');
% L845
addParameter(p, 'trialStart', 30);
% L963
addParameter(p, 'chunkDays', []);
% L964
addParameter(p, 'selProp', 'chunkedDayInfo');
% L965
addParameter(p, 'stim', [1,1,2,2,3,3,4,4]);
% L966
addParameter(p, 'choice', [1,2,1,2,1,2,1,2]);
% L967
addParameter(p, 'selTime', []);
% L968
addParameter(p, 'trialSelCriteria', 'none');
% L1124
p = inputParser; addParameter(p,'missFlag',false); addParameter(p,'closeupFlag',false); parse(p,varargin{:});
```

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L392
dayInfo.isheresum{i} = sum(tempHere);
% L425
sum(explicitExclude));
% L458
sum(~excludeFlag),nSession);
% L586
avgOffset = squeeze(nanmean(nanmean(offsetMap,1),2))...
% L591
singleSessionCount = sum(ishereMat,2);
% L619
sessionCount(k) = sum(currentHere);
% L642
stageAvailable(stageIdx) = sum(strcmp(dayLabel,stageLabels{stageIdx}));
% L676
sessionCount(k) = sum(currentHere);
% L692
nSelected = sum(strcmp(dayLabel(selectedIdx),stageLabels{stageIdx}));
% L700
candidateCount(c) = sum(currentHere & ishereMat(candidateIdx(c),:));
```

**File / serialization boundaries:**

- L38: `load(obj.ops.sessionInfoName,'sessionInfo','trialInfo','sessionInfoBeh');`
- L41: `load(obj.ops.sessionInfoName,'trialInfo','sessionInfoBeh');`
- L43: `load([obj.ops.alignOpsPath filesep  'alignedOps.mat'],'alignedOps');`
- L57: `load([obj.ops.dayLabelName],'dayLabel');`
- L71: `save(obj.ops.sessionInfoName,'sessionInfo','trialInfo','sessionInfoBeh','-v7.3');`
- L155: `load([matDir filesep filename{i}],'allData');`
- L201: `temp = load([obj.ops.behavPath filesep animalName '_wheelData.mat']);`
- L1089: `save(['GLMFit_day' int2str(day) '.mat'],'regParam','intercepts','regRvalue');`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`Animal`**, L15: `function obj = Animal(id,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`constructSessionInfo`**, L94: `function constructSessionInfo`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getBehav`**, L134: `function obj = getBehav(obj)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selData`**, L219: `function data = selData(obj,method, param)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseTrial`**, L241: `function obj = parseTrial(obj)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trimTC`**, L301: `function mat = trimTC(mat,trimFrame)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trimBehToRecording`**, L305: `function [behTrim,keepTrial] = trimBehToRecording(beh,nFrames)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trimBehSel`**, L321: `function behSelTrim = trimBehSel(behSel,keepTrial)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseDay`**, L326: `function obj = parseDay(obj,trackingStr,varargin)`
  - Operations: L392 `dayInfo.isheresum{i} = sum(tempHere);`

- **`catData`**, L405: `function dayInfo = catData(sessionInfo,dayInfo, fieldStr,selDay, idx,catDim)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`filterNeuralSessions`**, L416: `function filteredSessionInfo = filterNeuralSessions(sessionInfo)`
  - Operations: L425 `sum(explicitExclude));`; L458 `sum(~excludeFlag),nSession);`

- **`getBehaviorTrialCount`**, L462: `function nTrial = getBehaviorTrialCount(behaviorData)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getNeuralTrialCount`**, L471: `function nTrial = getNeuralTrialCount(neuralData)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getNumericTableValue`**, L478: `function value = getNumericTableValue(inputTable,fieldName,rowIdx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getDayLabel`**, L490: `function label = getDayLabel(sessionInfo,selDay)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`reshapeEmptyTrialArrays`**, L512: `function temp = reshapeEmptyTrialArrays(temp)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`applyManualChunkLabels`**, L530: `function dayInfo = applyManualChunkLabels(dayInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isTextScalar`**, L556: `function tf = isTextScalar(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isParseDayParameter`**, L559: `function tf = isParseDayParameter(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selTracking`**, L565: `function [ishereSession,sessionCount,sessionSel] = selTracking(obj,trackingMode,varargin)`
  - Operations: L586 `avgOffset = squeeze(nanmean(nanmean(offsetMap,1),2))...`; L591 `singleSessionCount = sum(ishereMat,2);`

- **`selectUnrestrainedDays`**, L602: `function [ishereSession,sessionCount,sessionSel] = selectUnrestrainedDays()`
  - Operations: L619 `sessionCount(k) = sum(currentHere);`

- **`selectStageBalanced`**, L626: `function [ishereSession,sessionCount,sessionSel] = selectStageBalanced()`
  - Operations: L642 `stageAvailable(stageIdx) = sum(strcmp(dayLabel,stageLabels{stageIdx}));`; L676 `sessionCount(k) = sum(currentHere);`; L692 `nSelected = sum(strcmp(dayLabel(selectedIdx),stageLabels{stageIdx}));`

- **`chooseBestCandidate`**, L697: `function bestIdx = chooseBestCandidate(candidateIdx,currentHere)`
  - Operations: L700 `candidateCount(c) = sum(currentHere & ishereMat(candidateIdx(c),:));`

- **`selNeuronTime`**, L714: `function [obj,selTable] = selNeuronTime(obj,varargin)` — selectVar: e.g. {'choice','behSel'} varargin:selProp, selTime, selNeuron
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`chunkDays`**, L745: `function obj = chunkDays(obj,selectedVar,chunks)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getLabelChunks`**, L811: `function [chunks,chunkLabels] = getLabelChunks(dayInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selTrialType`**, L838: `function [obj,trialTypeInfo] = selTrialType(obj,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`validateTrialMaskLengths`**, L925: `function validateTrialMaskLengths(dataCell,flagCell,varName,trialTypeIdx,tempContent)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`chunkDaysByTrialType`**, L959: `function [obj,chunkedDayInfo,trialTypeInfo] = chunkDaysByTrialType(obj,selVar,varargin)` — selectVar: e.g. {'choice','behSel'} varargin: selTime, chunkDays,selProp,stim,choice
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`buildGLM`**, L992: `function obj = buildGLM(obj)`
  - Operations: L1049 `regressorSetZ = reshape(regressorSet,size(regressorSet,1)*size(regressorSet,2),[]);`; L1050 `regressorSetZ = zscore(regressorSetZ,0,1);regressorSetZ = reshape(regressorSetZ,size(regressorSet,1),size(regressorSet,2),[]);`; L1051 `X = reshape(regressorSetZ, [], size(regressorSet,3));`

- **`shiftReg`**, L1092: `function newReg = shiftReg(reg,shiftStart,shiftEnd)`
  - Operations: L1096 `newReg(:,:,k) = circshift(reg,nReg(k),1);`

- **`visualizePSTHcluster`**, L1102: `function visualizePSTHcluster(obj)`
  - Operations: L1113 `plot(nanmean(nanmean(tempData{j}{plotIdx(i)}(clusterFlag2==k,:,:),1),3)); hold on;`

- **`visualizePSTH`**, L1123: `function visualizePSTH(obj, stim,choice, varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`computePSTH`**, L1135: `function selAct = computePSTH(obj,alignStr,missFlag,closeupFlag)` — plot PSTH function
  - Operations: L1155 `tempMeanColorAxis = cellfun(@(x)(nanmean(x,3)),selAct,'UniformOutput',false);`; L1156 `tempMeanColorAxis = max(cellfun(@(x)(prctile(x(:),99)),tempMeanColorAxis));`; L1158 `[~,sortIdx] = sort(nanmean(nanmean(selAct{19}(:,31:40,:),3),2),'descend');`

- **`loadTC`**, L1305: `function actCell = loadTC(TCname,keyField)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`spkNorm`**, L1325: `function actCell = spkNorm(actCell)`
  - Operations: L1327 `spkVarBef = fn_cell2mat(cellfun(@(x)(var(x,0,1)),actCell,'UniformOutput',false),1);`; L1328 `spkMeanBef = fn_cell2mat(cellfun(@(x)(nanmean(x,1)),actCell,'UniformOutput',false),1);`; L1334 `temp = norm(tempTrace);`

- **`reportActCellNan`**, L1356: `function reportActCellNan(actCell,keyField,stageName)`
  - Operations: L1370 `nNan = nNan + sum(isnan(actCell{i}(:)));`

- **`getSessionInfo`**, L1380: `function [sessionInfo, alignmentOps] =getSessionInfo(infoName,actCell,trackingName,alignOpsPath,obj)` — load sessionInfo
  - Operations: L1413 `cellFlag = cellfun(@(x)(nanmean(x,2)) > 0.4,sessionInfo.ishere,'UniformOutput',true);`

- **`normalizeSessionInfo`**, L1422: `function sessionInfo = normalizeSessionInfo(sessionInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`renameSessionInfoVar`**, L1434: `function sessionInfo = renameSessionInfoVar(sessionInfo,oldName,newName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/object_organzier/ExperimentManager.m`

**Role:** class. **Source:** [organizer/object_organzier/ExperimentManager.m](object_organzier/ExperimentManager.m).

**Purpose:** Stateful data/API container; see the methods listed below.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`ExperimentManager`**, L7: `function obj = ExperimentManager(animalList)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`runMethod`**, L11: `function results = runMethod(obj, methodName, varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selectByArea`**, L23: `function selected = selectByArea(obj, area)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/object_organzier/fn_encodeTrainingLabels.m`

**Role:** function. **Source:** [organizer/object_organzier/fn_encodeTrainingLabels.m](object_organzier/fn_encodeTrainingLabels.m).

**Purpose / source contract:**

> FN_ENCODETRAININGLABELS Add task accuracy and training-period labels.
> 
> Adds per-session:
>   T1acc, T2acc, T1nTrial, T2nTrial, taskLabel, dayLabel
> 
> taskLabel is one of {'T1','T2','Int',''}.
> dayLabel is one of {'T1E','T1M','T1L','T2E','T2M','T2L','Int',''}.
> dayLabel is assigned per date, so all task sessions on the same day share
> the same dayLabel.
> Optional manualDayLabels: one text label per session row. If supplied,
> preserve these labels and skip automatic learning-period detection, while
> still computing taskLabel, accuracy, and trial counts. [] uses detection.

**Inputs → outputs (MATLAB signature):**

```matlab
function sessionInfo = fn_encodeTrainingLabels(sessionInfo,manualDayLabels)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L59
sessionInfo.T1nTrial(i) = sum(t1Trial);
% L60
sessionInfo.T2nTrial(i) = sum(t2Trial);
% L119
nT1Trial = sum(t1Trial);
% L120
nT2Trial = sum(t2Trial);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_encodeTrainingLabels`**, L1: `function sessionInfo = fn_encodeTrainingLabels(sessionInfo,manualDayLabels)` — FN_ENCODETRAININGLABELS Add task accuracy and training-period labels. Adds per-session:   T1acc, T2acc, T1nTrial, T2nTrial, taskLabel, dayLabel
  - Operations: L59 `sessionInfo.T1nTrial(i) = sum(t1Trial);`; L60 `sessionInfo.T2nTrial(i) = sum(t2Trial);`

- **`isBehaviorSession`**, L89: `function tf = isBehaviorSession(sessionType)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`assignDayLabels`**, L96: `function dayLabel = assignDayLabels(sessionInfo)`
  - Operations: L119 `nT1Trial = sum(t1Trial);`; L120 `nT2Trial = sum(t2Trial);`

- **`assignSingleTaskDayLabels`**, L153: `function dayLabelByDay = assignSingleTaskDayLabels(taskDays,dayTaskLabel,dayAcc,dayLabelByDay,taskName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`enforceMonotonicTaskPeriod`**, L184: `function dayLabelByDay = enforceMonotonicTaskPeriod(dayLabelByDay,dayIdx,taskName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getTableCell`**, L202: `function value = getTableCell(column,rowIdx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`charValue`**, L210: `function value = charValue(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`concatBehSel`**, L225: `function behDay = concatBehSel(behCell)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/object_organzier/fn_getBehTrialInfo.m`

**Role:** function. **Source:** [organizer/object_organzier/fn_getBehTrialInfo.m](object_organzier/fn_getBehTrialInfo.m).

**Purpose / source contract:**

> GETBEHTRIALINFO Create session- and trial-level behavioral tables.
> 
> [sessionInfoBeh,trialInfo] = getBehTrialInfo(sessionInfo)
> 
> sessionInfoBeh contains every 2AFC session, including behavior-only
> sessions. It preserves the input table's row order and variables except
> for the neural trial arrays listed in sessionVariablesToRemove below.
> sessionRec is copied unchanged, so recorded sessions continue to map back
> to the original neural-session indexing used by Animal.
> 
> trialInfo contains one row per trial. Session values are repeated for all
> trials in that session, every selected behSel variable becomes a regular
> table variable, and each wheel variable is stored as one nTime-by-1 trace
> per row. Sessions with an empty behSel remain in sessionInfoBeh and
> contribute zero rows to trialInfo.
> 
> Edit the cell arrays in the configuration block to change the fields that
> are retained. An empty behaviorVariablesToKeep means keep every variable

**Inputs → outputs (MATLAB signature):**

```matlab
function [sessionInfoBeh,trialInfo] = fn_getBehTrialInfo(sessionInfo)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getBehTrialInfo`**, L1: `function [sessionInfoBeh,trialInfo] = fn_getBehTrialInfo(sessionInfo)` — GETBEHTRIALINFO Create session- and trial-level behavioral tables. [sessionInfoBeh,trialInfo] = getBehTrialInfo(sessionInfo)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`assertVariablesExist`**, L154: `function assertVariablesExist(inputTable,variableNames,tableName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalizeTextColumn`**, L163: `function values = normalizeTextColumn(values)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getCellValue`**, L180: `function value = getCellValue(column,rowIndex,variableName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/object_organzier/fn_parseTrial.m`

**Role:** function. **Source:** [organizer/object_organzier/fn_parseTrial.m](object_organzier/fn_parseTrial.m).

**Purpose / source contract:**

> selDay = [111723, 111823];

**Inputs → outputs (MATLAB signature):**

```matlab
function [dffList, selectedBehList,behOps] = fn_parseTrial(F, beh, Fops, behOps,alignFlag)
```

**Direct named dependencies:** [helper_function/fn_catFillNan.m](../helper_function/fn_catFillNan.m); [organizer/object_organzier/fn_parseTrialTC.m](object_organzier/fn_parseTrialTC.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_parseTrial`**, L1: `function [dffList, selectedBehList,behOps] = fn_parseTrial(F, beh, Fops, behOps,alignFlag)` — selDay = [111723, 111823];
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_parseTrialSession`**, L35: `function [dffStim,dffChoice, selectedBeh] = fn_parseTrialSession(Fnew, beh, Fops, selDayBeh, selSession,behOps)` — selDay = (selDayBeh);
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`dealWithExceptions`**, L58: `function dealWithExceptions()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadData`**, L107: `function loadData()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/object_organzier/fn_parseTrialTC.m`

**Role:** function. **Source:** [organizer/object_organzier/fn_parseTrialTC.m](object_organzier/fn_parseTrialTC.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [newFstim,newFchoice,newFreward] = fn_parseTrialTC(F,behData)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_parseTrialTC`**, L1: `function [newFstim,newFchoice,newFreward] = fn_parseTrialTC(F,behData)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/object_organzier/fn_readAnimalImaging.m`

**Role:** function. **Source:** [organizer/object_organzier/fn_readAnimalImaging.m](object_organzier/fn_readAnimalImaging.m).

**Purpose / source contract:**

> FN_READANIMALIMAGING Explicit session/frame/trial queries against Animal HDF5.
> Select sessions by exactly one of SessionRows, SessionID, ImagingSessionIdx.
> A single session returns an array; several sessions return a column cell.
> Session reads: frames x neurons. Trial reads: neurons x time x trials.
> NeuronIDs are the original tracked column indices (same indexing as ishere).
> WindowFrames contains inclusive [first last] offsets from the alignment event.
> Missing events and frames outside the recording are returned as NaNs.
> Trials use current behSel row indices; selection.trialIDs retains source IDs.

**Inputs → outputs (MATLAB signature):**

```matlab
function [data,selection] = fn_readAnimalImaging(ani,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L11
addParameter(p,'SessionRows',[]);
% L12
addParameter(p,'SessionID',[]);
% L13
addParameter(p,'ImagingSessionIdx',[]);
% L14
addParameter(p,'Trials',[]);
% L15
addParameter(p,'Frames',[]);
% L16
addParameter(p,'NeuronIDs',[]);
% L17
addParameter(p,'Align','stim');
% L18
addParameter(p,'WindowFrames',[-30 69]);
% L19
addParameter(p,'Signal',ani.actType);
% L20
addParameter(p,'Normalize',isfield(ani.ops,'normSpk') && ani.ops.normSpk);
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L24
if sum(supplied) ~= 1
% L104
data{k} = permute(reshape(values,[size(frames) numel(neurons)]),[3 1 2]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_readAnimalImaging`**, L1: `function [data,selection] = fn_readAnimalImaging(ani,varargin)` — FN_READANIMALIMAGING Explicit session/frame/trial queries against Animal HDF5. Select sessions by exactly one of SessionRows, SessionID, ImagingSessionIdx. A single session returns an array; several sessions return a column cell. Session reads: frames x neurons. Trial reads: neurons x time x trials.
  - Operations: L24 `if sum(supplied) ~= 1`; L104 `data{k} = permute(reshape(values,[size(frames) numel(neurons)]),[3 1 2]);`

- **`readFrames`**, L117: `function values = readFrames(frames,neurons,info)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/object_organzier/fn_selSession.m`

**Role:** function. **Source:** [organizer/object_organzier/fn_selSession.m](object_organzier/fn_selSession.m).

**Purpose / source contract:**

> selectSessions - Select session indices based on date range, exact date, or session type
> 
> Inputs:
>   sessionInfo - table with fields: SessionDate, SessionType, etc.
>   method      - 'dayRange', 'date', or 'type'
>   param       - depends on method:
>                   - 'dayRange': [startDate endDate] (numeric)
>                   - 'date': exact numeric date (single number or array)
>                   - 'type': session type string (e.g. 'hab', 'train')
> 
> Output:
>   selectedIdx - indices of matching sessions

**Inputs → outputs (MATLAB signature):**

```matlab
function selectedIdx = fn_selSession(sessionInfo, method, param)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_selSession`**, L1: `function selectedIdx = fn_selSession(sessionInfo, method, param)` — selectSessions - Select session indices based on date range, exact date, or session type Inputs:   sessionInfo - table with fields: SessionDate, SessionType, etc.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/object_organzier/tests/testAnimalH5.m`

**Role:** function. **Source:** [organizer/object_organzier/tests/testAnimalH5.m](object_organzier/tests/testAnimalH5.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests = testAnimalH5
```

**Direct named dependencies:** [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [organizer/ops_param/dealExceptions.m](ops_param/dealExceptions.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L21
spk = {reshape(sin(1:2605*4),2605,4),reshape(cos(1:300*4),300,4),reshape(sin(1:521*4),521,4)};
% L78
weights = cellfun(@(x) size(x,1),raw); weights = weights/sum(weights);
% L83
scale(n) = scale(n) + norm(v)*weights(k);
```

**File / serialization boundaries:**

- L17: `save(fullfile(folder,'config.mat'),'-struct','myOps');`
- L18: `fid = fopen(fullfile(folder,'animalH5Fixture_param.m'),'w');`
- L19: `fprintf(fid,'myOps = load(fullfile(fileparts(mfilename(''fullpath'')),''config.mat''));\n');`
- L24: `save(myOps.spkname,'spk','-v7.3');`
- L26: `save(myOps.TCname,'dff','-v7.3');`
- L31: `save(myOps.infoName,'sessionInfo');`
- L34: `save(myOps.trackingName,'ishereFinal','roiFinal');`
- L37: `save(fullfile(folder,'ops.mat'),'ops','-v7.3');`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testAnimalH5`**, L1: `function tests = testAnimalH5`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L5: `function setupOnce(testCase)`
  - Operations: L21 `spk = {reshape(sin(1:2605*4),2605,4),reshape(cos(1:300*4),300,4),reshape(sin(1:521*4),521,4)};`

- **`teardownOnce`**, L47: `function teardownOnce(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMetadataMappingAndReuse`**, L53: `function testMetadataMappingAndReuse(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPartialReadsAndNormalization`**, L73: `function testPartialReadsAndNormalization(testCase)`
  - Operations: L78 `weights = cellfun(@(x) size(x,1),raw); weights = weights/sum(weights);`; L83 `scale(n) = scale(n) + norm(v)*weights(k);`

- **`testTrialQueriesAndMissingFrames`**, L93: `function testTrialQueriesAndMissingFrames(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testVirtualPadding`**, L111: `function testVirtualPadding(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMetadataSelectionAndLegacyParsing`**, L121: `function testMetadataSelectionAndLegacyParsing(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMetadataOnlyWithoutDatabase`**, L134: `function testMetadataOnlyWithoutDatabase(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDffAndFailedRebuild`**, L141: `function testDffAndFailedRebuild(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testRecordingCorrectionsWithoutTC`**, L152: `function testRecordingCorrectionsWithoutTC(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`restoreFiles`**, L162: `function restoreFiles(folder,files)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/object_organzier/tests/testAnimalTrialCuration.m`

**Role:** function. **Source:** [organizer/object_organzier/tests/testAnimalTrialCuration.m](object_organzier/tests/testAnimalTrialCuration.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testAnimalTrialCuration
```

**Direct named dependencies:** [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [organizer/trialCuration/config/fn_expertTrialSelectionConfig.m](trialCuration/config/fn_expertTrialSelectionConfig.m); [organizer/object_organzier/fn_getBehTrialInfo.m](object_organzier/fn_getBehTrialInfo.m); [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L41
cfg.minSessionsPerStage=1; cfg.numSessions=1;
% L53
cfg.loadNeural=true;
% L63
cfg.minSessionsPerStage=1; cfg.sessionCountMethod='fixed'; cfg.numSessions=1;
% L103
cfg.minSessionsPerStage=1;
% L104
cfg.sessionCountMethod='manual'; cfg.manualSessionCounts.(id)=1;
% L105
cfg.animalID='wrongInputID'; % The object is authoritative for its own identity.
% L144
cfg.minSessionsPerStage=1;
% L258
ops.dayLabel=["T1L","T1R"]; % Row vectors also become a session column.
% L259
ops.dayLabelName=fullfile(ops.alignOpsPath,'manualLabels.mat');
% L271
ops.dayLabel=["changed","changed"];
% L280
ops.dayLabelName=fullfile(ops.alignOpsPath,'manualLabels.mat');
% L302
ops.dayLabel="oneLabelForTwoSessions";
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L146
verifyEqual(t,sum(c.selectionQC.NSelected),4);
% L333
S.dffChoice={reshape(single(1:24),3,4,2);reshape(single(25:48),3,4,2)};
% L348
dff={reshape(single(1:900),300,3),reshape(single(901:1800),300,3)};
```

**File / serialization boundaries:**

- L23: `saved=load(ops.animalObjectFile,'ani');`
- L30: `saved=load(ops.animalObjectFile,'ani');`
- L90: `saved=load(ops.animalObjectFile,'ani');`
- L138: `save(ops.sessionInfoBehFile,'sessionInfoBeh'); save(ops.trialInfoFile,'trialInfo');`
- L140: `fid=fopen(ops.sessionInfoName,'w'); fprintf(fid,'not a MAT file'); fclose(fid);`
- L166: `sidecar=load(ops.trialInfoFile,'trialInfo');`
- L195: `save(ops.sessionInfoName,'sessionInfo','sessionInfoBeh','trialInfo');`
- L213: `saved=load(ops.animalObjectFile,'ani');`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testAnimalTrialCuration`**, L1: `function tests=testAnimalTrialCuration`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L5: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSeparateNeuralFileAndSavedObject`**, L12: `function testSeparateNeuralFileAndSavedObject(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testObjectQueryAndDeferredNeuralLoad`**, L36: `function testObjectQueryAndDeferredNeuralLoad(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualTrialNumbersNeuralLoad`**, L58: `function testManualTrialNumbersNeuralLoad(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testLegacyTrialDataMigration`**, L73: `function testLegacyTrialDataMigration(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualCountUsesAnimalIdentityBeforeSelecting`**, L98: `function testManualCountUsesAnimalIdentityBeforeSelecting(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCanonicalTrialsTakePriorityDuringMigration`**, L113: `function testCanonicalTrialsTakePriorityDuringMigration(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testLegacySessionOnlyMetadataMigration`**, L126: `function testLegacySessionOnlyMetadataMigration(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSidecarsAvoidNeuralReads`**, L135: `function testSidecarsAvoidNeuralReads(t)`
  - Operations: L146 `verifyEqual(t,sum(c.selectionQC.NSelected),4);`

- **`testSavedObjectTakesPriorityWithoutRewritingFiles`**, L156: `function testSavedObjectTakesPriorityWithoutRewritingFiles(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testIncompleteParsedSetRebuildsFromRaw`**, L174: `function testIncompleteParsedSetRebuildsFromRaw(t)` — Each missing file, and both absent sidecars, force a full rebuild.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCombinedFileAloneAlsoRebuilds`**, L191: `function testCombinedFileAloneAlsoRebuilds(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testExplicitSaveAndTrialInfo`**, L201: `function testExplicitSaveAndTrialInfo(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testFreshConstruction`**, L217: `function testFreshConstruction(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testUnparsedActivityAndBehaviorOnlyCreation`**, L236: `function testUnparsedActivityAndBehaviorOnlyCreation(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualLabelsSurviveParsing`**, L255: `function testManualLabelsSurviveParsing(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualLabelFileDuringConstruction`**, L277: `function testManualLabelFileDuringConstruction(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testBareDayLabelInParameterScript`**, L289: `function testBareDayLabelInParameterScript(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualLabelLengthIsValidated`**, L299: `function testManualLabelLengthIsValidated(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_fixture`**, L308: `function [id,ops,S]=fn_fixture(t)`
  - Operations: L333 `S.dffChoice={reshape(single(1:24),3,4,2);reshape(single(25:48),3,4,2)};`

- **`fn_parsedFixture`**, L337: `function fn_parsedFixture(ops,sessionInfo)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_rawFixture`**, L344: `function fn_rawFixture(ops)`
  - Operations: L348 `dff={reshape(single(1:900),300,3),reshape(single(901:1800),300,3)};`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/ops_param/dealExceptions.m`

**Role:** function. **Source:** [organizer/ops_param/dealExceptions.m](ops_param/dealExceptions.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function sessionInfo = dealExceptions(sessionInfo,animalName,animalID)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`dealExceptions`**, L1: `function sessionInfo = dealExceptions(sessionInfo,animalName,animalID)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/ops_param/zz151_AC1_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz151_AC1_param.m](ops_param/zz151_AC1_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz151_AC2_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz151_AC2_param.m](ops_param/zz151_AC2_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz153_AC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz153_AC_param.m](ops_param/zz153_AC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz153_PPC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz153_PPC_param.m](ops_param/zz153_PPC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz159_AC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz159_AC_param.m](ops_param/zz159_AC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz159_PPC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz159_PPC_param.m](ops_param/zz159_PPC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz170_AC1_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz170_AC1_param.m](ops_param/zz170_AC1_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz170_AC2_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz170_AC2_param.m](ops_param/zz170_AC2_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz172_PPC1_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz172_PPC1_param.m](ops_param/zz172_PPC1_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz172_PPC2_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz172_PPC2_param.m](ops_param/zz172_PPC2_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz173_AC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz173_AC_param.m](ops_param/zz173_AC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz173_PPC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz173_PPC_param.m](ops_param/zz173_PPC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz177_PPC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz177_PPC_param.m](ops_param/zz177_PPC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz180_AC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz180_AC_param.m](ops_param/zz180_AC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/ops_param/zz180_PPC_param.m`

**Role:** MATLAB script. **Source:** [organizer/ops_param/zz180_PPC_param.m](ops_param/zz180_PPC_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m).

**Purpose / source contract:**

> FN_DEFAULTTRIALSELECTIONCONFIG TCA: 16 conditions, four per learning bin.
> Order: early, middle, late, interleaved; within each: S1L, S2R, S3L, S4R.
> T1 uses T1E/M/L; T2 uses T2E/M/L. Both use Int at the end.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_defaultTrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L8
cfg.conditionDef = [ ...
% L25
cfg.RTRange=[0.35 0.65];
% L26
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L27
cfg.minSessionsPerStage=3;
% L28
cfg.lookaheadWeight = 0.75;
% L29
cfg.lookaheadSessions = 5;
% L31
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L32
cfg.autoSessionRange=[0.30 1.00];
% L33
cfg.autoSessionSmoothWindow=5;
% L34
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_defaultTrialSelectionConfig`**, L1: `function cfg = fn_defaultTrialSelectionConfig()` — FN_DEFAULTTRIALSELECTIONCONFIG TCA: 16 conditions, four per learning bin. Order: early, middle, late, interleaved; within each: S1L, S2R, S3L, S4R. T1 uses T1E/M/L; T2 uses T2E/M/L. Both use Int at the end.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m](trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EARLYLATEBLOCKTRIALSELECTIONCONFIG First/last blocks across ONE animal.
> Build this configuration separately for each animal's full trialInfo table.
> A block = date + sessionName; taskLabel identifies T1, T2 or Int.
> First T1/T2 blocks: before the first Int block, across all learning phases.
> Late blocks: within dayLabel Int (configurable InterleavedDayLabels).

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,blockAudit]=fn_earlyLateBlockTrialSelectionConfig(T,varargin)
```

**Direct named dependencies:** [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m); [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L8
addParameter(p,'NumBlocks',2,@(x)isnumeric(x)&&isscalar(x)&&isfinite(x)&&x>=1&&fix(x)==x);
% L9
addParameter(p,'InterleavedDayLabels',"Int",@(x)ischar(x)||isstring(x)||iscellstr(x));
% L61
cfg.minSessionsPerStage=1;
% L64
cfg.sessionCountMethod='fixed'; cfg.numSessions=Inf;
% L77
cfg.blockAudit=blockAudit;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_earlyLateBlockTrialSelectionConfig`**, L1: `function [cfg,blockAudit]=fn_earlyLateBlockTrialSelectionConfig(T,varargin)` — FN_EARLYLATEBLOCKTRIALSELECTIONCONFIG First/last blocks across ONE animal. Build this configuration separately for each animal's full trialInfo table. A block = date + sessionName; taskLabel identifies T1, T2 or Int. First T1/T2 blocks: before the first Int block, across all learning phases.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](trialCuration/config/fn_earlyT1TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EARLYT1TRIALSELECTIONCONFIG Six conditions each for T1E and T1M.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_earlyT1TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L6
cfg.conditionDef = [ ...
% L19
cfg.neuralField = 'dffChoice';
% L22
cfg.minTrials = 10;
% L23
cfg.useRTFilter = true;
% L24
cfg.RTRange = [0.2 0.65];
% L27
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L28
cfg.minSessionsPerStage=4;
% L29
cfg.matchRemaining = false;    % Continue phase rounds after the minimum quotas.
% L30
cfg.lookaheadWeight = 0.75;
% L31
cfg.lookaheadSessions = 5;
% L34
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L35
cfg.autoSessionRange=[0.8 1.0]; % percentage of sessions to include in neural tracking
% L36
cfg.autoSessionSmoothWindow=5;
% L37
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_earlyT1TrialSelectionConfig`**, L1: `function cfg = fn_earlyT1TrialSelectionConfig()` — FN_EARLYT1TRIALSELECTIONCONFIG Six conditions each for T1E and T1M.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_earlyT2TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_earlyT2TrialSelectionConfig.m](trialCuration/config/fn_earlyT2TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EARLYT2TRIALSELECTIONCONFIG Twelve conditions each for T2E and T2M.
> Include S1/S2 and S3/S4 with both choices during early T2 learning.
> No taskLabel restriction: T1-only, T2-only and mixed blocks can contribute.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_earlyT2TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L7
cfg.conditionDef = [ ...
% L32
cfg.RTRange=[0.35 0.65];
% L33
cfg.trackingMethod='greedy';
% L34
cfg.minSessionsPerStage=3;
% L35
cfg.requireCorrect=false;
% L36
cfg.sessionCountMethod='fixed'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L37
cfg.autoSessionRange=[0.30 1.00];
% L38
cfg.autoSessionSmoothWindow=5;
% L39
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_earlyT2TrialSelectionConfig`**, L1: `function cfg = fn_earlyT2TrialSelectionConfig()` — FN_EARLYT2TRIALSELECTIONCONFIG Twelve conditions each for T2E and T2M. Include S1/S2 and S3/S4 with both choices during early T2 learning. No taskLabel restriction: T1-only, T2-only and mixed blocks can contribute.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_expertTrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_expertTrialSelectionConfig.m](trialCuration/config/fn_expertTrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving.
> Edit this file to configure a selection, or modify the returned cfg directly.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_expertTrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L14
cfg.conditionDef = [ ...
% L30
cfg.RTRange=[0.2 0.65];
% L31
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L32
cfg.minSessionsPerStage=3;
% L33
cfg.lookaheadWeight = 0.75;
% L34
cfg.lookaheadSessions = 5;
% L36
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L37
cfg.autoSessionRange=[0.30 0.8]; % percentage of sessions to include in neural tracking
% L38
cfg.autoSessionSmoothWindow=5;
% L39
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_expertTrialSelectionConfig`**, L1: `function cfg = fn_expertTrialSelectionConfig()` — FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving. Edit this file to configure a selection, or modify the returned cfg directly.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_Int_TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_Int_TrialSelectionConfig.m](trialCuration/config/fn_Int_TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving.
> Edit this file to configure a selection, or modify the returned cfg directly.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_Int_TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.conditionDef = [ ...
% L27
cfg.minTrials = 2;
% L28
cfg.useRTFilter = true;
% L29
cfg.RTRange = [0.2 0.65];
% L32
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L33
cfg.minSessionsPerStage=4;
% L34
cfg.matchRemaining = false;    % Continue phase rounds after the minimum quotas.
% L35
cfg.lookaheadWeight = 0.75;
% L36
cfg.lookaheadSessions = 5;
% L39
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L40
cfg.autoSessionRange=[1.0 1.0]; % percentage of sessions to include in neural tracking
% L41
cfg.autoSessionSmoothWindow=5;
% L42
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_Int_TrialSelectionConfig`**, L1: `function cfg = fn_Int_TrialSelectionConfig()` — FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving. Edit this file to configure a selection, or modify the returned cfg directly.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving.
> Edit this file to configure a selection, or modify the returned cfg directly.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_T2E_Int_TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.conditionDef = [ ...
% L27
cfg.minTrials = 2;
% L28
cfg.useRTFilter = true;
% L29
cfg.RTRange = [0.2 0.65];
% L32
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L33
cfg.minSessionsPerStage=4;
% L34
cfg.matchRemaining = false;    % Continue phase rounds after the minimum quotas.
% L35
cfg.lookaheadWeight = 0.75;
% L36
cfg.lookaheadSessions = 5;
% L39
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L40
cfg.autoSessionRange=[0.8 1.0]; % percentage of sessions to include in neural tracking
% L41
cfg.autoSessionSmoothWindow=5;
% L42
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_T2E_Int_TrialSelectionConfig`**, L1: `function cfg = fn_T2E_Int_TrialSelectionConfig()` — FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving. Edit this file to configure a selection, or modify the returned cfg directly.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving.
> Edit this file to configure a selection, or modify the returned cfg directly.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_T2E_T2L_Int_TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.conditionDef = [ ...
% L31
cfg.minTrials = 2;
% L32
cfg.useRTFilter = true;
% L33
cfg.RTRange = [0.2 0.65];
% L36
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L37
cfg.minSessionsPerStage=4;
% L38
cfg.matchRemaining = false;    % Continue phase rounds after the minimum quotas.
% L39
cfg.lookaheadWeight = 0.75;
% L40
cfg.lookaheadSessions = 5;
% L43
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L44
cfg.autoSessionRange=[0.8 1.0]; % percentage of sessions to include in neural tracking
% L45
cfg.autoSessionSmoothWindow=5;
% L46
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_T2E_T2L_Int_TrialSelectionConfig`**, L1: `function cfg = fn_T2E_T2L_Int_TrialSelectionConfig()` — FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving. Edit this file to configure a selection, or modify the returned cfg directly.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_T2L_Int_TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_T2L_Int_TrialSelectionConfig.m](trialCuration/config/fn_T2L_Int_TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving.
> Edit this file to configure a selection, or modify the returned cfg directly.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_T2L_Int_TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.conditionDef = [ ...
% L27
cfg.minTrials = 2;
% L28
cfg.useRTFilter = true;
% L29
cfg.RTRange = [0.2 0.65];
% L32
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L33
cfg.minSessionsPerStage=4;
% L34
cfg.matchRemaining = false;    % Continue phase rounds after the minimum quotas.
% L35
cfg.lookaheadWeight = 0.75;
% L36
cfg.lookaheadSessions = 5;
% L39
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L40
cfg.autoSessionRange=[0.8 1.0]; % percentage of sessions to include in neural tracking
% L41
cfg.autoSessionSmoothWindow=5;
% L42
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_T2L_Int_TrialSelectionConfig`**, L1: `function cfg = fn_T2L_Int_TrialSelectionConfig()` — FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving. Edit this file to configure a selection, or modify the returned cfg directly.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/config/fn_TCA_TrialSelectionConfig.m`

**Role:** function. **Source:** [organizer/trialCuration/config/fn_TCA_TrialSelectionConfig.m](trialCuration/config/fn_TCA_TrialSelectionConfig.m).

**Purpose / source contract:**

> FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving.
> Edit this file to configure a selection, or modify the returned cfg directly.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_TCA_TrialSelectionConfig()
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.conditionDef = [ ...
% L36
cfg.minTrials = 2;
% L37
cfg.useRTFilter = true;
% L38
cfg.RTRange = [0.2 2.5];
% L39
cfg.neuralField = 'dffStimChoice';
% L42
cfg.trackingMethod='lookahead'; % Or 'error' or 'greedy'.
% L43
cfg.minSessionsPerStage=5;
% L44
cfg.matchRemaining = false;    % Continue phase rounds after the minimum quotas.
% L45
cfg.lookaheadWeight = 0.75;
% L46
cfg.lookaheadSessions = 5;
% L49
cfg.sessionCountMethod='auto'; % 'auto', 'manual', or 'fixed' with cfg.numSessions.
% L50
cfg.autoSessionRange=[0.28 0.7]; % percentage of sessions to include in neural tracking
% L51
cfg.autoSessionSmoothWindow=5;
% L52
cfg.manualSessionCounts=struct(); % e.g. cfg.manualSessionCounts.zz153_AC=40;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_TCA_TrialSelectionConfig`**, L1: `function cfg = fn_TCA_TrialSelectionConfig()` — FN_EXPERTTRIALSELECTIONCONFIG Late learning, T2 probes, retraining and interleaving. Edit this file to configure a selection, or modify the returned cfg directly.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/example/example_animalTrialSelection.m`

**Role:** MATLAB script. **Source:** [organizer/trialCuration/example/example_animalTrialSelection.m](trialCuration/example/example_animalTrialSelection.m).

**Purpose / source contract:**

> 1. Create/load a metadata-only Animal object.

**Execution sections (source order):**

1. L1: 1. Create/load a metadata-only Animal object.
2. L12: 2. Select trials using the object's trialInfo and sessionInfoBeh.
3. L30: 3. Choose the session count, then load only when ready for neural analysis.
4. L38: 4. Reload the saved metadata object later (no constructor/raw-data parsing).
5. L44: 5. Alternatively, load trials identified by hand.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m); [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L20
cfg.trackingMethod='greedy';
% L21
cfg.minSessionsPerStage=3;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L39: `saved=load(ani.ops.animalObjectFile,'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/example/example_compareTrackingMethods.m`

**Role:** MATLAB script. **Source:** [organizer/trialCuration/example/example_compareTrackingMethods.m](trialCuration/example/example_compareTrackingMethods.m).

**Purpose / source contract:**

> Compare greedy and lookahead using an existing Animal's metadata.
> First create ani, e.g. ani=Animal('zz153_AC'). No neural data is loaded here.

**Execution sections (source order):**

1. L1: Compare greedy and lookahead using an existing Animal's metadata.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L5
cfg.minSessionsPerStage=3;
% L6
cfg.matchRemaining=false; % Both methods release matching after the minimums.
% L7
cfg.makePlots=false;
% L8
cfg.loadNeural=false;
% L9
cfg.numSessions=Inf;
% L10
cfg.trackingMethod='greedy';
% L12
cfg.trackingMethod='lookahead';
% L13
cfg.lookaheadWeight=0.75;
% L14
cfg.lookaheadSessions=5;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/example/example_trialSelection.m`

**Role:** MATLAB script. **Source:** [organizer/trialCuration/example/example_trialSelection.m](trialCuration/example/example_trialSelection.m).

**Purpose / source contract:**

> 1. Query trials and inspect session/cell tracking using metadata only.
> Run sections separately. Add the package and its function subfolders.

**Execution sections (source order):**

1. L1: 1. Query trials and inspect session/cell tracking using metadata only.
2. L23: 2. Choose a prefix after inspecting the curve; no file reload.
3. L32: 3. Only now load the large file and extract those trials.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m); [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L13
cfg.trackingMethod='greedy'; % Or 'error' for median-map squared error.
% L14
cfg.minSessionsPerStage=3;
% L15
cfg.matchRemaining=true;
% L17
cfg.numSessions=Inf; % Display the full curve before choosing a prefix.
% L18
cfg.loadNeural=false;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/fn_evaluateTrialTracking.m`

**Role:** function. **Source:** [organizer/trialCuration/fn_evaluateTrialTracking.m](trialCuration/fn_evaluateTrialTracking.m).

**Purpose / source contract:**

> FN_EVALUATETRIALTRACKING Rank sessions using ops.mat, without parsed activity.
> tracking = fn_evaluateTrialTracking(trials,'B:\zz172_PPC2\ops.mat')
> Concatenate trialTypeInfo tables from ONE animal to combine stages/types.
> Duplicate original trials count once. No parsedTrial.mat is opened.
> 
> Offset maps come from ops.offsetMap. Session date/name are matched to
> ops.imagingFilename, independently of trial table order. If imagingFilename
> is absent, sessionRec must index the original recording order in ops.
> ops.mouseArea is not required or used to identify sessions.
> 
> Presence flags come from trials.ishere when supplied. Otherwise loads only
> ishereFinal (sessions x neurons) from stackROI_final_tracked.mat beside ops.
> 'TrackingFile',path overrides that fallback. 'Plot',false suppresses plots.
> Alternatively, use fn_evaluateTrialTracking(trials,[], 'SessionInfoFile',file).
> Loads ONLY sessionInfoBeh from file and uses its per-session offsetMap and
> ishere directly. This supports registrations split from days into sessions.
> Matching uses date/sessionName, or sessionRec as an identifier (not a row).
> No ops or separate tracking file is read in this mode. Output sessionInfoRow

**Inputs → outputs (MATLAB signature):**

```matlab
function tracking = fn_evaluateTrialTracking(trials, opsFile, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L59
addParameter(p,'Plot',true,@(x)islogical(x)&&isscalar(x));
% L60
addParameter(p,'TrackingFile','');
% L61
addParameter(p,'SessionInfoFile','');
% L62
addParameter(p,'SessionInfo',[],@(x)isempty(x)||istable(x));
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L251
nnz(~eligible),sum(nTrials(~eligible)));
% L263
sessions.trialWeight = sessions.nTrials/sum(sessions.nTrials);
% L271
sessions.meanAbsoluteOffset(j) = mean(abs(m(valid)-reference(valid)));
% L286
curve = table((1:nSession)',cumsum(sessions.nTrials),sum(trackedNeurons,1)', ...
```

**File / serialization boundaries:**

- L87: `d = load(char(sessionInfoFile),'sessionInfoBeh');`
- L97: `d = load(char(opsFile),'ops');`
- L187: `d = load(char(presenceFile),'ishereFinal');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_evaluateTrialTracking`**, L1: `function tracking = fn_evaluateTrialTracking(trials, opsFile, varargin)` — FN_EVALUATETRIALTRACKING Rank sessions using ops.mat, without parsed activity. tracking = fn_evaluateTrialTracking(trials,'B:\zz172_PPC2\ops.mat') Concatenate trialTypeInfo tables from ONE animal to combine stages/types. Duplicate original trials count once. No parsedTrial.mat is opened.
  - Operations: L251 `nnz(~eligible),sum(nTrials(~eligible)));`; L263 `sessions.trialWeight = sessions.nTrials/sum(sessions.nTrials);`; L271 `sessions.meanAbsoluteOffset(j) = mean(abs(m(valid)-reference(valid)));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/fn_evaluateTrialTrackingBalanced.m`

**Role:** function. **Source:** [organizer/trialCuration/fn_evaluateTrialTrackingBalanced.m](trialCuration/fn_evaluateTrialTrackingBalanced.m).

**Purpose / source contract:**

> FN_EVALUATETRIALTRACKINGBALANCED Select sessions in learning-phase rounds.
> tracking = fn_evaluateTrialTrackingBalanced(trials, opsFile, ...
>     'PhaseOrder', ["T1E","T1M","T1L"], 'Method', 'error')
> 
> Inputs: one animal's selected trials table (including dayLabel), and ops.mat.
> Reuses fn_evaluateTrialTracking for loading/mapping only; no parsedTrial
> activity is loaded. Its ranking and reference are replaced here.
> 
> Reference(p) = median of eligible session offset maps at pixel p.
> Error(s) = mean((offsetMap_s(p)-Reference(p)).^2) over finite pixels.
> Sessions have equal weight, regardless of selected trial counts. The
> reference stays fixed throughout selection. Nonfinite values are omitted.
> 
> Method 'error' (default): lowest mean squared error among candidates.
> Method 'greedy': largest intersection of ishere==1 with ALL previously
> selected sessions. The first session maximizes its own neuron count.
> Greedy ties use lower squared error; all remaining ties use opsSessionIndex.
> Method 'lookahead': maximize nCommon + LookaheadWeight * mean(top pairwise

**Inputs → outputs (MATLAB signature):**

```matlab
function tracking = fn_evaluateTrialTrackingBalanced(trials, opsFile, varargin)
```

**Direct named dependencies:** [organizer/trialCuration/fn_evaluateTrialTracking.m](trialCuration/fn_evaluateTrialTracking.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L69
addParameter(p,'Method','error');
% L70
addParameter(p,'LookaheadWeight',0.75,@(x)isnumeric(x)&&isscalar(x)&&isfinite(x)&&x>=0);
% L71
addParameter(p,'LookaheadSessions',5,@(x)isnumeric(x)&&isscalar(x)&&isfinite(x)&&x>=1&&x==fix(x));
% L72
addParameter(p,'PhaseOrder',[]);
% L73
addParameter(p,'MinSessionsPerStage',3,@(x)isnumeric(x)&&isvector(x)&& ...
% L75
addParameter(p,'MatchRemaining',true,@(x)islogical(x)&&isscalar(x));
% L76
addParameter(p,'Plot',true,@(x)islogical(x)&&isscalar(x));
% L77
addParameter(p,'TrackingFile','');
% L78
addParameter(p,'SessionInfoFile','');
% L79
addParameter(p,'SessionInfo',[],@(x)isempty(x)||istable(x));
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L137
referenceSessionCounts = sum(isfinite(stack),3);
% L144
mse(j) = mean((map(valid)-reference(valid)).^2);
% L179
nCommon = sum(presence(:,candidates)&common,1)';
% L189
candidateMean(c) = mean(overlap(bestNeighbors));
% L223
sessions.nTrackedAfterSelection = sum(tracked,1)';
% L242
tracking.minimumPrefixLength = sum(target);
% L248
tracking.curve = table((1:nSession)',cumsum(sessions.nTrials),sum(tracked,1)', ...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_evaluateTrialTrackingBalanced`**, L1: `function tracking = fn_evaluateTrialTrackingBalanced(trials, opsFile, varargin)` — FN_EVALUATETRIALTRACKINGBALANCED Select sessions in learning-phase rounds. tracking = fn_evaluateTrialTrackingBalanced(trials, opsFile, ...     'PhaseOrder', ["T1E","T1M","T1L"], 'Method', 'error')
  - Operations: L137 `referenceSessionCounts = sum(isfinite(stack),3);`; L144 `mse(j) = mean((map(valid)-reference(valid)).^2);`; L179 `nCommon = sum(presence(:,candidates)&common,1)';`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/fn_prepareNeuralData.m`

**Role:** function. **Source:** [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m).

**Purpose / source contract:**

> FN_PREPARENEURALDATA Load neural activity only after trials/sessions are chosen.
> First output contains data/configuration only; second output holds figures.
> Figures inherited from trial selection are also moved to the second output.
> Existing figures remain open. Hidden PNG-only figures are closed and return [].
> Accepts a parsedTrial.mat path or an already-loaded sessionInfo table.
> All neuron rows are retained; tracking.selectedNeuronIDs gives common cells.
> 'DataPath','': override the neural source with a MAT file or containing folder.
> A folder uses the original source filename (or animalID_parsedTrial.mat when
> no source filename is available). Relative paths are relative to pwd.
> The actual file loaded is recorded in curated.neuralSourceFile.
> 'ShowPlots',false: display neural QC figures (default: no display).
> 'PlotSavePath','': folder for PNGs and editable FIGs (default: no saving).
> A save folder alone generates PNGs and FIGs using hidden figures, then closes them.
> Includes the tracking tradeoff curve and selected session count, if available.
> Trial-selection plots are controlled separately by fn_prepareTrialData's
> MakePlot argument. Saved filenames are in curated.plotFiles.
> Manual entry: replace curated with a row-number vector (one ManualTrials group)
> or cell array (one list per cfg.conditionDef), and supply 'TrialInfo',table,

**Inputs → outputs (MATLAB signature):**

```matlab
function [curated,figures] = fn_prepareNeuralData(curated,sessionInfoFile,varargin)
```

**Direct named dependencies:** [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/helper/fn_extractSelectedNeuralTrials.m](trialCuration/helper/fn_extractSelectedNeuralTrials.m); [organizer/trialCuration/helper/fn_loadTrialTable.m](trialCuration/helper/fn_loadTrialTable.m); [organizer/trialCuration/helper/fn_makeDffStimChoice.m](trialCuration/helper/fn_makeDffStimChoice.m); [organizer/trialCuration/helper/fn_makeDroppedTrialReport.m](trialCuration/helper/fn_makeDroppedTrialReport.m); [organizer/trialCuration/helper/fn_makeSessionAuditTable.m](trialCuration/helper/fn_makeSessionAuditTable.m); [organizer/trialCuration/helper/fn_makeTrialCountQCTable.m](trialCuration/helper/fn_makeTrialCountQCTable.m); [organizer/trialCuration/helper/fn_normalizeNeuralData.m](trialCuration/helper/fn_normalizeNeuralData.m); [organizer/trialCuration/helper/fn_organizeConditionData.m](trialCuration/helper/fn_organizeConditionData.m); [organizer/trialCuration/helper/fn_plotMeanTCQC.m](trialCuration/helper/fn_plotMeanTCQC.m); [organizer/trialCuration/helper/fn_plotSessionAmplitudeQC.m](trialCuration/helper/fn_plotSessionAmplitudeQC.m); [organizer/trialCuration/helper/fn_plotTrackingQC.m](trialCuration/helper/fn_plotTrackingQC.m); [organizer/trialCuration/helper/fn_plotTrialCountQC.m](trialCuration/helper/fn_plotTrialCountQC.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/tracking/fn_trackedNeuronQC.m](trialCuration/tracking/fn_trackedNeuronQC.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L29
addParameter(p,'DataPath','',@(x)(ischar(x)&&(isrow(x)||isempty(x)))|| ...
% L31
addParameter(p,'ShowPlots',false,@(x)islogical(x)&&isscalar(x));
% L32
addParameter(p,'Config',[],@(x)isempty(x)||(isstruct(x)&&isscalar(x)));
% L33
addParameter(p,'TrialInfo',[]);
% L34
addParameter(p,'TrialNumberField','',@(x)ischar(x)||(isstring(x)&&isscalar(x)));
% L35
addParameter(p,'GroupManualTrialsByCondition',false,@(x)islogical(x)&&isscalar(x));
% L36
addParameter(p,'SessionInfoBeh',[]);
% L37
addParameter(p,'PlotSavePath','',@(x)(ischar(x)&&isrow(x))|| ...
% L46
cfg.loadNeural=false; % Rank/select sessions before opening neural arrays.
% L47
cfg.saveFile=''; % Save only the completed neural result below.
% L79
cfg.alignedEventFrame=curated.neuralAlignment.choiceFrame;
% L80
cfg.alignedEventName='Choice (composite)';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L115: `exportgraphics(fig,file,'Resolution',150);`
- L116: `savefig(fig,[file(1:end-4) '.fig']);`
- L130: `if ~isempty(cfg.saveFile), save(cfg.saveFile,'curated','-v7.3'); end`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareNeuralData`**, L1: `function [curated,figures] = fn_prepareNeuralData(curated,sessionInfoFile,varargin)` — FN_PREPARENEURALDATA Load neural activity only after trials/sessions are chosen. First output contains data/configuration only; second output holds figures. Figures inherited from trial selection are also moved to the second output. Existing figures remain open. Hidden PNG-only figures are closed and return [].
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_closePlot`**, L133: `function fn_closePlot(fig)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_resolveNeuralSource`**, L137: `function source=fn_resolveNeuralSource(source,dataPath,curated)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/fn_prepareTrialData.m`

**Role:** function. **Source:** [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m).

**Purpose / source contract:**

> FN_PREPARETRIALDATA Select trials and sessions using lightweight metadata.
> First output contains data/configuration only; second output holds figures.
> figures.tracking and figures.rt are empty when their plots are not created.
> Inputs are tables or *_trialInfo.mat and *_sessionInfoBeh.mat filenames.
> Default: no parsedTrial.mat load. Inspect tracking.curve, then use
> fn_chooseTrackedSessions and fn_prepareNeuralData when ready for neural activity.
> For the old in-memory sessionInfo workflow, set cfg.loadNeural=true.
> 'MakePlot',false: display RT and session/neuron tradeoff plots when true.
> This argument is independent of fn_prepareNeuralData's ShowPlots option.
> Plotting is controlled by function arguments, not cfg.makePlots.
> 'TrialNumbers',ids: explicitly select trialInfo row numbers instead
> of behavioral/RT filters. Vector -> one ManualTrials condition; cell array ->
> one list per cfg.conditionDef (labels retained). Session/tracking cfg applies.
> 'TrialNumberField','': use row numbers; set a column name to match IDs instead.
> 'GroupManualTrialsByCondition',true: split a numeric manual pool by the
> day/task labels and stimulus/action pairs in cfg.conditionDef; RT filters remain bypassed.

**Inputs → outputs (MATLAB signature):**

```matlab
function [curated,figures] = fn_prepareTrialData(trialInfo,sessionInfoBeh,cfg,varargin)
```

**Direct named dependencies:** [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m); [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/helper/fn_loadTrialTable.m](trialCuration/helper/fn_loadTrialTable.m); [organizer/trialCuration/helper/fn_plotRTQC.m](trialCuration/helper/fn_plotRTQC.m); [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/tracking/fn_rankTrialSessions.m](trialCuration/tracking/fn_rankTrialSessions.m); [organizer/trialCuration/helper/fn_selectManualTrials.m](trialCuration/helper/fn_selectManualTrials.m); [organizer/trialCuration/helper/fn_selectTrialsByCondition.m](trialCuration/helper/fn_selectTrialsByCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L20
addParameter(p,'MakePlot',false,@(x)islogical(x)&&isscalar(x));
% L21
addParameter(p,'TrialNumbers',[],@(x)isnumeric(x)||iscell(x));
% L22
addParameter(p,'GroupManualTrialsByCondition',false,@(x)islogical(x)&&isscalar(x));
% L23
addParameter(p,'TrialNumberField','',@(x)ischar(x)||(isstring(x)&&isscalar(x)));
% L47
cfg.conditionDef=defaults.conditionDef;
% L55
cfg.conditionDef=conditionDef;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L103: `save(cfg.saveFile,'curated','-v7.3');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareTrialData`**, L1: `function [curated,figures] = fn_prepareTrialData(trialInfo,sessionInfoBeh,cfg,varargin)` — FN_PREPARETRIALDATA Select trials and sessions using lightweight metadata. First output contains data/configuration only; second output holds figures. figures.tracking and figures.rt are empty when their plots are not created. Inputs are tables or *_trialInfo.mat and *_sessionInfoBeh.mat filenames.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/helper/fn_extractSelectedNeuralTrials.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_extractSelectedNeuralTrials.m](trialCuration/helper/fn_extractSelectedNeuralTrials.m).

**Purpose / source contract:**

> FN_EXTRACTSELECTEDNEURALTRIALS Map selected trials to aligned neural arrays.
> 
> All dropped-trial tables now have the SAME variables before vertcat.
> Every dropped trial always contains:
>   - sessionInfoRow  (NaN if no neural session exists)
>   - dropReason
> 
> Mapping:
>   trialInfo.sessionRec      -> sessionInfo.sessionRec
>   trialInfo.trialInSession -> neural array third dimension

**Inputs → outputs (MATLAB signature):**

```matlab
function neuralSelection = fn_extractSelectedNeuralTrials(sessionInfo,selection,cfg)
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_makeDffStimChoice.m](trialCuration/helper/fn_makeDffStimChoice.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L150
nBadIdx=nBadIdx+sum(~valid);
% L211
nTrial=sum(cellfun(@(x)size(x,3),chunks));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_extractSelectedNeuralTrials`**, L1: `function neuralSelection = fn_extractSelectedNeuralTrials(sessionInfo,selection,cfg)` — FN_EXTRACTSELECTEDNEURALTRIALS Map selected trials to aligned neural arrays. All dropped-trial tables now have the SAME variables before vertcat. Every dropped trial always contains:
  - Operations: L150 `nBadIdx=nBadIdx+sum(~valid);`

- **`fn_catChunks`**, L206: `function Xall=fn_catChunks(chunks)`
  - Operations: L211 `nTrial=sum(cellfun(@(x)size(x,3),chunks));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/helper/fn_loadTrialTable.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_loadTrialTable.m](trialCuration/helper/fn_loadTrialTable.m).

**Purpose / source contract:**

> FN_LOADTRIALTABLE Accept a table, or load only the named MAT-file variable.
> Metadata calls never fall back to loading sessionInfo from a parsed file.

**Inputs → outputs (MATLAB signature):**

```matlab
function T = fn_loadTrialTable(input,variableName)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L9: `data=load(char(input),variableName);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_loadTrialTable`**, L1: `function T = fn_loadTrialTable(input,variableName)` — FN_LOADTRIALTABLE Accept a table, or load only the named MAT-file variable. Metadata calls never fall back to loading sessionInfo from a parsed file.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/helper/fn_makeDffStimChoice.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_makeDffStimChoice.m](trialCuration/helper/fn_makeDffStimChoice.m).

**Purpose / source contract:**

> FN_MAKEDFFSTIMCHOICE Concatenate parsed arrays (source event at frame 31).
> 1:29 pre-stim; 30:32 stim 0/1/2; 33:35 choice -3/-2/-1;
> 36 choice onset; 37:100 choice +1:+64. The join is NOT continuous time.

**Inputs → outputs (MATLAB signature):**

```matlab
function [X,alignment]=fn_makeDffStimChoice(stim,choice)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_makeDffStimChoice`**, L1: `function [X,alignment]=fn_makeDffStimChoice(stim,choice)` — FN_MAKEDFFSTIMCHOICE Concatenate parsed arrays (source event at frame 31). 1:29 pre-stim; 30:32 stim 0/1/2; 33:35 choice -3/-2/-1; 36 choice onset; 37:100 choice +1:+64. The join is NOT continuous time.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/helper/fn_makeDroppedTrialReport.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_makeDroppedTrialReport.m](trialCuration/helper/fn_makeDroppedTrialReport.m).

**Purpose / source contract:**

> FN_MAKEDROPPEDTRIALREPORT Preserve all selected trials excluded from neural use.

**Inputs → outputs (MATLAB signature):**

```matlab
function report = fn_makeDroppedTrialReport(neuralSelection)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_makeDroppedTrialReport`**, L1: `function report = fn_makeDroppedTrialReport(neuralSelection)` — FN_MAKEDROPPEDTRIALREPORT Preserve all selected trials excluded from neural use.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/helper/fn_makeSessionAuditTable.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_makeSessionAuditTable.m](trialCuration/helper/fn_makeSessionAuditTable.m).

**Purpose / source contract:**

> FN_MAKESESSIONAUDITTABLE Show exactly which sessions contribute to each condition.

**Inputs → outputs (MATLAB signature):**

```matlab
function audit = fn_makeSessionAuditTable(neuralSelection)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_makeSessionAuditTable`**, L1: `function audit = fn_makeSessionAuditTable(neuralSelection)` — FN_MAKESESSIONAUDITTABLE Show exactly which sessions contribute to each condition.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_firstNum`**, L42: `function x=fn_firstNum(T,name,defaultVal)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_firstText`**, L48: `function x=fn_firstText(T,name,defaultVal)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/helper/fn_makeTrialCountQCTable.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_makeTrialCountQCTable.m](trialCuration/helper/fn_makeTrialCountQCTable.m).

**Purpose / source contract:**

> FN_MAKETRIALCOUNTQCTABLE Main condition-level trial availability summary.

**Inputs → outputs (MATLAB signature):**

```matlab
function qc = fn_makeTrialCountQCTable(neuralSelection,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_makeTrialCountQCTable`**, L1: `function qc = fn_makeTrialCountQCTable(neuralSelection,cfg)` — FN_MAKETRIALCOUNTQCTABLE Main condition-level trial availability summary.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/helper/fn_normalizeNeuralData.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_normalizeNeuralData.m](trialCuration/helper/fn_normalizeNeuralData.m).

**Purpose / source contract:**

> FN_NORMALIZENEURALDATA Interface for Ziyi's later normalization.

**Inputs → outputs (MATLAB signature):**

```matlab
function neuralSelection = fn_normalizeNeuralData(neuralSelection,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_normalizeNeuralData`**, L1: `function neuralSelection = fn_normalizeNeuralData(neuralSelection,cfg)` — FN_NORMALIZENEURALDATA Interface for Ziyi's later normalization.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/helper/fn_organizeConditionData.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_organizeConditionData.m](trialCuration/helper/fn_organizeConditionData.m).

**Purpose / source contract:**

> FN_ORGANIZECONDITIONDATA Easy condition-wise access for later analyses.

**Inputs → outputs (MATLAB signature):**

```matlab
function byCondition = fn_organizeConditionData(neuralSelection)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L19
C.meanTC=mean(C.neuralNorm,3,'omitnan');
% L20
C.populationMeanTC=mean(C.meanTC,1,'omitnan');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_organizeConditionData`**, L1: `function byCondition = fn_organizeConditionData(neuralSelection)` — FN_ORGANIZECONDITIONDATA Easy condition-wise access for later analyses.
  - Operations: L19 `C.meanTC=mean(C.neuralNorm,3,'omitnan');`; L20 `C.populationMeanTC=mean(C.meanTC,1,'omitnan');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/helper/fn_plotMeanTCQC.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_plotMeanTCQC.m](trialCuration/helper/fn_plotMeanTCQC.m).

**Purpose / source contract:**

> FN_PLOTMEANTCQC Adds aligned event marker for easier sanity checking.

**Inputs → outputs (MATLAB signature):**

```matlab
function fig = fn_plotMeanTCQC(byCondition,cfg,visibility)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotMeanTCQC`**, L1: `function fig = fn_plotMeanTCQC(byCondition,cfg,visibility)` — FN_PLOTMEANTCQC Adds aligned event marker for easier sanity checking.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/helper/fn_plotRTQC.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_plotRTQC.m](trialCuration/helper/fn_plotRTQC.m).

**Purpose / source contract:**

> FN_PLOTRTQC Six columns, ordered by training phase without changing selections.

**Inputs → outputs (MATLAB signature):**

```matlab
function fig = fn_plotRTQC(selection,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L19
q=prctile(allRT,[1 99]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotRTQC`**, L1: `function fig = fn_plotRTQC(selection,cfg)` — FN_PLOTRTQC Six columns, ordered by training phase without changing selections.
  - Operations: L19 `q=prctile(allRT,[1 99]);`

- **`fn_learningLayout`**, L40: `function [order,tiles,nRow]=fn_learningLayout(selection,nCol)` — Start T1, T2, retraining and Int on separate rows. More than six conditions in a group continue on the next row. Preserve input order within each phase.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/helper/fn_plotSessionAmplitudeQC.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_plotSessionAmplitudeQC.m](trialCuration/helper/fn_plotSessionAmplitudeQC.m).

**Purpose / source contract:**

> FN_PLOTSESSIONAMPLITUDEQC Raw session-level neural scale check.

**Inputs → outputs (MATLAB signature):**

```matlab
function fig = fn_plotSessionAmplitudeQC(neuralSelection,visibility)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L17
MeanAbsActivity(end+1,1)=mean(abs(Xi(:)),'omitnan'); %#ok<AGROW>
% L32
scatter(repmat(i,sum(m),1),MeanAbsActivity(m),35,'filled');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotSessionAmplitudeQC`**, L1: `function fig = fn_plotSessionAmplitudeQC(neuralSelection,visibility)` — FN_PLOTSESSIONAMPLITUDEQC Raw session-level neural scale check.
  - Operations: L17 `MeanAbsActivity(end+1,1)=mean(abs(Xi(:)),'omitnan'); %#ok<AGROW>`; L32 `scatter(repmat(i,sum(m),1),MeanAbsActivity(m),35,'filled');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/helper/fn_plotTrackingQC.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_plotTrackingQC.m](trialCuration/helper/fn_plotTrackingQC.m).

**Purpose / source contract:**

> FN_PLOTTRACKINGQC Plot the saved ranking curve without rerunning tracking.

**Inputs → outputs (MATLAB signature):**

```matlab
function fig = fn_plotTrackingQC(tracking,visibility)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTrackingQC`**, L1: `function fig = fn_plotTrackingQC(tracking,visibility)` — FN_PLOTTRACKINGQC Plot the saved ranking curve without rerunning tracking.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_markSelection`**, L26: `function fn_markSelection(ax,tracking)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/helper/fn_plotTrialCountQC.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_plotTrialCountQC.m](trialCuration/helper/fn_plotTrialCountQC.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fig = fn_plotTrialCountQC(qc,cfg,visibility)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTrialCountQC`**, L1: `function fig = fn_plotTrialCountQC(qc,cfg,visibility)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `organizer/trialCuration/helper/fn_selectManualTrials.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_selectManualTrials.m](trialCuration/helper/fn_selectManualTrials.m).

**Purpose / source contract:**

> FN_SELECTMANUALTRIALS Match table rows or explicit IDs, preserving source rows.
> A vector makes one ManualTrials group; cells correspond to cfg.conditionDef.
> groupByCondition splits a numeric pool by day/task labels and stimulus/action.
> Explicit lists replace behavioral/RT filters. Session checks still follow.

**Inputs → outputs (MATLAB signature):**

```matlab
function [selection,conditionDef]=fn_selectManualTrials(trialInfo,trialNumbers,conditionDef,idField,groupByCondition)
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_selectManualTrials`**, L1: `function [selection,conditionDef]=fn_selectManualTrials(trialInfo,trialNumbers,conditionDef,idField,groupByCondition)` — FN_SELECTMANUALTRIALS Match table rows or explicit IDs, preserving source rows. A vector makes one ManualTrials group; cells correspond to cfg.conditionDef. groupByCondition splits a numeric pool by day/task labels and stimulus/action. Explicit lists replace behavioral/RT filters. Session checks still follow.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/helper/fn_selectTrialsByCondition.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_selectTrialsByCondition.m](trialCuration/helper/fn_selectTrialsByCondition.m).

**Purpose / source contract:**

> FN_SELECTTRIALSBYCONDITION Behavioral selection only.
> Accepts any number of definitions; preserves sourceTrialRow for provenance.

**Inputs → outputs (MATLAB signature):**

```matlab
function selection = fn_selectTrialsByCondition(trialInfo,conditionDef,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_selectTrialsByCondition`**, L1: `function selection = fn_selectTrialsByCondition(trialInfo,conditionDef,cfg)` — FN_SELECTTRIALSBYCONDITION Behavioral selection only. Accepts any number of definitions; preserves sourceTrialRow for provenance.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/helper/fn_trialCondition.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m).

**Purpose / source contract:**

> FN_TRIALCONDITION One named behavioral condition for a selection preset.
> responseTypes: [] = any, 1 = rewarded, 2 = unrewarded probe.

**Inputs → outputs (MATLAB signature):**

```matlab
function d=fn_trialCondition(label,dayLabels,taskLabels,stimulus,action,responseTypes)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_trialCondition`**, L1: `function d=fn_trialCondition(label,dayLabels,taskLabels,stimulus,action,responseTypes)` — FN_TRIALCONDITION One named behavioral condition for a selection preset. responseTypes: [] = any, 1 = rewarded, 2 = unrewarded probe.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/helper/fn_trialSelectionSettings.m`

**Role:** function. **Source:** [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m).

**Purpose / source contract:**

> FN_TRIALSELECTIONSETTINGS Shared options; each preset overrides these as needed.

**Inputs → outputs (MATLAB signature):**

```matlab
function cfg = fn_trialSelectionSettings()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L4
cfg.conditionDef=[];
% L6
cfg.requireCorrect = false;
% L7
cfg.excludeMiss = false;
% L8
cfg.useRTFilter = true;
% L9
cfg.minTrials = 10;
% L11
cfg.neuralField = 'dffChoice'; % Also dffStim or dffStimChoice (100 frames; stim 30, choice 36).
% L12
cfg.requireGoodTracking = true;
% L16
cfg.loadNeural = false;
% L17
cfg.sessionInfoFile = ''; % Large parsedTrial.mat, opened only if loadNeural=true.
% L18
cfg.selectSessionsByTracking = true;
% L19
cfg.phaseOrder = [];          % Default: selected dayLabels in order of appearance.
% L20
cfg.numSessions = Inf;        % Ranked prefix to retain; Inf retains all eligible.
% L21
cfg.animalID = '';                 % Animal supplies its full animal/area ID.
% L24
cfg.alignedEventFrame = 31;
% L27
cfg.alignedEventName = 'Choice';
% L29
cfg.alignedEventName = 'Stimulus';
% L31
cfg.alignedEventName = 'Reward';
% L33
cfg.alignedEventName = 'Event';
% L37
cfg.normalizationFcn = [];
% L40
cfg.runTrackedNeuronQC = true;
% L42
cfg.verbose = true;
% L43
cfg.saveFile = '';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_trialSelectionSettings`**, L1: `function cfg = fn_trialSelectionSettings()` — FN_TRIALSELECTIONSETTINGS Shared options; each preset overrides these as needed.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/trialCuration/testDffStimChoice.m`

**Role:** function. **Source:** [organizer/trialCuration/testDffStimChoice.m](trialCuration/testDffStimChoice.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testDffStimChoice
```

**Direct named dependencies:** [organizer/trialCuration/helper/fn_makeDffStimChoice.m](trialCuration/helper/fn_makeDffStimChoice.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testDffStimChoice`**, L1: `function tests=testDffStimChoice`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testExactFrameMapping`**, L7: `function testExactFrameMapping(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMissingFramesAndIdentity`**, L16: `function testMissingFramesAndIdentity(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/testEarlyLateBlockSelection.m`

**Role:** function. **Source:** [organizer/trialCuration/testEarlyLateBlockSelection.m](trialCuration/testEarlyLateBlockSelection.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testEarlyLateBlockSelection
```

**Direct named dependencies:** [organizer/trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m](trialCuration/config/fn_earlyLateBlockTrialSelectionConfig.m); [organizer/trialCuration/helper/fn_selectTrialsByCondition.m](trialCuration/helper/fn_selectTrialsByCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L29
verifyEqual(t,sum(B.E_T1),1); verifyEqual(t,sum(B.L_T1),0);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testEarlyLateBlockSelection`**, L1: `function tests=testEarlyLateBlockSelection`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testAcrossHistoryAndFilters`**, L8: `function testAcrossHistoryAndFilters(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMissingBlocksAndNoInt`**, L26: `function testMissingBlocksAndNoInt(t)`
  - Operations: L29 `verifyEqual(t,sum(B.E_T1),1); verifyEqual(t,sum(B.L_T1),0);`

- **`fixture`**, L35: `function T=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/testPrepareNeuralDataPlots.m`

**Role:** function. **Source:** [organizer/trialCuration/testPrepareNeuralDataPlots.m](trialCuration/testPrepareNeuralDataPlots.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testPrepareNeuralDataPlots
```

**Direct named dependencies:** [organizer/object_organzier/Animal.m](object_organzier/Animal.m); [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m); [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m); [organizer/trialCuration/helper/fn_trialSelectionSettings.m](trialCuration/helper/fn_trialSelectionSettings.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L102
cfg.saveFile=fullfile(folder.Folder,'selected.mat');
% L126
cfg.makePlots=true;
% L158
cfg.useRTFilter=false;
% L159
cfg.selectSessionsByTracking=false; cfg.runTrackedNeuronQC=false;
% L160
cfg.sessionCountMethod='fixed'; cfg.numSessions=Inf; cfg.minTrials=1;
% L161
cfg.animalID='fixture_AC'; cfg.alignedEventFrame=2;
% L162
cfg.conditionDef=[fn_trialCondition("left","T1L",[],1,1); ...
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L169
S.dffChoice={reshape(single(1:24),3,4,2)};
```

**File / serialization boundaries:**

- L26: `file=fullfile(folder.Folder,'neural.mat'); save(file,'sessionInfo');`
- L55: `file=fullfile(folder.Folder,'copied_neural.mat'); save(file,'sessionInfo');`
- L70: `file=fullfile(folder.Folder,'fixture_AC_parsedTrial.mat'); save(file,'sessionInfo');`
- L108: `saved=load(cfg.saveFile,'curated');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testPrepareNeuralDataPlots`**, L1: `function tests=testPrepareNeuralDataPlots`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDefaultDoesNotPlotEvenWithCfgEnabled`**, L9: `function testDefaultDoesNotPlotEvenWithCfgEnabled(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSaveHiddenAndObjectForwarding`**, L18: `function testSaveHiddenAndObjectForwarding(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDisplayOnly`**, L44: `function testDisplayOnly(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDataPathFileOverridesAnimalSource`**, L52: `function testDataPathFileOverridesAnimalSource(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDataPathFolderAndMissingOps`**, L67: `function testDataPathFolderAndMissingOps(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testInvalidDataPathDoesNotFallBack`**, L79: `function testInvalidDataPathDoesNotFallBack(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDisplayAndSave`**, L85: `function testDisplayAndSave(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTrialPlotsIndependentOfNeuralPlots`**, L95: `function testTrialPlotsIndependentOfNeuralPlots(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTrialSelectionWithNeuralLoad`**, L135: `function testTrialSelectionWithNeuralLoad(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`closeTrialFigures`**, L146: `function closeTrialFigures(figures)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`closeFigures`**, L151: `function closeFigures(figures)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L156: `function [c,S,T]=fixture()`
  - Operations: L169 `S.dffChoice={reshape(single(1:24),3,4,2)};`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/testTrackingSessionCount.m`

**Role:** function. **Source:** [organizer/trialCuration/testTrackingSessionCount.m](trialCuration/testTrackingSessionCount.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTrackingSessionCount
```

**Direct named dependencies:** [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m); [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/config/fn_expertTrialSelectionConfig.m](trialCuration/config/fn_expertTrialSelectionConfig.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/tracking/fn_selectTrackingSessionCount.m](trialCuration/tracking/fn_selectTrackingSessionCount.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.autoSessionSmoothWindow=3;
% L24
cfg.autoSessionSmoothWindow=1;
% L30
cfg.autoSessionSmoothWindow=1;
% L35
cfg.autoSessionRange=[0.3 0.5];
% L43
cfg.autoSessionSmoothWindow=3;
% L49
cfg.autoSessionSmoothWindow=5;
% L55
cfg.autoSessionSmoothWindow=4;
% L62
cfg.autoSessionRange=[0.45 1];
% L80
cfg.sessionCountMethod='manual';
% L81
cfg.manualSessionCounts=struct('zz153_AC',7,'zz153_PPC',2,'zz159_PPC',30);
% L82
cfg.animalID='zz153_AC';
% L85
cfg.animalID='zz153_PPC';
% L88
cfg.animalID='zz159_PPC';
% L91
cfg.animalID='unknown';
% L93
cfg.animalID='';
% L108
cfg.sessionCountMethod='manual'; cfg.manualSessionCounts.zzTest_AC=4;
% L126
cfg.selectSessionsByTracking=false;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L112
verifyEqual(t,sum(c.selectionQC.NSelected),4);
```

**File / serialization boundaries:**

- L106: `save(file,'trialInfo');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTrackingSessionCount`**, L1: `function tests=testTrackingSessionCount`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L5: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMovingAveragePrefersSustainedDropOverSpike`**, L12: `function testMovingAveragePrefersSustainedDropOverSpike(t)` — An isolated loss of 12 should lose to three consecutive losses of 8.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testRangeExcludesEarlyCliffAndMinimumTakesPriority`**, L28: `function testRangeExcludesEarlyCliffAndMinimumTakesPriority(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSmoothedPlateauStopsBeforeActualCliff`**, L41: `function testSmoothedPlateauStopsBeforeActualCliff(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testHalfWindowShiftAndLowerBounds`**, L47: `function testHalfWindowShiftAndLowerBounds(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testFlatSingleEmptyAndFullMinimum`**, L66: `function testFlatSingleEmptyAndFullMinimum(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualCountsByAnimalAndClamping`**, L78: `function testManualCountsByAnimalAndClamping(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDirectFileManualIdentityAndExplicitOverride`**, L97: `function testDirectFileManualIdentityAndExplicitOverride(t)`
  - Operations: L112 `verifyEqual(t,sum(c.selectionQC.NSelected),4);`

- **`testRejectCountSelectionWithTrackingDisabled`**, L124: `function testRejectCountSelectionWithTrackingDisabled(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_fixture`**, L130: `function [r,cfg]=fn_fixture(counts,minimum)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/testTrialCuration.m`

**Role:** function. **Source:** [organizer/trialCuration/testTrialCuration.m](trialCuration/testTrialCuration.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTrialCuration
```

**Direct named dependencies:** [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m); [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/config/fn_expertTrialSelectionConfig.m](trialCuration/config/fn_expertTrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/helper/fn_selectManualTrials.m](trialCuration/helper/fn_selectManualTrials.m); [organizer/trialCuration/helper/fn_trialCondition.m](trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L19
cfg.sessionInfoFile=fullfile(folder.Folder,'DOES_NOT_EXIST_parsedTrial.mat');
% L39
cfg.trackingMethod='error';
% L50
cfg.trackingMethod='lookahead'; cfg.matchRemaining=true;
% L51
cfg.lookaheadWeight=0.6; cfg.lookaheadSessions=2;
% L107
cfg.selectSessionsByTracking=false;
% L128
cfg.selectSessionsByTracking=false;
% L142
cfg.conditionDef=cfg.conditionDef([1 3]);
% L153
cfg.conditionDef=cfg.conditionDef(1:2);
% L157
cfg.selectSessionsByTracking=false;
% L158
cfg.RTRange=[0.35 0.65];
% L164
cfg.useRTFilter=false;
% L178
cfg.conditionDef=[];
% L185
cfg.conditionDef=cfg.conditionDef(1);
% L204
cfg.conditionDef=cfg.conditionDef(1:2);
% L223
cfg.trackingMethod=method{1};
% L224
cfg.sessionCountMethod='fixed'; cfg.numSessions=2;
% L243
cfg.selectSessionsByTracking=false;
% L244
cfg.sessionCountMethod='fixed'; cfg.numSessions=Inf;
% L245
cfg.conditionDef=cfg.conditionDef(1:2);
% L261
cfg.conditionDef=cfg.conditionDef(1:4);
% L304
cfg.sessionCountMethod='fixed'; cfg.trackingMethod='greedy';
% L305
cfg.minSessionsPerStage=1; cfg.matchRemaining=false;
% L306
cfg.phaseOrder=["T1L","T2L"];
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L29
verifyEqual(testCase,sum(c.selectionQC.NSelected),4);
% L34
verifyEqual(testCase,sum(c.selectionQC.NSelected),8);
% L82
verifyEqual(testCase,reshape(item.neuralRaw(1,1,:),[],1), ...
% L94
verifyEqual(testCase,sum(c.selectionQC.NSelected),0);
% L97
verifyEqual(testCase,sum(c.selectionQC.NSelected),0);
% L101
verifyEqual(testCase,sum(c.selectionQC.NSelected),0);
% L110
verifyEqual(testCase,sum(c.selectionQC.NSelected),10);
% L123
verifyEqual(testCase,sum(c.selectionQC.NSelected),12);
% L236
verifyEqual(testCase,reshape(n.byCondition.ManualTrials.neuralRaw(1,1,:),[],1), ...
% L251
verifyEqual(testCase,sum(c.selectionQC.NSelected),0);
```

**File / serialization boundaries:**

- L18: `save(trialFile,'trialInfo'); save(behFile,'sessionInfoBeh');`
- L74: `file=fullfile(folder.Folder,'neural.mat'); save(file,'sessionInfo');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTrialCuration`**, L1: `function tests=testTrialCuration`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L5: `function setupOnce(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMetadataFilesAndGreedyPrefix`**, L13: `function testMetadataFilesAndGreedyPrefix(testCase)`
  - Operations: L29 `verifyEqual(testCase,sum(c.selectionQC.NSelected),4);`; L34 `verifyEqual(testCase,sum(c.selectionQC.NSelected),8);`

- **`testErrorUsesEqualSessionMedian`**, L37: `function testErrorUsesEqualSessionMedian(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testLookaheadUsesConfigAndReleasesPhaseMatching`**, L48: `function testLookaheadUsesConfigAndReleasesPhaseMatching(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDeferredExtractionReorderedRows`**, L63: `function testDeferredExtractionReorderedRows(testCase)`
  - Operations: L82 `verifyEqual(testCase,reshape(item.neuralRaw(1,1,:),[],1), ...`

- **`testEmptyAndZeroSelections`**, L91: `function testEmptyAndZeroSelections(testCase)`
  - Operations: L94 `verifyEqual(testCase,sum(c.selectionQC.NSelected),0);`; L97 `verifyEqual(testCase,sum(c.selectionQC.NSelected),0);`; L101 `verifyEqual(testCase,sum(c.selectionQC.NSelected),0);`

- **`testTrackingDisabledAndIdentityCheck`**, L105: `function testTrackingDisabledAndIdentityCheck(testCase)`
  - Operations: L110 `verifyEqual(testCase,sum(c.selectionQC.NSelected),10);`

- **`testDuplicateConditionsCountOnceInCurve`**, L116: `function testDuplicateConditionsCountOnceInCurve(testCase)`
  - Operations: L123 `verifyEqual(testCase,sum(c.selectionQC.NSelected),12);`

- **`testSingleTrialAndAllMissingExtraction`**, L126: `function testSingleTrialAndAllMissingExtraction(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCustomConditions`**, L140: `function testCustomConditions(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCombinedConfigPeriodsTypesAndRT`**, L151: `function testCombinedConfigPeriodsTypesAndRT(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPartialConfigUsesCombinedDefinitions`**, L170: `function testPartialConfigUsesCombinedDefinitions(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSingleConditionLabel`**, L183: `function testSingleConditionLabel(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testConditionLabelCollisions`**, L202: `function testConditionLabelCollisions(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualTrialsTrackingAndExtraction`**, L212: `function testManualTrialsTrackingAndExtraction(testCase)`
  - Operations: L236 `verifyEqual(testCase,reshape(n.byCondition.ManualTrials.neuralRaw(1,1,:),[],1), ...`

- **`testManualGroupsAndInvalidIDs`**, L241: `function testManualGroupsAndInvalidIDs(testCase)`
  - Operations: L251 `verifyEqual(testCase,sum(c.selectionQC.NSelected),0);`

- **`testManualPoolGroupedByStimulusAction`**, L259: `function testManualPoolGroupedByStimulusAction(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testManualPoolRespectsDayAndTaskLabels`**, L288: `function testManualPoolRespectsDayAndTaskLabels(testCase)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L302: `function [T,S,cfg]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/testTrialSelectionPresets.m`

**Role:** function. **Source:** [organizer/trialCuration/testTrialSelectionPresets.m](trialCuration/testTrialSelectionPresets.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTrialSelectionPresets
```

**Direct named dependencies:** [organizer/trialCuration/config/fn_defaultTrialSelectionConfig.m](trialCuration/config/fn_defaultTrialSelectionConfig.m); [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](trialCuration/config/fn_earlyT1TrialSelectionConfig.m); [organizer/trialCuration/config/fn_earlyT2TrialSelectionConfig.m](trialCuration/config/fn_earlyT2TrialSelectionConfig.m); [organizer/trialCuration/config/fn_expertTrialSelectionConfig.m](trialCuration/config/fn_expertTrialSelectionConfig.m); [organizer/trialCuration/fn_prepareTrialData.m](trialCuration/fn_prepareTrialData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L84
cfg.makePlots=false; cfg.verbose=false; cfg.selectSessionsByTracking=false;
% L85
cfg.sessionCountMethod='fixed'; cfg.numSessions=Inf; % Test trial filters only.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTrialSelectionPresets`**, L1: `function tests=testTrialSelectionPresets`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L5: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTCAConditionsAndOrder`**, L12: `function testTCAConditionsAndOrder(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testExpertPreservesOriginalConditions`**, L26: `function testExpertPreservesOriginalConditions(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testEarlyT1RewardAndProbeSeparation`**, L36: `function testEarlyT1RewardAndProbeSeparation(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testEarlyT2IncludesBothTasks`**, L49: `function testEarlyT2IncludesBothTasks(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testProbeFieldRequiredOnlyForOutcomeFilters`**, L62: `function testProbeFieldRequiredOnlyForOutcomeFilters(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_checkProbes`**, L70: `function fn_checkProbes(t,c)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_select`**, L83: `function c=fn_select(T,S,cfg)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_fixture`**, L89: `function [T,S]=fn_fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `organizer/trialCuration/tracking/fn_chooseTrackedSessions.m`

**Role:** function. **Source:** [organizer/trialCuration/tracking/fn_chooseTrackedSessions.m](trialCuration/tracking/fn_chooseTrackedSessions.m).

**Purpose / source contract:**

> FN_CHOOSETRACKEDSESSIONS Keep a ranked prefix without reloading files or reranking.
> curated=fn_chooseTrackedSessions(curated,12);
> Omit nSessions to use cfg.sessionCountMethod ('fixed', 'auto', or 'manual').
> Inspect curated.tracking.curve first. Neural extraction follows separately.

**Inputs → outputs (MATLAB signature):**

```matlab
function curated = fn_chooseTrackedSessions(curated,nSessions)
```

**Direct named dependencies:** [organizer/trialCuration/tracking/fn_selectTrackingSessionCount.m](trialCuration/tracking/fn_selectTrackingSessionCount.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L37
for ax=reshape(axesList,1,[])
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_chooseTrackedSessions`**, L1: `function curated = fn_chooseTrackedSessions(curated,nSessions)` — FN_CHOOSETRACKEDSESSIONS Keep a ranked prefix without reloading files or reranking. curated=fn_chooseTrackedSessions(curated,12); Omit nSessions to use cfg.sessionCountMethod ('fixed', 'auto', or 'manual'). Inspect curated.tracking.curve first. Neural extraction follows separately.
  - Operations: L37 `for ax=reshape(axesList,1,[])`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/tracking/fn_rankTrialSessions.m`

**Role:** function. **Source:** [organizer/trialCuration/tracking/fn_rankTrialSessions.m](trialCuration/tracking/fn_rankTrialSessions.m).

**Purpose / source contract:**

> FN_RANKTRIALSESSIONS Check metadata and rank sessions represented by selected trials.
> No neural activity is loaded. sessionInfoRow in tracking indexes METADATA.
> Counts in the curve deduplicate trials shared by multiple conditions.

**Inputs → outputs (MATLAB signature):**

```matlab
function [selection,tracking] = fn_rankTrialSessions(selection,sessionInfoBeh,cfg,makePlot)
```

**Direct named dependencies:** [organizer/trialCuration/fn_evaluateTrialTrackingBalanced.m](trialCuration/fn_evaluateTrialTrackingBalanced.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L86
allTrials.dayLabel=reshape(phaseOrder(phaseID),[],1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_rankTrialSessions`**, L1: `function [selection,tracking] = fn_rankTrialSessions(selection,sessionInfoBeh,cfg,makePlot)` — FN_RANKTRIALSESSIONS Check metadata and rank sessions represented by selected trials. No neural activity is loaded. sessionInfoRow in tracking indexes METADATA. Counts in the curve deduplicate trials shared by multiple conditions.
  - Operations: L86 `allTrials.dayLabel=reshape(phaseOrder(phaseID),[],1);`

- **`fn_valueAt`**, L95: `function v=fn_valueAt(column,row)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/tracking/fn_selectTrackingSessionCount.m`

**Role:** function. **Source:** [organizer/trialCuration/tracking/fn_selectTrackingSessionCount.m](trialCuration/tracking/fn_selectTrackingSessionCount.m).

**Purpose / source contract:**

> FN_SELECTTRACKINGSESSIONCOUNT Resolve a fixed, automatic or per-animal cutoff.
> Auto smooths losses C(k)-C(k+1), locates their peak, then moves the cutoff
> earlier by floor(window/2). Both auto/manual preserve achievable quotas.

**Inputs → outputs (MATLAB signature):**

```matlab
function [n,decision]=fn_selectTrackingSessionCount(tracking,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L65
smoothed(eligible)=movmean(rawDrop(eligible),window,'Endpoints','shrink');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_selectTrackingSessionCount`**, L1: `function [n,decision]=fn_selectTrackingSessionCount(tracking,cfg)` — FN_SELECTTRACKINGSESSIONCOUNT Resolve a fixed, automatic or per-animal cutoff. Auto smooths losses C(k)-C(k+1), locates their peak, then moves the cutoff earlier by floor(window/2). Both auto/manual preserve achievable quotas.
  - Operations: L65 `smoothed(eligible)=movmean(rawDrop(eligible),window,'Endpoints','shrink');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/trialCuration/tracking/fn_trackedNeuronQC.m`

**Role:** function. **Source:** [organizer/trialCuration/tracking/fn_trackedNeuronQC.m](trialCuration/tracking/fn_trackedNeuronQC.m).

**Purpose / source contract:**

> FN_TRACKEDNEURONQC Descriptive neuron-availability QC across selected sessions.
> QC ONLY: no neuron filtering is applied.

**Inputs → outputs (MATLAB signature):**

```matlab
function qc = fn_trackedNeuronQC(sessionInfo,neuralSelection)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L48
NPresent(i)=sum(v==1);
% L49
NZero(i)=sum(v==0);
% L50
NNaN(i)=sum(isnan(v));
% L55
presentFraction=mean(present,1);
% L64
qc.nPresentAllSessions=sum(presentAllMask);
% L66
qc.nPresentAtLeast80Pct=sum(present80Mask);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_trackedNeuronQC`**, L1: `function qc = fn_trackedNeuronQC(sessionInfo,neuralSelection)` — FN_TRACKEDNEURONQC Descriptive neuron-availability QC across selected sessions. QC ONLY: no neuron filtering is applied.
  - Operations: L48 `NPresent(i)=sum(v==1);`; L49 `NZero(i)=sum(v==0);`; L50 `NNaN(i)=sum(isnan(v));`

- **`fn_getIshere`**, L74: `function v=fn_getIshere(T,row)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_getNum`**, L78: `function x=fn_getNum(T,name,row,defaultVal)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_getText`**, L84: `function x=fn_getText(T,name,row,defaultVal)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `organizer/tuning_param/tuningParamMesoExpTone.m`

**Role:** MATLAB script. **Source:** [organizer/tuning_param/tuningParamMesoExpTone.m](tuning_param/tuningParamMesoExpTone.m).

**Purpose / source contract:**

> -------------- Label of Sounds in the Protocol ---------------------
> ONLY toneLabel and toneindex matters here in this function
> Toneindex sort the tones according to whatever way you want
> E.g here, the 9th tone is placed at position 1 in the new matrix
>     and the 4th tone is placed at position 2, etc.
> ToneLabel is the label that is displayed on graphs.
> Tone does not matter, here I use the tones to create the labels
>     of toneLabel of a cell array of strings

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/tuning_param/tuningParamMesoPT_15rep.m`

**Role:** MATLAB script. **Source:** [organizer/tuning_param/tuningParamMesoPT_15rep.m](tuning_param/tuningParamMesoPT_15rep.m).

**Purpose / source contract:**

> -------------- Label of Sounds in the Protocol ---------------------
> ONLY toneLabel and toneindex matters here in this function
> Toneindex sort the tones according to whatever way you want
> E.g here, the 9th tone is placed at position 1 in the new matrix
>     and the 4th tone is placed at position 2, etc.
> ToneLabel is the label that is displayed on graphs.
> Tone does not matter, here I use the tones to create the labels
>     of toneLabel of a cell array of strings

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/tuning_param/tuningParamMesoPT.m`

**Role:** MATLAB script. **Source:** [organizer/tuning_param/tuningParamMesoPT.m](tuning_param/tuningParamMesoPT.m).

**Purpose / source contract:**

> -------------- Label of Sounds in the Protocol ---------------------
> ONLY toneLabel and toneindex matters here in this function
> Toneindex sort the tones according to whatever way you want
> E.g here, the 9th tone is placed at position 1 in the new matrix
>     and the 4th tone is placed at position 2, etc.
> ToneLabel is the label that is displayed on graphs.
> Tone does not matter, here I use the tones to create the labels
>     of toneLabel of a cell array of strings

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `organizer/tuning_param/tuningParamSbxPT.m`

**Role:** MATLAB script. **Source:** [organizer/tuning_param/tuningParamSbxPT.m](tuning_param/tuningParamSbxPT.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

## Rebuild acceptance checklist

1. Freeze input MAT/HDF5 metadata and representative trial arrays; preserve original IDs.
2. Port dependency contracts before numerical consumers. Resolve the unresolved-name table in the original MATLAB environment.
3. Compare inclusion masks, exact trial order, session ranking, tracked-neuron masks and event indices before comparing final curves.
4. Compare reduced responses and deterministic fits with identical splits; then compare stochastic summaries over seeds.
5. Reproduce NaN/empty/singleton behavior, ddof, reshape order and covariance assumptions.
6. Verify plot labels against saved numeric fields and error-bar replication units.
7. Run the relevant MATLAB tests listed above to generate reference expectations; translate assertions to pytest. Documentation generation did not run scientific analyses.

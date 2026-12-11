# Analysis: workflows, mathematical contracts, and Python rebuild reference

Source snapshot reviewed: 2026-12-10. This is a migration specification and source inventory, not a claim that every historical script executes unchanged. Active source statements take precedence over old comments. Links are relative to this folder so they remain useful in a cloned checkout.

## How to use this guide

Start with the workflow matching the scientific question. Use its configuration constructor as the default specification, its preparation functions as the data contract, and its tests as parity fixtures. The per-file ledger includes every non-archive MATLAB/Python/C source and every detected function declaration, including local helpers. The separate ziyiFunction checklist includes direct and transitive candidate dependencies, source links and numerical anchors. See the [organizer guide](../organizer/PYTHON_REBUILD_REFERENCE.md), [preprocess guide](../preprocess/PYTHON_REBUILD_REFERENCE.md), and [behavior guide](../behavior/PYTHON_REBUILD_REFERENCE.md) for upstream inputs.

## Shared data and mathematical conventions

- `activity{condition,animal}` is **neuron × time × real trial**. Trial counts can differ. Rows must represent the same tracked neurons across conditions within one animal; neurons from different animals are not simultaneous observations.
- The condition table has one row per activity cell row. Supply `conditionName`, `task`, `action`, and other factors explicitly. Names are display identifiers, not a reliable parser for experimental design.
- `trialInfoNeural` rows must correspond one-for-one with the third array dimension. Keep `sourceTrialRow`, session identity and original trial indices through filtering and concatenation.
- `dffChoice` and `dffStim` ordinarily place the event at MATLAB frame 31, at 15 Hz: t(j) = (j−31)/15 seconds. MATLAB frames 28:30 are the three strictly pre-choice samples. Python indices are 27:30 for that inclusive MATLAB range.
- `dffStimChoice` is discontinuous: source stimulus frames 2:33, followed by choice frames 28:95. Stimulus is composite frame 30; choice is composite frame 36. Never give this composite one continuous physical-time axis. In a crop 21:50 the events are at frames 10 and 16.
- Trial mean: μ(n,t,c) = ΣᵣX(n,t,r,c)/R_c. Pooled-neuron populations concatenate neuron rows; they do not concatenate unrelated animals' trial rows into a simultaneously recorded population.
- RMS normalization: X′_n = X_n / sqrt(mean(X_n²)). Z-score: X′_n = (X_n−μ_n)/σ_n. The pooling set and NaN policy matter. In CV, learn transforms on training data; descriptive embeddings may intentionally use all supplied points.
- SEM is not interchangeable across trials, neurons, CV repeats and animals. A fixed-axis pooled projection has Var(mean projection) = Σ_a s²_a/R_a under independent animals/trials. CV-repeat SEM measures split variability, not biological replication.
- MATLAB column-major reshaping must be explicit in NumPy (`order='F'` where reproducing MATLAB linear order). For learning × action × task = 4×2×2, the learning dimension varies fastest. Do not infer this order from an arbitrary list of 16 condition names.

## Working pipelines

### 1. Create animals and prepare curated activity

1. Obtain tracked fluorescence files from preprocessing. Run `step0_createAnimals/fn_step0_organizeData.m`, or its Python counterpart, on session trace folders to consolidate trace/session data. These are alternative implementations; verify their saved schema before substituting one for the other.
2. Edit animal IDs and paths in `step0_createAnimals/createAnimals.m`; instantiate/load `Animal` objects using their parameter scripts.
3. Choose a trial-selection preset, edit `conditionDef`, then call `Animal.fn_prepareTrialData`. This selects trials and sessions using lightweight metadata.
4. Inspect tracking/RT/count QC. Change the ranked-session cutoff if needed, then call `Animal.fn_prepareNeuralData` to load fluorescence. See organizer for manual pools and tracking rules.
5. Build `intAct`/`tempAct` in a fixed condition order, applying `tracking.selectedNeuronMask` consistently. Build matching condition labels and, where required, metadata cells. `step1_prepareNeuralData` contains the AC/PPC examples.

**Checkpoint:** save the curated structures, selected neuron IDs, condition definitions and alignment, not just an anonymous tensor. Every workflow below assumes this checkpoint or explicitly constructs it.

### 2. Task/action decoding accuracy

1. Prepare choice-aligned real trials and a `conditionName/action/task` table.
2. Get `[cfg,plotCfg]=fn_taskActionDecodingConfig()`; set animal labels and desired frame windows.
3. Run `fn_analyzeTaskActionDecoding(activity,conditions,cfg,plotCfg)`. It reduces each trial to one response per neuron, balances L/R counts **within each task** when task decoding is enabled, and calls `ziyiFunction/analysis/fn_runDecoder.m`.
4. Save the returned result. `fn_plotTaskActionDecoding` replots its saved accuracy tables without raw fluorescence.

Default choice frames are 28:30; task windows are 16:20, 28:30, 31:37 and 16:37. Single-neuron fits are regularized LDA; population fits are linear SVM. With trainFraction=.8, the helper uses five stratified folds and five repeats. Neuron ranking is computed inside training data using inner folds; curves remove the top 0%, 5%, …, 95% by default. Do not rank on all trials before CV.

Balanced accuracy = (recall_class1 + recall_class2)/2. Linear SVM minimizes a regularized hinge-loss objective; its readout score is wᵀx+b. LDA uses within-class variance/covariance to scale the class-mean difference. The SVM hyperplane normal is a decoding direction, not the separating hyperplane itself. Weight vectors must be compared in the same neuron coordinate system and scaling.

**Outputs:** per-comparison/animal fits, neuron accuracies/weights, population neuron-removal curves, source-trial maps, balancing counts and exclusion audit. Comparisons across saved periods live outside this repo in the user's figure scripts and are not inventoried here.

### 3. Task/action geometry and projections

1. Prepare tracked `activity` and explicit factor columns; use `example_neuralGeometry.m` as the driver.
2. Construct `fn_neuralGeometryConfig`; select method, normalization, covariance, variables and time windows.
3. Call `fn_analyzeNeuralGeometry`. Default LDA runs `fn_crossvalidateNeuralGeometry`; descriptive/full-data fitting uses `fn_fitNeuralGeometry`.
4. Each CV fold partitions **whole trials** within animal and condition, fits scaling/axes on training data, then evaluates held-out activity. Optional single-neuron diagnostics use `fn_decodeNeuralGeometry` with nested training-only ranking.
5. Use `fn_addNeuralGeometryTrialSEM` / `fn_neuralGeometryTrialSEM` for explicit trial uncertainty. Replot with `fn_plotNeuralGeometry` from the saved result.

For each factor, condition-balanced level means form a centered contrast matrix D. LDA seeks directions maximizing between-level signal relative to regularized within-level covariance; binary first direction is proportional to (Σ_w+λI)⁻¹(μ₂−μ₁). The implemented residual-axis iteration must be retained for higher axes: replacing it with a single off-the-shelf LDA fit need not reproduce all axes. `meanSquared` uses signal-energy directions; `regression` fits a joint effect-coded design before extracting factor-specific directions. Bases for different factors are fitted separately, so their angles are not forced to 90°.

Projected mean is P_k,t,c = w_kᵀμ_t,c. Within-animal covariance may be full or diagonal; cross-animal covariance is unobserved and assumed zero. Trial projection SEM sums independent animal contributions s²_a/R_a before taking a square root. Fold/repeat aggregation has its own rules in `fn_neuralGeometryTrialSEM`; repeated CV uses the same trials, so repetitions must not be treated as new trials.

**Unique task/action variance:** regress each axis's condition means on the full factor design, then remove one factor's columns. E_f = (SSE_reduced−SSE_full)/N_conditions, clipped at zero for numerical roundoff and set NaN when the factor is not identifiable. This attributes the unique additive contribution conditional on the other factors. It is not a full interaction decomposition or proof of causal coding. Denominators distinguish projected-axis variance from total population variance. For window summaries, population total includes within-condition trial variability and condition/time-mean variability within that window.

With `separationSummary='choiceTask'`, the three bars are action in [−.15,0] s, task in [−.15,0] s and task in [0,.5] s. Bounds are inclusive, so t=0 is shared. This differs from decoding's strictly pre-choice 28:30 window. Preserve that distinction.

### 4. Unsupervised task/action embedding

1. Curate activity, then configure `fn_neuralEmbeddingConfig` and condition labels.
2. `fn_analyzeNeuralEmbedding` forms condition × time trial-mean population vectors, filters invalid neurons/animals, applies configured normalization and fits **one** unsupervised `run_umap` embedding.
3. `fn_plotNeuralEmbedding` colors that same saved embedding by learning/time, task or action; color labels are not supervision. Use the configured 2D/3D dimensions and display time windows rather than refitting separate label-specific UMAPs.

UMAP approximately preserves local neighborhoods through fuzzy-neighborhood cross-entropy optimization. Its coordinates, distances and axes are not explained variance and are not unique across fits. Correlation/cosine metrics require nonconstant/nonzero population vectors. Python acceptance should compare input vectors, neighbor structure and qualitative separation, not demand bitwise coordinate equality across UMAP implementations.

### 5. Task/stimulus geometry

1. Run `example_prepareNeuralDataTaskStim` for stimulus-aligned cells, keeping all animal columns and matching metadata.
2. Configure `fn_taskStimGeometryConfig`; supply the binary comparison columns required by its comparison names. Empty comparison labels exclude a condition from that axis fit only.
3. `fn_analyzeTaskStimGeometry` reduces trial responses and fits regularized binary LDA axes. `fn_projectTaskStimTrials` assembles pooled projection samples and provenance.
4. `fn_plotTaskStimGeometry` shows comparison triplets and pairwise score views using task/stimulus palette identities.

The default projection sampler covers every valid trial of every included animal; animals with fewer trials repeat shuffled cycles. A fixed nPseudoTrials uses sampling with replacement. Such pooled pseudo-trials do not become independent simultaneous biological observations. Full-data LDA projections here are descriptive; do not label them held-out decoding accuracy. Reward timing requires supplied metadata and the configured response reduction rules.

### 6. Choice axes across learning

1. Use full chronological trialInfo and `fn_learningChoiceAxesConfig`.
2. `fn_learningTrialWindows` locates first T2E and first Int **before filtering**. Chunk width is (Int row−T2E row)/nT2Bins; centers advance one chunk. The default two-chunk window overlaps neighbors and is clipped at each period boundary.
3. Include T1 trials from the last preceding T1L day in the first T2 window. Continue Int windows with the same trial-order scale.
4. `fn_prepareLearningChoiceData` applies ordinary trial filters and performs one common session/tracking selection across the timeline. It keeps source-row identity so removed trials do not compress the learning clock.
5. `fn_analyzeLearningChoiceAxes` fits per-animal T1 and T2 choice decoders in each window through `fn_fitLearningChoiceDecoder`. Use LDA or linear SVM, with fixed neuron coordinates and training-only scaling.
6. Replot `fn_plotLearningChoiceAxes`; distinguish group SEM over animals from repeat variability within an animal.

Choice response is the mean of offsets −3:−1 relative to the alignment's actual choice event. Signed cosine = w₁ᵀw₂/(||w₁||||w₂||); oriented angle = arccos(cosine), while an unsigned axis angle uses |cosine|. Preserve the implementation's sign convention (L→R) and raw-coordinate weight conversion before interpreting learning-related rotations. Overlapping windows are correlated, not independent bins.

### 7. Choice bias, ITI and pre-choice activity

1. Call `fn_addChoiceBias` on the full behavior table **before** neural/session selection. Bias is left-stimulus accuracy minus right-stimulus accuracy in same-task, same-session centered 40-trial windows, with minimum stimulus counts and undefined boundary values.
2. Select interleaved trials including both actual choices and errors; load `dffChoice`.
3. `fn_analyzeChoiceBiasGeometry` averages ITI frames 1:15 and the three frames preceding choice frame 31, fitting held-out per-animal/task choice LDA projections.
4. `fn_plotChoiceBiasGeometry` overlays trials with |bias|>.4 and |bias|<.2 and plots block-level relationships between bias and L/R separation.

This bias is an accuracy asymmetry, not P(L)−P(R). Projection separation compares action-conditioned means; the regression and pooling unit must follow saved block/animal identifiers. The shared finite neuron set spans both neural windows. Trial overlays and descriptive slopes do not supply independent-animal inference by themselves.

### 8. Early trial progression and stimulus/reward alignment

**Trial progression:** `fn_trialProgressionConfig` → optional `fn_groupTrialProgression` (restore source chronology and reject overlapping trial identities) → `fn_analyzeTrialProgression` → `fn_binStimulusProgression` → `fn_plotTrialProgression`. Conditions may remain separate or be grouped by outcome/phase-outcome. First-N occurrence sequences are aligned by ordinal occurrence within each condition/animal, not by simultaneous trial time. Neuron selection uses configured variance or progression-trend scoring and a top fraction; these are descriptive same-data selections, not held-out discovery. Plot SEM can be across neurons. Equal-count stimulus bins use all available trials, separate from the first-N progression display.

**Stimulus/reward alignment:** `fn_stimRewardAlignmentConfig` → `fn_analyzeStimRewardAlignment(activity,conditions,cfg,plotCfg,trialInfo)` → `fn_plotStimRewardAlignment`. Use dffStim; stimulus response averages onset offsets +1:+3. The default reward response is choice-threshold offsets +3:+4, mapped into stimulus coordinates from trial metadata. This is a reward-period **proxy**, not measured reward delivery. Keep rewarded trials, preserve chronology and bin each stimulus separately (default 50 trials). Compute population-pattern Pearson correlation across neurons between mean stimulus and reward responses within each animal/stimulus/bin; do not reinterpret it as trial-to-trial correlation.

### 9. Early-learning and general learning-progression embeddings

**Early learning:** `fn_earlyLearningEmbeddingConfig` → `fn_prepareEarlyLearningEmbedding` (reuses stimulus/reward response definitions and filtering) → `fn_analyzeEarlyLearningEmbedding` (shared UMAP and centered SVD/PCA) → `fn_plotEarlyLearningEmbedding`. A point is stimulus × response period × learning window, not an individual trial. Defaults: 30 bins, overlap 1/3, minimum two paired finite responses, and response-level z-scoring without a second UMAP normalization.

**General learning progression:** `fn_learningProgressionEmbeddingConfig` → `fn_prepareLearningProgressionEmbedding` (select periods/types/outcomes, sort provenance, group by stimulus/action/task, reduce event responses, bin) → `fn_analyzeLearningProgressionEmbedding` → `fn_plotLearningProgressionEmbedding`. Missing phase cells are allowed, but a missing required progression group or insufficient valid bins can exclude an animal. Set runUMAP=false for PCA only. This pipeline's normalization pools selected reduced responses; it is not automatically identical to normalizing the full time series before reduction.

### 10. Tensor component analysis (TCA)

1. Curate the desired learning × action × task combinations and retain a stable neuron map. `TCA/trialSelection` has the older per-animal preparation; `TCA_truncateStimChoice/example_prepareNeuralDataTCA_PPC` builds the composite-alignment workflow.
2. Apply one per-neuron RMS scale pooled across all selected phases/types/time/trials when requested. Average over actual trials, then concatenate animals along neurons; retain nNeuron for animal reconstruction.
3. Reshape condition dimensions explicitly. Use `fn_reorderOutDffMatByToneIdentity` when stimulus identities differ between animals; `fn_combineOutDffMatAnimals` consolidates saved per-animal matrices.
4. `fn_runTCA_nonneg` fits Tensor Toolbox `cp_apr` at ranks 1,3,…,15 with maxiters=400. It does **not** center the data despite a nearby comment, and does not make signed input nonnegative. Validate finite, nonnegative input first. Its neuron exclusion mask is not a general missing-entry solver.
5. `fn_tcaModelSelection` evaluates repeat/rank diagnostics. `fn_plotTCAComponents` and `plotTCA_components` plot independently selected PPC/AC models with component lists matched by position; group plots normalize factors and average selected components.
6. Use `fn_extractBestTCByAnimal`, `fn_plotTCOutDffMatTopNeurons`, `fn_plotTCNeuralSelectivityProfile`, `fn_plotTCAFactorsByTemporalPeak`, and `fn_plotTCRewardOutcome` for component membership, top cells, selectivity, peak ordering and reward-outcome displays.

Model X̂ = Σᵣ λᵣ uᵣ^(neuron) ⊗ uᵣ^(time) ⊗ uᵣ^(learning) ⊗ uᵣ^(action) ⊗ uᵣ^(task). CP/APR optimizes a nonnegative Poisson/KL objective. The reported VEpct is **100[1−Σ(X−X̂)²/ΣX²]**, an uncentered reconstruction-energy score, not centered statistical R². CP components are not orthogonal, so individual component energy fractions need not add to the model fit. L1 factor normalization moves scale into λ; normalized component mass is not explained variance. Stimulus/choice trace segments have separate clocks, and action/task preference sorting in group plots changes labels to preferred/unpreferred.

### 11. Legacy and exploratory analyses outside archive directories

These remain in scope because they are not under archive-named directories. Treat them as alternative specifications, not steps to run after every modern analysis.

- `taskActionGeometry/legacy`: prepare fixed T1L/T1R/T2L/T2R cells → split whole trials/sessions → balanced means/marginals → SVD bases or trajectory analysis. Principal angles come from singular values of UᵀV. Crossvalidated distances multiply independent-split mean differences in a training-derived noise metric; negative estimates are meaningful and retained. PCA is display only.
- `oldAnalysis/clustering`: construct neuron × feature activity → remove invalid rows → optional dimensionality reduction → hierarchical/spectral clustering and silhouette/eigengap selection → map labels back to original neurons. Preserve row masks and distance definitions.
- `oldAnalysis/analyzeRespByPeriodPCA`: stage/trial table preparation, normalization, PCA weights and projection are separate older stages; if absent from this snapshot they have no inventory entry.
- `oldAnalysis/analyzeTuning`: stimulus/time regrouping and smoothed tuning responses; smoothing is part of this older analysis and must not be assumed present in all TCA plots.
- `oldAnalysis/GLM`, `oldAnalysis/decoding`, and `oldAnalysis/visualization`: workspace-dependent exploratory scripts plus plotting helpers. Inspect section inputs; some comments and assumptions predate modern metadata tables.
- `taskSpecific/fn_findTaskSelectiveNeuron`: task selectivity and d′ metrics, with optional per-trial moving-average detrending. Keep selection masks and response-window definitions.
- `trackingEval/evaluate_ani_tracking`: inspect neuron/session survival and spatial offset metrics; it is QC, not a new biological estimator.

## Porting order and mathematical dependencies

1. NumPy/pandas data contracts, provenance and alignment; MAT/HDF5 import/export via SciPy/h5py.
2. ziyiFunction array/NaN/indexing helpers and the explicit decoder dependency chain listed below.
3. Deterministic reductions, regularized covariance/linear algebra, grouping and sampling plans.
4. CV decoders and geometric projections with fixed folds and neuron identities.
5. TCA objective parity and UMAP neighborhood parity; these require more than renaming a library call.
6. Matplotlib renderers, palette/marker conventions, output tables, and translated regression tests.

Do not reimplement MATLAB graphics internals or bundled third-party exporters literally. Preserve scientific outputs and provide a reproducible Python figure recipe. Any Python package mentioned here is a candidate implementation route, not a verified drop-in replacement or a pinned dependency recommendation.


## Source inventory and coverage

This catalogue covers 139 non-archive source files. Any directory whose name contains `archive` (case-insensitive, including `archive_oldAnalysis` and `trialSelection_archive`) is excluded. `oldAnalysis`, `legacy`, and `_old` files outside archive directories remain listed and are labelled by their paths. Tests and scripts are included to expose fixtures and execution dependencies; they are not all analysis entry points.

The per-file ledger is derived from source declarations, leading contracts and selected executable statements. Mathematical family explanations above are reviewed descriptions; statement excerpts below are evidence, not complete algorithms. Named dependency edges are static candidates, not proof of runtime resolution. MATLAB can shadow functions on the path or dispatch methods dynamically.

| File | Role | Declared functions/methods |
|---|---|---:|
| [analysis/choiceBiasGeometry/example_choiceBiasGeometry.m](choiceBiasGeometry/example_choiceBiasGeometry.m) | MATLAB script | 0 |
| [analysis/choiceBiasGeometry/fn_addChoiceBias.m](choiceBiasGeometry/fn_addChoiceBias.m) | function | 2 |
| [analysis/choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m](choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m) | function | 4 |
| [analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m](choiceBiasGeometry/fn_choiceBiasGeometryConfig.m) | function | 1 |
| [analysis/choiceBiasGeometry/fn_plotChoiceBiasGeometry.m](choiceBiasGeometry/fn_plotChoiceBiasGeometry.m) | function | 3 |
| [analysis/choiceBiasGeometry/tests/testChoiceBiasGeometry.m](choiceBiasGeometry/tests/testChoiceBiasGeometry.m) | function | 6 |
| [analysis/earlyLearningEmbedding/example_earlyLearningEmbedding.m](earlyLearningEmbedding/example_earlyLearningEmbedding.m) | MATLAB script | 0 |
| [analysis/earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m) | function | 1 |
| [analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m](earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m) | function | 1 |
| [analysis/earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m) | function | 2 |
| [analysis/earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m) | function | 1 |
| [analysis/earlyLearningEmbedding/tests/testEarlyLearningEmbedding.m](earlyLearningEmbedding/tests/testEarlyLearningEmbedding.m) | function | 8 |
| [analysis/earlyLearningProgression/example_stimRewardAlignment.m](earlyLearningProgression/example_stimRewardAlignment.m) | MATLAB script | 0 |
| [analysis/earlyLearningProgression/example_trialProgression.m](earlyLearningProgression/example_trialProgression.m) | MATLAB script | 0 |
| [analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m](earlyLearningProgression/fn_analyzeStimRewardAlignment.m) | function | 7 |
| [analysis/earlyLearningProgression/fn_analyzeTrialProgression.m](earlyLearningProgression/fn_analyzeTrialProgression.m) | function | 4 |
| [analysis/earlyLearningProgression/fn_binStimulusProgression.m](earlyLearningProgression/fn_binStimulusProgression.m) | function | 1 |
| [analysis/earlyLearningProgression/fn_groupTrialProgression.m](earlyLearningProgression/fn_groupTrialProgression.m) | function | 1 |
| [analysis/earlyLearningProgression/fn_plotStimRewardAlignment.m](earlyLearningProgression/fn_plotStimRewardAlignment.m) | function | 3 |
| [analysis/earlyLearningProgression/fn_plotTrialProgression.m](earlyLearningProgression/fn_plotTrialProgression.m) | function | 7 |
| [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m) | function | 1 |
| [analysis/earlyLearningProgression/fn_trialProgressionConfig.m](earlyLearningProgression/fn_trialProgressionConfig.m) | function | 1 |
| [analysis/earlyLearningProgression/tests/testStimRewardAlignment.m](earlyLearningProgression/tests/testStimRewardAlignment.m) | function | 12 |
| [analysis/earlyLearningProgression/tests/testTrialProgression.m](earlyLearningProgression/tests/testTrialProgression.m) | function | 19 |
| [analysis/learningChoiceAxes/example_learningChoiceAxes.m](learningChoiceAxes/example_learningChoiceAxes.m) | MATLAB script | 0 |
| [analysis/learningChoiceAxes/fn_analyzeLearningChoiceAxes.m](learningChoiceAxes/fn_analyzeLearningChoiceAxes.m) | function | 3 |
| [analysis/learningChoiceAxes/fn_fitLearningChoiceDecoder.m](learningChoiceAxes/fn_fitLearningChoiceDecoder.m) | function | 1 |
| [analysis/learningChoiceAxes/fn_learningChoiceAxesConfig.m](learningChoiceAxes/fn_learningChoiceAxesConfig.m) | function | 1 |
| [analysis/learningChoiceAxes/fn_learningTrialWindows.m](learningChoiceAxes/fn_learningTrialWindows.m) | function | 1 |
| [analysis/learningChoiceAxes/fn_plotLearningChoiceAxes.m](learningChoiceAxes/fn_plotLearningChoiceAxes.m) | function | 5 |
| [analysis/learningChoiceAxes/fn_prepareLearningChoiceData.m](learningChoiceAxes/fn_prepareLearningChoiceData.m) | function | 1 |
| [analysis/learningChoiceAxes/tests/testLearningChoiceAxes.m](learningChoiceAxes/tests/testLearningChoiceAxes.m) | function | 11 |
| [analysis/learningProgressionEmbedding/example_learningProgressionEmbedding.m](learningProgressionEmbedding/example_learningProgressionEmbedding.m) | MATLAB script | 0 |
| [analysis/learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m) | function | 1 |
| [analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m](learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m) | function | 1 |
| [analysis/learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m) | function | 2 |
| [analysis/learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m) | function | 2 |
| [analysis/learningProgressionEmbedding/tests/testLearningProgressionEmbedding.m](learningProgressionEmbedding/tests/testLearningProgressionEmbedding.m) | function | 9 |
| [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m](oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m) | function | 1 |
| [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m](oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m) | function | 1 |
| [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m](oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m) | function | 3 |
| [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_splitTableTrials.m](oldAnalysis/analyzeRespByPeriodPCA/fn_splitTableTrials.m) | function | 1 |
| [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m](oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m) | function | 1 |
| [analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m](oldAnalysis/analyzeStimResponse/analyzeStimOnly.m) | MATLAB script | 4 |
| [analysis/oldAnalysis/analyzeTuning/fn_getTuningAni.m](oldAnalysis/analyzeTuning/fn_getTuningAni.m) | function | 1 |
| [analysis/oldAnalysis/clustering/fn_hierarchicalClustering.m](oldAnalysis/clustering/fn_hierarchicalClustering.m) | function | 1 |
| [analysis/oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m](oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m) | function | 1 |
| [analysis/oldAnalysis/clustering/fn_runClustering.m](oldAnalysis/clustering/fn_runClustering.m) | function | 1 |
| [analysis/oldAnalysis/clustering/fn_spectralClustering.m](oldAnalysis/clustering/fn_spectralClustering.m) | function | 1 |
| [analysis/oldAnalysis/clustering/multiDay_dimReduction.m](oldAnalysis/clustering/multiDay_dimReduction.m) | MATLAB script | 4 |
| [analysis/oldAnalysis/decoding/fn_runPLSDA.m](oldAnalysis/decoding/fn_runPLSDA.m) | MATLAB script | 0 |
| [analysis/oldAnalysis/decoding/runDecoder.m](oldAnalysis/decoding/runDecoder.m) | function | 1 |
| [analysis/oldAnalysis/fn_plotPSTH.m](oldAnalysis/fn_plotPSTH.m) | function | 1 |
| [analysis/oldAnalysis/fn_plotPSTHmean.m](oldAnalysis/fn_plotPSTHmean.m) | function | 1 |
| [analysis/oldAnalysis/GLM/analyzeRegressorWeights.m](oldAnalysis/GLM/analyzeRegressorWeights.m) | MATLAB script | 0 |
| [analysis/oldAnalysis/GLM/fn_buildGLM.m](oldAnalysis/GLM/fn_buildGLM.m) | MATLAB script | 0 |
| [analysis/oldAnalysis/helper/fn_analyzeTaskTransition.m](oldAnalysis/helper/fn_analyzeTaskTransition.m) | function | 5 |
| [analysis/oldAnalysis/helper/fn_loadBehNeuroData.m](oldAnalysis/helper/fn_loadBehNeuroData.m) | function | 1 |
| [analysis/oldAnalysis/helper/fn_loadData.m](oldAnalysis/helper/fn_loadData.m) | function | 1 |
| [analysis/oldAnalysis/helper/fn_mapLabels.m](oldAnalysis/helper/fn_mapLabels.m) | function | 1 |
| [analysis/oldAnalysis/visualization/fn_plotNeuronByPeriod.m](oldAnalysis/visualization/fn_plotNeuronByPeriod.m) | function | 8 |
| [analysis/oldAnalysis/visualization/fn_plotNeuronOnePeriod.m](oldAnalysis/visualization/fn_plotNeuronOnePeriod.m) | function | 6 |
| [analysis/oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m](oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m) | function | 8 |
| [analysis/oldAnalysis/visualization/functions/fn_plotCluster.m](oldAnalysis/visualization/functions/fn_plotCluster.m) | function | 1 |
| [analysis/oldAnalysis/visualization/functions/fn_plotPCA.m](oldAnalysis/visualization/functions/fn_plotPCA.m) | function | 3 |
| [analysis/oldAnalysis/visualization/functions/plotPSTH.m](oldAnalysis/visualization/functions/plotPSTH.m) | function | 1 |
| [analysis/oldAnalysis/visualization/run_plotByDay.m](oldAnalysis/visualization/run_plotByDay.m) | MATLAB script | 1 |
| [analysis/step0_createAnimals/createAnimals.m](step0_createAnimals/createAnimals.m) | MATLAB script | 0 |
| [analysis/step0_createAnimals/fn_step0_organizeData.m](step0_createAnimals/fn_step0_organizeData.m) | function | 1 |
| [analysis/step0_createAnimals/fn_step0_organizeData.py](step0_createAnimals/fn_step0_organizeData.py) | Python module | 17 |
| [analysis/step1_prepareNeuralData/example_prepareNeuralDataAC.m](step1_prepareNeuralData/example_prepareNeuralDataAC.m) | MATLAB script | 0 |
| [analysis/step1_prepareNeuralData/example_prepareNeuralDataPPC.m](step1_prepareNeuralData/example_prepareNeuralDataPPC.m) | MATLAB script | 0 |
| [analysis/step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m](step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m) | function | 8 |
| [analysis/taskActionDecoding/example_taskActionDecoding.m](taskActionDecoding/example_taskActionDecoding.m) | MATLAB script | 0 |
| [analysis/taskActionDecoding/fn_analyzeTaskActionDecoding.m](taskActionDecoding/fn_analyzeTaskActionDecoding.m) | function | 4 |
| [analysis/taskActionDecoding/fn_plotTaskActionDecoding.m](taskActionDecoding/fn_plotTaskActionDecoding.m) | function | 4 |
| [analysis/taskActionDecoding/fn_taskActionDecodingConfig.m](taskActionDecoding/fn_taskActionDecodingConfig.m) | function | 1 |
| [analysis/taskActionDecoding/tests/testTaskActionDecoding.m](taskActionDecoding/tests/testTaskActionDecoding.m) | function | 9 |
| [analysis/taskActionGeometry/custom_code_LDA.m](taskActionGeometry/custom_code_LDA.m) | MATLAB script | 0 |
| [analysis/taskActionGeometry/example_neuralGeometry.m](taskActionGeometry/example_neuralGeometry.m) | MATLAB script | 0 |
| [analysis/taskActionGeometry/fn_addNeuralGeometryTrialSEM.m](taskActionGeometry/fn_addNeuralGeometryTrialSEM.m) | function | 1 |
| [analysis/taskActionGeometry/fn_analyzeNeuralGeometry.m](taskActionGeometry/fn_analyzeNeuralGeometry.m) | function | 2 |
| [analysis/taskActionGeometry/fn_crossvalidateNeuralGeometry.m](taskActionGeometry/fn_crossvalidateNeuralGeometry.m) | function | 3 |
| [analysis/taskActionGeometry/fn_decodeNeuralGeometry.m](taskActionGeometry/fn_decodeNeuralGeometry.m) | function | 3 |
| [analysis/taskActionGeometry/fn_fitNeuralGeometry.m](taskActionGeometry/fn_fitNeuralGeometry.m) | function | 8 |
| [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m) | function | 1 |
| [analysis/taskActionGeometry/fn_neuralGeometryTrialSEM.m](taskActionGeometry/fn_neuralGeometryTrialSEM.m) | function | 1 |
| [analysis/taskActionGeometry/fn_plotNeuralGeometry.m](taskActionGeometry/fn_plotNeuralGeometry.m) | function | 5 |
| [analysis/taskActionGeometry/legacy/example_expertTaskActionGeometry.m](taskActionGeometry/legacy/example_expertTaskActionGeometry.m) | MATLAB script | 0 |
| [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m](taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m) | function | 2 |
| [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m](taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_prepareTaskActionCells.m](taskActionGeometry/legacy/fn_prepareTaskActionCells.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_prepareTaskActionData.m](taskActionGeometry/legacy/fn_prepareTaskActionData.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionBasis.m](taskActionGeometry/legacy/fn_taskActionBasis.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionMarginals.m](taskActionGeometry/legacy/fn_taskActionMarginals.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionMeans.m](taskActionGeometry/legacy/fn_taskActionMeans.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionNoiseMetric.m](taskActionGeometry/legacy/fn_taskActionNoiseMetric.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionOverlap.m](taskActionGeometry/legacy/fn_taskActionOverlap.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionPopulationMeans.m](taskActionGeometry/legacy/fn_taskActionPopulationMeans.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/fn_taskActionSplit.m](taskActionGeometry/legacy/fn_taskActionSplit.m) | function | 1 |
| [analysis/taskActionGeometry/legacy/tests/testTaskActionGeometry.m](taskActionGeometry/legacy/tests/testTaskActionGeometry.m) | function | 20 |
| [analysis/taskActionGeometry/tests/testCrossvalidatedGeometry.m](taskActionGeometry/tests/testCrossvalidatedGeometry.m) | function | 14 |
| [analysis/taskActionGeometry/tests/testNeuralGeometry.m](taskActionGeometry/tests/testNeuralGeometry.m) | function | 17 |
| [analysis/taskActionGeometry/tests/testTrialProjectionSEM.m](taskActionGeometry/tests/testTrialProjectionSEM.m) | function | 4 |
| [analysis/taskActionGeometryEmbedding/example_neuralEmbedding.m](taskActionGeometryEmbedding/example_neuralEmbedding.m) | MATLAB script | 0 |
| [analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m](taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m) | function | 4 |
| [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m) | function | 1 |
| [analysis/taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m](taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m) | function | 8 |
| [analysis/taskActionGeometryEmbedding/tests/testNeuralEmbedding.m](taskActionGeometryEmbedding/tests/testNeuralEmbedding.m) | function | 7 |
| [analysis/taskActionGeometryEmbedding/tests/testNeuralEmbeddingPlots.m](taskActionGeometryEmbedding/tests/testNeuralEmbeddingPlots.m) | function | 9 |
| [analysis/taskSpecific/fn_findTaskSelectiveNeuron.m](taskSpecific/fn_findTaskSelectiveNeuron.m) | function | 4 |
| [analysis/taskStimGeometry/example_prepareNeuralDataTaskStim.m](taskStimGeometry/example_prepareNeuralDataTaskStim.m) | MATLAB script | 0 |
| [analysis/taskStimGeometry/example_taskStimGeometry.m](taskStimGeometry/example_taskStimGeometry.m) | MATLAB script | 0 |
| [analysis/taskStimGeometry/fn_analyzeTaskStimGeometry.m](taskStimGeometry/fn_analyzeTaskStimGeometry.m) | function | 3 |
| [analysis/taskStimGeometry/fn_plotTaskStimGeometry.m](taskStimGeometry/fn_plotTaskStimGeometry.m) | function | 3 |
| [analysis/taskStimGeometry/fn_projectTaskStimTrials.m](taskStimGeometry/fn_projectTaskStimTrials.m) | function | 1 |
| [analysis/taskStimGeometry/fn_taskStimGeometryConfig.m](taskStimGeometry/fn_taskStimGeometryConfig.m) | function | 1 |
| [analysis/taskStimGeometry/tests/testTaskStimGeometry.m](taskStimGeometry/tests/testTaskStimGeometry.m) | function | 10 |
| [analysis/TCA_truncateStimChoice/example_prepareNeuralDataTCA_PPC.m](TCA_truncateStimChoice/example_prepareNeuralDataTCA_PPC.m) | MATLAB script | 0 |
| [analysis/TCA_truncateStimChoice/fn_plotTCAComponents.m](TCA_truncateStimChoice/fn_plotTCAComponents.m) | function | 9 |
| [analysis/TCA_truncateStimChoice/plotTCA_components.m](TCA_truncateStimChoice/plotTCA_components.m) | MATLAB script | 0 |
| [analysis/TCA_truncateStimChoice/tests/testPlotTCAComponents.m](TCA_truncateStimChoice/tests/testPlotTCAComponents.m) | function | 5 |
| [analysis/TCA/fn_combineOutDffMatAnimals.m](TCA/fn_combineOutDffMatAnimals.m) | function | 3 |
| [analysis/TCA/fn_extractBestTCByAnimal.m](TCA/fn_extractBestTCByAnimal.m) | function | 1 |
| [analysis/TCA/fn_plotTCAFactorsByTemporalPeak.m](TCA/fn_plotTCAFactorsByTemporalPeak.m) | function | 1 |
| [analysis/TCA/fn_plotTCNeuralSelectivityProfile.m](TCA/fn_plotTCNeuralSelectivityProfile.m) | function | 6 |
| [analysis/TCA/fn_plotTCOutDffMatTopNeurons.m](TCA/fn_plotTCOutDffMatTopNeurons.m) | function | 8 |
| [analysis/TCA/fn_plotTCRewardOutcome.m](TCA/fn_plotTCRewardOutcome.m) | function | 4 |
| [analysis/TCA/fn_reorderOutDffMatByToneIdentity.m](TCA/fn_reorderOutDffMatByToneIdentity.m) | function | 2 |
| [analysis/TCA/fn_tcaModelSelection.m](TCA/fn_tcaModelSelection.m) | function | 10 |
| [analysis/TCA/makeExampleNeuronFigureThesisPermission.m](TCA/makeExampleNeuronFigureThesisPermission.m) | MATLAB script | 1 |
| [analysis/TCA/TCA_master_2026.m](TCA/TCA_master_2026.m) | MATLAB script | 11 |
| [analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m](TCA/TCA_optimization/fn_runTCA_nonneg.m) | function | 3 |
| [analysis/TCA/TCA_optimization/fn_runTCA_RT_match.m](TCA/TCA_optimization/fn_runTCA_RT_match.m) | MATLAB script | 0 |
| [analysis/TCA/trialSelection/fn_selectTrialTCA_perAni.m](TCA/trialSelection/fn_selectTrialTCA_perAni.m) | function | 1 |
| [analysis/TCA/trialSelection/TCA_trialSelection_param.m](TCA/trialSelection/TCA_trialSelection_param.m) | MATLAB script | 0 |
| [analysis/TCA/trialSelection/TCA_trialSelection.m](TCA/trialSelection/TCA_trialSelection.m) | MATLAB script | 0 |
| [analysis/trackingEval/evaluate_ani_tracking.m](trackingEval/evaluate_ani_tracking.m) | MATLAB script | 1 |

## ziyiFunction translation checklist

Direct = referenced from a source file in this folder. Transitive = reached through another indexed source file, including helpers elsewhere in analyzeMeso. Examples/tests/legacy scripts also contribute dependencies; the shortest chain identifies why each helper is listed. This is a conservative static inventory, not a claim that every function runs in every configuration. Plotting helpers usually need behavioral replacement, not literal translation.

| ziyiFunction source | Reachability | Shortest dependency chain | Translation role |
|---|---|---|---|
| [ziyiFunction/analysis/fn_runDecoder.m](../../ziyiFunction/analysis/fn_runDecoder.m) | Direct | `runDecoder` → `fn_runDecoder` | Numerical/statistical or file-format implementation |
| [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) | Direct | `analyzeStimOnly` → `fn_cell2mat` | Data structure, indexing or I/O parity |
| [ziyiFunction/cell/fn_cell2matFillNan.m](../../ziyiFunction/cell/fn_cell2matFillNan.m) | Direct | `example_learningChoiceAxes` → `fn_cell2matFillNan` | Data structure, indexing or I/O parity |
| [ziyiFunction/fig2pdf/append_pdfs.m](../../ziyiFunction/fig2pdf/append_pdfs.m) | Transitive | `fn_plotCluster` → `fn_figureSizePDF` → `append_pdfs` | Visualization/export equivalent |
| [ziyiFunction/fig2pdf/ghostscript.m](../../ziyiFunction/fig2pdf/ghostscript.m) | Transitive | `fn_plotCluster` → `fn_figureSizePDF` → `append_pdfs` → `ghostscript` | Visualization/export equivalent |
| [ziyiFunction/fig2pdf/hyperlink.m](../../ziyiFunction/fig2pdf/hyperlink.m) | Transitive | `fn_plotCluster` → `fn_figureSizePDF` → `append_pdfs` → `ghostscript` → `hyperlink` | Visualization/export equivalent |
| [ziyiFunction/fig2pdf/user_string.m](../../ziyiFunction/fig2pdf/user_string.m) | Transitive | `fn_plotCluster` → `fn_figureSizePDF` → `append_pdfs` → `ghostscript` → `user_string` | Visualization/export equivalent |
| [ziyiFunction/figure/fn_figureSizePDF.m](../../ziyiFunction/figure/fn_figureSizePDF.m) | Direct | `fn_plotCluster` → `fn_figureSizePDF` | Visualization/export equivalent |
| [ziyiFunction/figure/fn_textOnImg.m](../../ziyiFunction/figure/fn_textOnImg.m) | Direct | `fn_plotCluster` → `fn_textOnImg` | Visualization/export equivalent |
| [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m) | Direct | `fn_plotCluster` → `fn_textOnPlot` | Visualization/export equivalent |
| [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) | Direct | `multiDay_dimReduction` → `subplot_tight` | Visualization/export equivalent |
| [ziyiFunction/math/fn_matchScale.m](../../ziyiFunction/math/fn_matchScale.m) | Direct | `analyzeStimOnly` → `fn_matchScale` | Numerical/statistical or file-format implementation |
| [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m) | Direct | `fn_analyzeTaskTransition` → `fn_nansem` | Numerical/statistical or file-format implementation |
| [ziyiFunction/math/fn_nansemedian.m](../../ziyiFunction/math/fn_nansemedian.m) | Transitive | `fn_plotPSTHmean` → `fn_plotMeanErrorbar` → `fn_nansemedian` | Numerical/statistical or file-format implementation |
| [ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m](../../ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m) | Direct | `fn_loadData` → `readNPY` | Numerical/statistical or file-format implementation |
| [ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m](../../ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m) | Transitive | `fn_loadData` → `readNPY` → `readNPYheader` | Numerical/statistical or file-format implementation |
| [ziyiFunction/plot/color/fn_colorAlpha.m](../../ziyiFunction/plot/color/fn_colorAlpha.m) | Transitive | `fn_pcaNeuronEvo` → `matlabColors` → `fn_colorAlpha` | Visualization/export equivalent |
| [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) | Direct | `fn_pcaNeuronEvo` → `matlabColors` | Visualization/export equivalent |
| [ziyiFunction/plot/histogram/fn_plotHistLine.m](../../ziyiFunction/plot/histogram/fn_plotHistLine.m) | Direct | `analyzeStimOnly` → `fn_plotHistLine` | Visualization/export equivalent |
| [ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m) | Transitive | `fn_plotPSTHmean` → `fn_plotMeanErrorbar` → `fn_plotFillErrorbar` | Visualization/export equivalent |
| [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m) | Direct | `fn_plotPSTHmean` → `fn_plotMeanErrorbar` | Visualization/export equivalent |
| [ziyiFunction/struct/fn_structfun.m](../../ziyiFunction/struct/fn_structfun.m) | Direct | `run_plotByDay` → `fn_structfun` | Data structure, indexing or I/O parity |

### ziyiFunction contracts and numerical details

### `../ziyiFunction/analysis/fn_runDecoder.m`

**Role:** function. **Source:** [ziyiFunction/analysis/fn_runDecoder.m](../../ziyiFunction/analysis/fn_runDecoder.m).

**Purpose / source contract:**

> FN_RUNDECODER Single-neuron LDA and within-animal linear SVM decoding.
> Inputs are real trials x matched neurons for two classes (data1 = positive).
> Legacy call fn_runDecoder(X1,X2,.8) now uses repeated stratified 5-fold CV.
> Options: Repeats (5), Seed (1), InnerFolds (3), TopFractions (.05:.05:1),
> BoxConstraint (1), Ridge (1e-6), Shuffle (false), Verbose (false).
> RemoveTopFractions ([]): when supplied, evaluate all neurons then remove
> these fractions of the best inner-CV-ranked neurons (values in [0,1)).
> cellAcc(:,1:2) = train/test BALANCED accuracy; popAcc uses all-neuron SVM.
> Every class retains ALL trials, even if the class counts differ.

**Inputs → outputs (MATLAB signature):**

```matlab
function decoder=fn_runDecoder(data1,data2,percTrain,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `fitcsvm`: scikit-learn linear SVC (match scaling and weights).

**Configuration statements (source values, not Python defaults):**

```matlab
% L17
addParameter(ip,'Repeats',5); addParameter(ip,'Seed',1); addParameter(ip,'InnerFolds',3);
% L18
addParameter(ip,'TopFractions',.05:.05:1); addParameter(ip,'BoxConstraint',1);
% L19
addParameter(ip,'RemoveTopFractions',[]);
% L20
addParameter(ip,'Ridge',1e-6); addParameter(ip,'Shuffle',false); addParameter(ip,'Verbose',false);
```

**Analysis / mathematics:**

- SVM fit: linear decision score wᵀx + b when a linear kernel is selected; reproduce kernel, C, class weights and training-only standardization.
- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L28
o.RemoveTopFractions=unique([0 reshape(o.RemoveTopFractions,1,[])]);
% L39
o.TopFractions=unique([reshape(o.TopFractions,1,[]) 1]);
% L63
cellCorrect(:,s,:,:)=reshape(z.cellCorrect,n,1,2,2);
% L64
popCorrect(:,s,:,:)=reshape(z.popCorrect,Q,1,2,2);
% L70
shCell(:,s,:,:)=reshape(z.cellCorrect,n,1,2,2);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_runDecoder`**, L1: `function decoder=fn_runDecoder(data1,data2,percTrain,varargin)` — FN_RUNDECODER Single-neuron LDA and within-animal linear SVM decoding. Inputs are real trials x matched neurons for two classes (data1 = positive). Legacy call fn_runDecoder(X1,X2,.8) now uses repeated stratified 5-fold CV. Options: Repeats (5), Seed (1), InnerFolds (3), TopFractions (.05:.05:1),
  - Operations: L28 `o.RemoveTopFractions=unique([0 reshape(o.RemoveTopFractions,1,[])]);`; L39 `o.TopFractions=unique([reshape(o.TopFractions,1,[]) 1]);`; L63 `cellCorrect(:,s,:,:)=reshape(z.cellCorrect,n,1,2,2);`

- **`runFold`**, L107: `function z=runFold(train,test,o,stream)`
  - Operations: L119 `correct(:,cls)=correct(:,cls)+sum(double(score>0)+.5*double(score==0),1)';`; L122 `rankAccuracy=mean(correct./[size(train{1},1) size(train{2},1)],2);`; L130 `z.cellCorrect(:,split,cls)=sum(double(score>0)+.5*double(score==0),1)';`

- **`subsetPlan`**, L166: `function [counts,fractions,removed,allIndex]=subsetPlan(n,o)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`lda`**, L176: `function [w,mid]=lda(A,ridge)`
  - Operations: L177 `mu1=mean(A{1},1)'; mu2=mean(A{2},1)';`; L178 `variance=(var(A{1},0,1)'+var(A{2},0,1)')/2;`; L179 `base=max(mean(variance),eps); w=(mu1-mu2)./(variance+ridge*base);`

- **`partition`**, L182: `function ids=partition(N,K,stream)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`shuffleClasses`**, L185: `function B=shuffleClasses(A,stream)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`aggregate`**, L189: `function [accuracy,se,byRepeat,bySplit]=aggregate(correct,counts,F,R)`
  - Operations: L193 `bySplit(:,:,split)=bySplit(:,:,split)+.5*correct(:,:,split,cls)./reshape(counts(:,split,cls),1,[]);`; L197 `.5*sum(correct(:,ids,split,cls),2)/sum(counts(ids,split,cls));`; L201 `accuracy=reshape(mean(byRepeat,2),P,2);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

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

### `../ziyiFunction/fig2pdf/append_pdfs.m`

**Role:** function. **Source:** [ziyiFunction/fig2pdf/append_pdfs.m](../../ziyiFunction/fig2pdf/append_pdfs.m).

**Purpose / source contract:**

> APPEND_PDFS Appends/concatenates multiple PDF files
> 
> Usage example:
>   append_pdfs(outputFilename, inputFilename1, inputFilename2, ...)
>   append_pdfs(outputFilename, inputFilenames_list{:})
>   append_pdfs(outputFilename, inputFilenames_cell_or_string_array)
>   append_pdfs output.pdf input1.pdf input2.pdf
> 
> This function appends multiple PDF files to an existing PDF file, or
> concatenates them into a PDF file if the output file doesn't yet exist.
> 
> This function requires that you have ghostscript installed on your
> system. Ghostscript can be downloaded from: http://www.ghostscript.com
> 
> Inputs:
>    output - output file name (including the .pdf extension).
>             If it exists it is appended to; if not, it is created.
>    input1 - input file name(s) (including the .pdf extension).

**Inputs → outputs (MATLAB signature):**

```matlab
function append_pdfs(varargin)
```

**Direct named dependencies:** [ziyiFunction/fig2pdf/ghostscript.m](../../ziyiFunction/fig2pdf/ghostscript.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L77: `fid = fopen(output,'w');`
- L142: `fh = fopen(cmdfile, 'w');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`append_pdfs`**, L1: `function append_pdfs(varargin)` — APPEND_PDFS Appends/concatenates multiple PDF files Usage example:   append_pdfs(outputFilename, inputFilename1, inputFilename2, ...)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`prepareCmdFile`**, L141: `function prepareCmdFile(cmdfile, output, varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalizePath`**, L149: `function pathStr = normalizePath(pathStr)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`str2char`**, L163: `function value = str2char(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/fig2pdf/ghostscript.m`

**Role:** function. **Source:** [ziyiFunction/fig2pdf/ghostscript.m](../../ziyiFunction/fig2pdf/ghostscript.m).

**Purpose / source contract:**

> GHOSTSCRIPT  Calls a local GhostScript executable with the input command
> 
> Example:
>   [status result] = ghostscript(cmd)
> 
> Attempts to locate a ghostscript executable, finally asking the user to
> specify the directory ghostcript was installed into. The resulting path
> is stored for future reference.
> 
> Once found, the executable is called with the input command string.
> 
> This function requires a Ghostscript installation on your system.
> You can download Ghostscript from http://ghostscript.com (Windows/Linux)
> or http://pages.uoregon.edu/koch (MacOS).
> 
> IN:
>   cmd - Command string to be passed into ghostscript.
> 

**Inputs → outputs (MATLAB signature):**

```matlab
function varargout = ghostscript(cmd)
```

**Direct named dependencies:** [ziyiFunction/fig2pdf/hyperlink.m](../../ziyiFunction/fig2pdf/hyperlink.m); [ziyiFunction/fig2pdf/user_string.m](../../ziyiFunction/fig2pdf/user_string.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`ghostscript`**, L1: `function varargout = ghostscript(cmd)` — GHOSTSCRIPT  Calls a local GhostScript executable with the input command Example:   [status result] = ghostscript(cmd)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`gs_path`**, L79: `function path_ = gs_path` — Return a valid path Start with the currently set path
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`check_store_gs_path`**, L169: `function good = check_store_gs_path(path_)` — Check the path is valid
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`check_gs_path`**, L184: `function good = check_gs_path(path_)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`gs_command`**, L196: `function cmd = gs_command(path_)` — Initialize any required system calls before calling ghostscript TODO: in Unix/Mac, find a way to automatically determine whether to use "export" (bash) or "setenv" (csh/tcsh)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/fig2pdf/hyperlink.m`

**Role:** function. **Source:** [ziyiFunction/fig2pdf/hyperlink.m](../../ziyiFunction/fig2pdf/hyperlink.m).

**Purpose / source contract:**

> HYPERLINK  create a string that is displayable as hyperlink in Matlab console
> 
> Usage examples:
>   fprintf('Search on %s\n', hyperlink('http://google.com','Google'));
>   fprintf(hyperlink('http://google.com','Google','Search on Google\n'));
> 
> HYPERLINK converts the specified URL and text label into a string that is
> displayed as a hyperlink in the Matlab console (Command Window).
> In a deployed (compiled)  program, the URL and text label (if different
> from the URL) are displayed in a non-hyperlinked plain-text manner.
> If the optional 3rd input argument (msg) is specified, then all instances of
> the specified label within msg will be handled as above (hyperlinked etc.)
> 
> IN:
>   url   - (mandatory) URL of webpage or Matlab command (e.g., 'matlab:which(...')
>   label - (optional)  text label of the hyperlink. Default: url
>   msg   - (optional)  string in which all label instances should be hyperlinked
> 

**Inputs → outputs (MATLAB signature):**

```matlab
function str = hyperlink(url, label, msg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`hyperlink`**, L1: `function str = hyperlink(url, label, msg)` — HYPERLINK  create a string that is displayable as hyperlink in Matlab console Usage examples:   fprintf('Search on %s\n', hyperlink('http://google.com','Google'));
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/fig2pdf/user_string.m`

**Role:** function. **Source:** [ziyiFunction/fig2pdf/user_string.m](../../ziyiFunction/fig2pdf/user_string.m).

**Purpose / source contract:**

> USER_STRING  Get/set a user specific string
> 
> Examples:
>   string  = user_string(string_name)
>   isSaved = user_string(string_name, new_string)
>   [value, file_name] = user_string(...)
> 
> Function to get and set a string in a system or user specific file. This
> enables, for example, system specific paths to binaries to be saved.
> 
> The specified string will be saved in a file named <string_name>.txt,
> either in a subfolder named .ignore under this file's folder, or in the
> user's prefdir folder (in case this file's folder is non-writable).
> 
> IN:
>   string_name - String containing the name of the string required, which
>                 sets the filename storing the string: <string_name>.txt
>   new_string  - The new string to be saved in the <string_name>.txt file

**Inputs → outputs (MATLAB signature):**

```matlab
function [string, file_name] = user_string(string_name, string)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L73: `fid = fopen(file_name, 'wt');`
- L79: `fid = fopen(file_name, 'wt');`
- L98: `fid = fopen(file_name, 'rt');`
- L102: `fid = fopen(file_name, 'rt');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`user_string`**, L1: `function [string, file_name] = user_string(string_name, string)` — USER_STRING  Get/set a user specific string Examples:   string  = user_string(string_name)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/figure/fn_figureSizePDF.m`

**Role:** function. **Source:** [ziyiFunction/figure/fn_figureSizePDF.m](../../ziyiFunction/figure/fn_figureSizePDF.m).

**Purpose / source contract:**

> Step 1: Maximize the figure to fill the screen (excluding the taskbar)
> Get the screen size and account for the taskbar

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_figureSizePDF(figureHandle,pdfPath, pdfAppendName)
```

**Direct named dependencies:** [ziyiFunction/fig2pdf/append_pdfs.m](../../ziyiFunction/fig2pdf/append_pdfs.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_figureSizePDF`**, L1: `function fn_figureSizePDF(figureHandle,pdfPath, pdfAppendName)` — Step 1: Maximize the figure to fill the screen (excluding the taskbar) Get the screen size and account for the taskbar
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/figure/fn_textOnImg.m`

**Role:** function. **Source:** [ziyiFunction/figure/fn_textOnImg.m](../../ziyiFunction/figure/fn_textOnImg.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_textOnImg(plotHandle, textStr, myFontSize)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_textOnImg`**, L1: `function fn_textOnImg(plotHandle, textStr, myFontSize)`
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

### `../ziyiFunction/math/fn_matchScale.m`

**Role:** function. **Source:** [ziyiFunction/math/fn_matchScale.m](../../ziyiFunction/math/fn_matchScale.m).

**Purpose / source contract:**

> Match array B to the scale (std) and mean of A.
> Steps: mean-subtract B, scale to std(A), then add mean(A).
> NaNs are ignored when computing statistics.
> 
> Inputs:  A, B  (numeric arrays; any shape)
> Outputs: Bmatched (same size as B), params (struct of used stats)

**Inputs → outputs (MATLAB signature):**

```matlab
function [Bmatched] = fn_matchScale(A, B)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L9
muA = mean(A(:), 'omitnan');
% L10
sdA = std( A(:), 0, 'omitnan');
% L12
muB = mean(B(:), 'omitnan');
% L13
sdB = std( B(:), 0, 'omitnan');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_matchScale`**, L1: `function [Bmatched] = fn_matchScale(A, B)` — Match array B to the scale (std) and mean of A. Steps: mean-subtract B, scale to std(A), then add mean(A). NaNs are ignored when computing statistics.
  - Operations: L9 `muA = mean(A(:), 'omitnan');`; L10 `sdA = std( A(:), 0, 'omitnan');`; L12 `muB = mean(B(:), 'omitnan');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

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

### `../ziyiFunction/math/fn_nansemedian.m`

**Role:** function. **Source:** [ziyiFunction/math/fn_nansemedian.m](../../ziyiFunction/math/fn_nansemedian.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function s = fn_nansemedian(mat,dim)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L23
s = sqrt( nansum((mat-m).^2,dim) / (n*(n-1)) );
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_nansemedian`**, L1: `function s = fn_nansemedian(mat,dim)`
  - Operations: L23 `s = sqrt( nansum((mat-m).^2,dim) / (n*(n-1)) );`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m`

**Role:** function. **Source:** [ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m](../../ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m).

**Purpose / source contract:**

> Function to read NPY files into matlab.
> *** Only reads a subset of all possible NPY files, specifically N-D arrays of certain data types.
> See https://github.com/kwikteam/npy-matlab/blob/master/tests/npy.ipynb for
> more.
> 

**Inputs → outputs (MATLAB signature):**

```matlab
function data = readNPY(filename)
```

**Direct named dependencies:** [ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m](../../ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L26
data = reshape(data, shape(end:-1:1));
% L27
data = permute(data, [length(shape):-1:1]);
% L29
data = reshape(data, shape);
```

**File / serialization boundaries:**

- L13: `fid = fopen(filename, 'r', 'l');`
- L15: `fid = fopen(filename, 'r', 'b');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`readNPY`**, L3: `function data = readNPY(filename)` — Function to read NPY files into matlab. *** Only reads a subset of all possible NPY files, specifically N-D arrays of certain data types. See https://github.com/kwikteam/npy-matlab/blob/master/tests/npy.ipynb for more.
  - Operations: L26 `data = reshape(data, shape(end:-1:1));`; L27 `data = permute(data, [length(shape):-1:1]);`; L29 `data = reshape(data, shape);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `../ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m`

**Role:** function. **Source:** [ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m](../../ziyiFunction/npy-matlab-master/npy-matlab/readNPYheader.m).

**Purpose / source contract:**

> function [arrayShape, dataType, fortranOrder, littleEndian, ...
>       totalHeaderLength, npyVersion] = readNPYheader(filename)
> 
> parse the header of a .npy file and return all the info contained
> therein.
> 
> Based on spec at http://docs.scipy.org/doc/numpy-dev/neps/npy-format.html

**Inputs → outputs (MATLAB signature):**

```matlab
function [arrayShape, dataType, fortranOrder, littleEndian, totalHeaderLength, npyVersion] = readNPYheader(filename)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L12: `fid = fopen(filename);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`readNPYheader`**, L3: `function [arrayShape, dataType, fortranOrder, littleEndian, totalHeaderLength, npyVersion] = readNPYheader(filename)` — function [arrayShape, dataType, fortranOrder, littleEndian, ...       totalHeaderLength, npyVersion] = readNPYheader(filename) parse the header of a .npy file and return all the info contained
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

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

### `../ziyiFunction/plot/histogram/fn_plotHistLine.m`

**Role:** function. **Source:** [ziyiFunction/plot/histogram/fn_plotHistLine.m](../../ziyiFunction/plot/histogram/fn_plotHistLine.m).

**Purpose / source contract:**

> fn_plotHistLine(X, varargin)
> histCountArgIn: argument to histcounts, e.g. {edges, 'Normalization',
>   'probability'} or {nbins, 'Normalization','pdf'}
> plotArgIn: argument to plot, e.g. {'-','Color',[0 0 0]}

**Inputs → outputs (MATLAB signature):**

```matlab
function h = fn_plotHistLine(X, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L7
p.KeepUnmatched = true;
% L8
p.addParameter('plotArgIn', {})
% L9
p.addParameter('histCountArgIn', {})
% L10
p.addParameter('axes', [])
% L11
p.addParameter('yaxisNormalize', [])
% L12
p.addParameter('xaxislog', false)
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotHistLine`**, L1: `function h = fn_plotHistLine(X, varargin)` — fn_plotHistLine(X, varargin) histCountArgIn: argument to histcounts, e.g. {edges, 'Normalization',   'probability'} or {nbins, 'Normalization','pdf'} plotArgIn: argument to plot, e.g. {'-','Color',[0 0 0]}
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `../ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m`

**Role:** function. **Source:** [ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m).

**Purpose / source contract:**

> f = fn_plotFillErrorbar(xdata,yMean, ySEM,color,varargin)

**Inputs → outputs (MATLAB signature):**

```matlab
function f = fn_plotFillErrorbar(xdata,yMean, ySEM,color,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotFillErrorbar`**, L1: `function f = fn_plotFillErrorbar(xdata,yMean, ySEM,color,varargin)` — f = fn_plotFillErrorbar(xdata,yMean, ySEM,color,varargin)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m`

**Role:** function. **Source:** [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m).

**Purpose / source contract:**

> [f_line, f_errobar]= fn_plotMeanErrorBar(xdata,ydata,fillColor,plotArg, plotFill)
> xdata: size(1,x)
> ydata: size(samples,y)
> plotArg: e.g. {'Color',[0.8 0.8 0.8], }
> plotFill: e.g. {'faceAlpha',0.1,'LineStyle','none'}

**Inputs → outputs (MATLAB signature):**

```matlab
function [f_line, f_errobar] = fn_plotMeanErrorbar(xdata,ydata,plotColor,fillColor, plotArg,plotFill,medianFlag)
```

**Direct named dependencies:** [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m); [ziyiFunction/math/fn_nansemedian.m](../../ziyiFunction/math/fn_nansemedian.m); [ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotFillErrorbar.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L12
yMean = nanmean(ydata,1);
% L13
nData = sum(~isnan(ydata),1);
% L17
nData = sum(~isnan(ydata),1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotMeanErrorbar`**, L1: `function [f_line, f_errobar] = fn_plotMeanErrorbar(xdata,ydata,plotColor,fillColor, plotArg,plotFill,medianFlag)` — [f_line, f_errobar]= fn_plotMeanErrorBar(xdata,ydata,fillColor,plotArg, plotFill) xdata: size(1,x) ydata: size(samples,y) plotArg: e.g. {'Color',[0.8 0.8 0.8], }
  - Operations: L12 `yMean = nanmean(ydata,1);`; L13 `nData = sum(~isnan(ydata),1);`; L17 `nData = sum(~isnan(ydata),1);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `../ziyiFunction/struct/fn_structfun.m`

**Role:** function. **Source:** [ziyiFunction/struct/fn_structfun.m](../../ziyiFunction/struct/fn_structfun.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function newS = fn_structfun(func,S,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
p.KeepUnmatched = true;
% L4
p.addParameter('opsArgIn', {})
% L6
p.addParameter('fieldCell', fields(S))
% L8
p.addParameter('fieldCell', fields(S{1}))
% L10
p.addParameter('verbose', true)
% L11
p.addParameter('funcName', 'FUNCTION')
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_structfun`**, L1: `function newS = fn_structfun(func,S,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

## Unresolved custom dependencies

The following `fn_*` calls are not resolved to non-archive source files in either checkout. They may be missing, provided by another toolbox/repository, or dynamically bound. Do not implement them from the name alone. Validate with MATLAB `which NAME -all` in the original environment.

| Name | Referenced by |
|---|---|
| `fn_batchPrepareNeuralData` | [analysis/step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m](step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m) |
| `fn_findNeuronEvo` | [analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m](oldAnalysis/analyzeStimResponse/analyzeStimOnly.m) |
| `fn_findNeuronEvoCorr` | [analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m](oldAnalysis/analyzeStimResponse/analyzeStimOnly.m) |
| `fn_getAccBias` | [analysis/oldAnalysis/visualization/functions/plotPSTH.m](oldAnalysis/visualization/functions/plotPSTH.m); [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m); [organizer/object_organzier/fn_encodeTrainingLabels.m](../organizer/object_organzier/fn_encodeTrainingLabels.m) |
| `fn_getAccBiasSmooth` | [analysis/TCA/TCA_master_2026.m](TCA/TCA_master_2026.m); [analysis/trackingEval/evaluate_ani_tracking.m](trackingEval/evaluate_ani_tracking.m); [behavior/helper/fn_getBehav.m](../behavior/helper/fn_getBehav.m) |
| `fn_getAccBiasTwoTask` | [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m) |
| `fn_getDff` | [organizer/object_organzier/fn_parseTrial.m](../organizer/object_organzier/fn_parseTrial.m) |
| `fn_initialClustering` | [analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m](oldAnalysis/analyzeStimResponse/analyzeStimOnly.m) |
| `fn_interleaveTrialSelectionConfig` | [analysis/choiceBiasGeometry/example_choiceBiasGeometry.m](choiceBiasGeometry/example_choiceBiasGeometry.m) |
| `fn_loadTrackedNeuralActivity` | [analysis/TCA/trialSelection/fn_selectTrialTCA_perAni.m](TCA/trialSelection/fn_selectTrialTCA_perAni.m) |
| `fn_matchRT` | [analysis/TCA/TCA_master_2026.m](TCA/TCA_master_2026.m); [analysis/TCA/TCA_optimization/fn_runTCA_RT_match.m](TCA/TCA_optimization/fn_runTCA_RT_match.m) |
| `fn_neuralDataQueries` | [analysis/step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m](step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m) |
| `fn_plotLabelFlow` | [analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m](oldAnalysis/analyzeStimResponse/analyzeStimOnly.m) |
| `fn_selectNeuralTrials` | [analysis/TCA/trialSelection/fn_selectTrialTCA_perAni.m](TCA/trialSelection/fn_selectTrialTCA_perAni.m) |
| `fn_selectStim` | [analysis/oldAnalysis/visualization/functions/fn_plotCluster.m](oldAnalysis/visualization/functions/fn_plotCluster.m); [analysis/oldAnalysis/visualization/run_plotByDay.m](oldAnalysis/visualization/run_plotByDay.m) |

## Per-file reference

### `analysis/choiceBiasGeometry/example_choiceBiasGeometry.m`

**Role:** MATLAB script. **Source:** [analysis/choiceBiasGeometry/example_choiceBiasGeometry.m](choiceBiasGeometry/example_choiceBiasGeometry.m).

**Purpose / source contract:**

> Choice bias and neural geometry: load metadata, annotate, then select trials.

**Execution sections (source order):**

1. L1: Choice bias and neural geometry: load metadata, annotate, then select trials.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/choiceBiasGeometry/fn_addChoiceBias.m](choiceBiasGeometry/fn_addChoiceBias.m); [analysis/choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m](choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m); [analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m](choiceBiasGeometry/fn_choiceBiasGeometryConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/helper/fn_trialCondition.m](../organizer/trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L10
plotCfg.savePath='B:/analysis/choiceBiasGeometry';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L25: `loaded=load(fullfile(aniPath,[animals{a} '_animal.mat']),'ani'); ani=loaded.ani;`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/choiceBiasGeometry/fn_addChoiceBias.m`

**Role:** function. **Source:** [analysis/choiceBiasGeometry/fn_addChoiceBias.m](choiceBiasGeometry/fn_addChoiceBias.m).

**Purpose / source contract:**

> FN_ADDCHOICEBIAS Task-specific accuracy bias BEFORE any neural/trial filtering.
> Matches fn_getAccBiasSmooth's centered indexing and accuracy definition.
> Windows contain WINDOW trials of the same task within the same session.

**Inputs → outputs (MATLAB signature):**

```matlab
function [T,info]=fn_addChoiceBias(T,window)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L50
if sum(left)<=ceil(w/10)||sum(right)<=ceil(w/10)||~any(left&valid)||~any(right&valid), return; end
% L51
l=sum(y==1&left)/sum(valid&left); r=sum(y==1&right)/sum(valid&right); b=l-r;
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_addChoiceBias`**, L1: `function [T,info]=fn_addChoiceBias(T,window)` — FN_ADDCHOICEBIAS Task-specific accuracy bias BEFORE any neural/trial filtering. Matches fn_getAccBiasSmooth's centered indexing and accuracy definition. Windows contain WINDOW trials of the same task within the same session.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`biasValue`**, L46: `function [b,l,r]=biasValue(T,ids,w)`
  - Operations: L50 `if sum(left)<=ceil(w/10)||sum(right)<=ceil(w/10)||~any(left&valid)||~any(right&valid), return; end`; L51 `l=sum(y==1&left)/sum(valid&left); r=sum(y==1&right)/sum(valid&right); b=l-r;`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m`

**Role:** function. **Source:** [analysis/choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m](choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m).

**Purpose / source contract:**

> FN_ANALYZECHOICEBIASGEOMETRY Held-out choice-axis projections by task/animal.
> Input: cell array of fn_prepareNeuralData outputs, annotated BEFORE selection
> using fn_addChoiceBias. Uses actual action (1=L,2=R), including error trials.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures]=fn_analyzeChoiceBiasGeometry(allTrialsel,cfg,p)
```

**Direct named dependencies:** [analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m](choiceBiasGeometry/fn_choiceBiasGeometryConfig.m); [analysis/choiceBiasGeometry/fn_plotChoiceBiasGeometry.m](choiceBiasGeometry/fn_plotChoiceBiasGeometry.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L15
pre=reshape(cfg.itiFrames,1,[]); choice=cfg.choiceFrame+(-cfg.choiceFrames:-1);
% L46
L=M.action==1; nL=sum(L); nR=sum(~L); status="included";
% L49
audit=[audit;table(a,label,task,nInput,nL,nR,nn,sum(keep),status, ...
% L52
C=reshape(mean(A(:,choice,:),2),size(A,1),[])';
% L70
'projection',projection,'preProjection',mean(projection(:,pre),2), ...
% L71
'choiceProjection',mean(projection(:,choice),2));
% L77
min(sum(left),sum(right))<cfg.minBinTrialsPerAction, continue; end
% L78
preSep=mean(e.preProjection(left))-mean(e.preProjection(right));
% L79
choiceSep=mean(e.choiceProjection(left))-mean(e.choiceProjection(right));
% L80
bins=[bins;table(a,label,task,b,bv,abs(bv),sum(left),sum(right),preSep,choiceSep, ...
```

**File / serialization boundaries:**

- L93: `save(fullfile(p.savePath,[p.prefix '.mat']),'result','-v7.3');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeChoiceBiasGeometry`**, L1: `function [result,figures]=fn_analyzeChoiceBiasGeometry(allTrialsel,cfg,p)` — FN_ANALYZECHOICEBIASGEOMETRY Held-out choice-axis projections by task/animal. Input: cell array of fn_prepareNeuralData outputs, annotated BEFORE selection using fn_addChoiceBias. Uses actual action (1=L,2=R), including error trials.
  - Operations: L15 `pre=reshape(cfg.itiFrames,1,[]); choice=cfg.choiceFrame+(-cfg.choiceFrames:-1);`; L46 `L=M.action==1; nL=sum(L); nR=sum(~L); status="included";`; L49 `audit=[audit;table(a,label,task,nInput,nL,nR,nn,sum(keep),status, ...`

- **`lda`**, L96: `function m=lda(X,L,ridge)`
  - Operations: L97 `mu=mean(X,1); scale=std(X,0,1); scale(scale==0)=1; Z=(X-mu)./scale;`; L98 `a=mean(Z(L,:),1); b=mean(Z(~L,:),1);`; L99 `V=.5*cov(Z(L,:),0)+.5*cov(Z(~L,:),0); base=trace(V)/size(V,1); if base<=0, base=1; end`

- **`regressions`**, L105: `function R=regressions(B,cfg)`
  - Operations: L115 `for k=unique(group)', ix=group==k; xc(ix)=x(ix)-mean(x(ix)); yc(ix)=y(ix)-mean(y(ix)); end`; L116 `if sum(xc.^2)>eps`; L117 `slope=(xc'*yc)/(xc'*xc); intercept=mean(y)-slope*mean(x);`

- **`merge`**, L128: `function out=merge(in,d)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m`

**Role:** function. **Source:** [analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m](choiceBiasGeometry/fn_choiceBiasGeometryConfig.m).

**Purpose / source contract:**

> FN_CHOICEBIASGEOMETRYCONFIG Choice LDA, behavior bins and display defaults.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,p]=fn_choiceBiasGeometryConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.choiceFrame=31; cfg.frameRate=15; % dffChoice event alignment.
% L4
cfg.itiFrames=1:15; cfg.choiceFrames=3;
% L5
cfg.biasedThreshold=.4; cfg.unbiasedThreshold=.2;
% L6
cfg.minTrialsPerAction=10; cfg.minBinTrialsPerAction=5;
% L7
cfg.folds=5; cfg.ridge=.01; cfg.seed=1;
% L8
cfg.biasWindow=40; cfg.biasMagnitude=true;
% L9
p.makePlot=true; p.visible=true; p.showTrials=true;
% L10
p.savePath=''; p.prefix='choiceBiasGeometry'; p.trialLineWidth=.25;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L5
cfg.biasedThreshold=.4; cfg.unbiasedThreshold=.2;
% L7
cfg.folds=5; cfg.ridge=.01; cfg.seed=1;
% L8
cfg.biasWindow=40; cfg.biasMagnitude=true;
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_choiceBiasGeometryConfig`**, L1: `function [cfg,p]=fn_choiceBiasGeometryConfig()` — FN_CHOICEBIASGEOMETRYCONFIG Choice LDA, behavior bins and display defaults.
  - Operations: L5 `cfg.biasedThreshold=.4; cfg.unbiasedThreshold=.2;`; L7 `cfg.folds=5; cfg.ridge=.01; cfg.seed=1;`; L8 `cfg.biasWindow=40; cfg.biasMagnitude=true;`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/choiceBiasGeometry/fn_plotChoiceBiasGeometry.m`

**Role:** function. **Source:** [analysis/choiceBiasGeometry/fn_plotChoiceBiasGeometry.m](choiceBiasGeometry/fn_plotChoiceBiasGeometry.m).

**Purpose / source contract:**

> FN_PLOTCHOICEBIASGEOMETRY Trial overlays and block-level bias relationships.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files]=fn_plotChoiceBiasGeometry(r,p)
```

**Direct named dependencies:** [analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m](choiceBiasGeometry/fn_choiceBiasGeometryConfig.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L14
if isempty(selected), Y=[]; bias=[]; action=[];
% L19
biasParts=arrayfun(@(e)e.trialInfo.choiceBias,selected,'UniformOutput',false);
% L21
bias=vertcat(biasParts{:}); action=vertcat(actionParts{:});
% L26
for biased=[false true]
% L38
handles(end+1)=plot(ax,t,mean(traces,1,'omitnan'),'Color',color,'LineStyle',style,'LineWidth',2); %#ok<AGROW>
% L39
labels{end+1}=sprintf('%s %s (n=%d)',state,sideName,sum(ids)); %#ok<AGROW>
```

**File / serialization boundaries:**

- L81: `stem=fullfile(p.savePath,[p.prefix '_' key]); exportgraphics(fig,[stem '.png'],'Resolution',180);`
- L82: `fig.Visible='on'; savefig(fig,[stem '.fig']); files.(key)=struct('png',[stem '.png'],'fig',[stem '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotChoiceBiasGeometry`**, L1: `function [figures,files]=fn_plotChoiceBiasGeometry(r,p)` — FN_PLOTCHOICEBIASGEOMETRY Trial overlays and block-level bias relationships.
  - Operations: L14 `if isempty(selected), Y=[]; bias=[]; action=[];`; L19 `biasParts=arrayfun(@(e)e.trialInfo.choiceBias,selected,'UniformOutput',false);`; L21 `bias=vertcat(biasParts{:}); action=vertcat(actionParts{:});`

- **`finish`**, L79: `function finish(fig,key)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`styleAxes`**, L87: `function styleAxes(ax)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/choiceBiasGeometry/tests/testChoiceBiasGeometry.m`

**Role:** function. **Source:** [analysis/choiceBiasGeometry/tests/testChoiceBiasGeometry.m](choiceBiasGeometry/tests/testChoiceBiasGeometry.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testChoiceBiasGeometry
```

**Direct named dependencies:** [analysis/choiceBiasGeometry/fn_addChoiceBias.m](choiceBiasGeometry/fn_addChoiceBias.m); [analysis/choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m](choiceBiasGeometry/fn_analyzeChoiceBiasGeometry.m); [analysis/choiceBiasGeometry/fn_choiceBiasGeometryConfig.m](choiceBiasGeometry/fn_choiceBiasGeometryConfig.m); [analysis/choiceBiasGeometry/fn_plotChoiceBiasGeometry.m](choiceBiasGeometry/fn_plotChoiceBiasGeometry.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L46
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L31
verifyEqual(t,E.preProjection,mean(E.projection(:,1:15),2),'AbsTol',1e-12);
% L32
verifyEqual(t,E.choiceProjection,mean(E.projection(:,28:30),2),'AbsTol',1e-12);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testChoiceBiasGeometry`**, L1: `function tests=testChoiceBiasGeometry`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testBiasDefinitionAndSessionBoundaries`**, L9: `function testBiasDefinitionAndSessionBoundaries(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testHeldOutFitsAndWindowMeans`**, L28: `function testHeldOutFitsAndWindowMeans(t)`
  - Operations: L31 `verifyEqual(t,E.preProjection,mean(E.projection(:,1:15),2),'AbsTol',1e-12);`; L32 `verifyEqual(t,E.choiceProjection,mean(E.projection(:,28:30),2),'AbsTol',1e-12);`

- **`testPlotExports`**, L39: `function testPlotExports(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L52: `function [S,c,p]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningEmbedding/example_earlyLearningEmbedding.m`

**Role:** MATLAB script. **Source:** [analysis/earlyLearningEmbedding/example_earlyLearningEmbedding.m](earlyLearningEmbedding/example_earlyLearningEmbedding.m).

**Purpose / source contract:**

> AC learning trajectories: load the same dffStim data as stimulus/reward alignment.
> Add analyzeMeso subfolders and your MATLAB run_umap installation to the path.

**Execution sections (source order):**

1. L1: AC learning trajectories: load the same dffStim data as stimulus/reward alignment.
2. L34: Run this section directly if activity, selectionCfg, trialInfo already exist.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m); [analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m](earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m); [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](../organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/helper/fn_trialCondition.m](../organizer/trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L43
cfg.nBins=0;
% L44
cfg.overlap=1/3;
% L45
cfg.minTrialsPerBin=2;
% L46
cfg.missingAnimal='exclude';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L20: `loaded=load(fullfile(aniPath,[animals{a} '_animal.mat']),'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m`

**Role:** function. **Source:** [analysis/earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m).

**Purpose / source contract:**

> FN_ANALYZEEARLYLEARNINGEMBEDDING Shared UMAP and PCA across learning chunks.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures]=fn_analyzeEarlyLearningEmbedding(activity,conditions,cfg,plotCfg,trialInfo)
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m](taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m); [analysis/earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m); [analysis/earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L24
mu=mean(X,1); X=X-mu;
% L25
[~,S,V]=svd(X,'econ'); eigenvalues=diag(S).^2/(size(X,1)-1);
% L31
result.pca.totalVariance=sum(eigenvalues);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeEarlyLearningEmbedding`**, L1: `function [result,figures]=fn_analyzeEarlyLearningEmbedding(activity,conditions,cfg,plotCfg,trialInfo)` — FN_ANALYZEEARLYLEARNINGEMBEDDING Shared UMAP and PCA across learning chunks.
  - Operations: L24 `mu=mean(X,1); X=X-mu;`; L25 `[~,S,V]=svd(X,'econ'); eigenvalues=diag(S).^2/(size(X,1)-1);`; L31 `result.pca.totalVariance=sum(eigenvalues);`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m`

**Role:** function. **Source:** [analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m](earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m).

**Purpose / source contract:**

> FN_EARLYLEARNINGEMBEDDINGCONFIG AC stimulus/reward learning trajectories.
> Requires earlyLearningProgression and taskActionGeometryEmbedding on the path.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg]=fn_earlyLearningEmbeddingConfig()
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m); [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L4
cfg.response=fn_stimRewardAlignmentConfig();
% L6
cfg.nBins=30;
% L7
cfg.overlap=1/3;                     % Fraction of a window shared with its neighbor.
% L8
cfg.minTrialsPerBin=2;               % Minimum paired finite responses per neuron/window.
% L9
cfg.missingAnimal='exclude';         % 'error': stop if an animal cannot supply all points.
% L17
plotCfg.makePlot=true;
% L18
plotCfg.visible=true;
% L19
plotCfg.savePath='';            % Save PNG + editable FIG files when nonempty.
% L20
plotCfg.prefix='earlyLearningEmbedding';
% L21
plotCfg.pointSize=30;
% L22
plotCfg.connectBins=true;            % Lines within each stimulus x response-period trajectory.
% L23
plotCfg.showPCA=true;                % PC1-PC2, PC1-PC3, and PC2-PC3 in a separate figure.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_earlyLearningEmbeddingConfig`**, L1: `function [cfg,plotCfg]=fn_earlyLearningEmbeddingConfig()` — FN_EARLYLEARNINGEMBEDDINGCONFIG AC stimulus/reward learning trajectories. Requires earlyLearningProgression and taskActionGeometryEmbedding on the path.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m`

**Role:** function. **Source:** [analysis/earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m).

**Purpose / source contract:**

> FN_PLOTEARLYLEARNINGEMBEDDING Annotate shared UMAP and PCA by stimulus/bin/event.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files]=fn_plotEarlyLearningEmbedding(r,p)
```

**Direct named dependencies:** [analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m](earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L56
height(T),height(r.neurons),sum(r.animalAudit.included)), ...
```

**File / serialization boundaries:**

- L61: `exportgraphics(fig,file,'Resolution',150); files.umap=file;`
- L62: `savefig(fig,[file(1:end-4) '.fig']);`
- L114: `file=fullfile(p.savePath,[prefix '_pca.png']); exportgraphics(fig,file,'Resolution',150);`
- L115: `savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotEarlyLearningEmbedding`**, L1: `function [figures,files]=fn_plotEarlyLearningEmbedding(r,p)` — FN_PLOTEARLYLEARNINGEMBEDDING Annotate shared UMAP and PCA by stimulus/bin/event.
  - Operations: L56 `height(T),height(r.neurons),sum(r.animalAudit.included)), ...`

- **`plotPCA`**, L71: `function [handle,file]=plotPCA(r,p,visible,prefix)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m`

**Role:** function. **Source:** [analysis/earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m).

**Purpose / source contract:**

> FN_PREPAREEARLYLEARNINGEMBEDDING Reduce trials and form matched learning chunks.
> meanActivity: point x animal cells, each neuron x 1 (one chunk/event mean).
> A point is stimulus x responsePeriod x learningBin, NOT a single raw trial.

**Inputs → outputs (MATLAB signature):**

```matlab
function [prepared,meanActivity]=fn_prepareEarlyLearningEmbedding(activity,conditions,cfg,trialInfo)
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m](earlyLearningProgression/fn_analyzeStimRewardAlignment.m); [analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m](earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L17
cfg.missingAnimal=validatestring(cfg.missingAnimal,{'exclude','error'});
% L21
cfg.response=response.cfg;
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L76
good=isfinite(S)&isfinite(R); n=sum(good,2);
% L78
sm=mean(S,2,'omitnan'); rm=mean(R,2,'omitnan');
% L86
valid=all(isfinite(values),2); nDroppedNeurons(a)=sum(~valid);
% L87
nNeurons(a)=sum(valid);
% L91
neurons{a}=table(repmat(a,sum(valid),1),repmat(labels(a),sum(valid),1),find(valid), ...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareEarlyLearningEmbedding`**, L1: `function [prepared,meanActivity]=fn_prepareEarlyLearningEmbedding(activity,conditions,cfg,trialInfo)` — FN_PREPAREEARLYLEARNINGEMBEDDING Reduce trials and form matched learning chunks. meanActivity: point x animal cells, each neuron x 1 (one chunk/event mean). A point is stimulus x responsePeriod x learningBin, NOT a single raw trial.
  - Operations: L76 `good=isfinite(S)&isfinite(R); n=sum(good,2);`; L78 `sm=mean(S,2,'omitnan'); rm=mean(R,2,'omitnan');`; L86 `valid=all(isfinite(values),2); nDroppedNeurons(a)=sum(~valid);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/earlyLearningEmbedding/tests/testEarlyLearningEmbedding.m`

**Role:** function. **Source:** [analysis/earlyLearningEmbedding/tests/testEarlyLearningEmbedding.m](earlyLearningEmbedding/tests/testEarlyLearningEmbedding.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testEarlyLearningEmbedding
```

**Direct named dependencies:** [analysis/earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_analyzeEarlyLearningEmbedding.m); [analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m](earlyLearningProgression/fn_analyzeStimRewardAlignment.m); [analysis/earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m](earlyLearningEmbedding/fn_earlyLearningEmbeddingConfig.m); [analysis/earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_plotEarlyLearningEmbedding.m); [analysis/earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m](earlyLearningEmbedding/fn_prepareEarlyLearningEmbedding.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L93
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
```

**Analysis / mathematics:**

- Eigenproblem: A v = λ v (or a generalized eigenproblem); preserve matrix symmetry, eigenvalue ordering and sign conventions.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L26
expected=mean(X(:,idx),2);
% L69
mean(direct.byStimulus(1,1).stimulusActivity(:,idx),2)','AbsTol',1e-12);
% L84
X=double(r.populationVectors); centered=X-mean(X,1);
% L88
eigenvalues=sort(eig(cov(X)),'descend');
% L90
verifyEqual(t,r.pca.totalVariance,sum(var(X,0,1)),'AbsTol',1e-10);
% L91
verifyEqual(t,r.pca.explained,100*var(r.pca.scores,0,1)'/sum(var(X,0,1)),'AbsTol',1e-10);
% L112
dayLabel=reshape(phases(min(3,ceil(3*order/N))),[],1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testEarlyLearningEmbedding`**, L1: `function tests=testEarlyLearningEmbedding`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testExactOverlapAndPooledMeans`**, L10: `function testExactOverlapAndPooledMeans(t)`
  - Operations: L26 `expected=mean(X(:,idx),2);`

- **`testDefaultThirtyWindowsCoverEachAnimal`**, L32: `function testDefaultThirtyWindowsCoverEachAnimal(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMissingAnimalAndFixedNeuronCohort`**, L48: `function testMissingAnimalAndFixedNeuronCohort(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSharedNormalization`**, L62: `function testSharedNormalization(t)`
  - Operations: L69 `mean(direct.byStimulus(1,1).stimulusActivity(:,idx),2)','AbsTol',1e-12);`

- **`testActualUmapAndPlot`**, L71: `function testActualUmapAndPlot(t)`
  - Operations: L84 `X=double(r.populationVectors); centered=X-mean(X,1);`; L88 `eigenvalues=sort(eig(cov(X)),'descend');`; L90 `verifyEqual(t,r.pca.totalVariance,sum(var(X,0,1)),'AbsTol',1e-10);`

- **`fixture`**, L102: `function [A,D,T,c,p]=fixture()`
  - Operations: L112 `dayLabel=reshape(phases(min(3,ceil(3*order/N))),[],1);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningProgression/example_stimRewardAlignment.m`

**Role:** MATLAB script. **Source:** [analysis/earlyLearningProgression/example_stimRewardAlignment.m](earlyLearningProgression/example_stimRewardAlignment.m).

**Purpose / source contract:**

> AC: stimulus/reward alignment during T1 learning.
> Add analyzeMeso (including subfolders) to your MATLAB path first.

**Execution sections (source order):**

1. L1: AC: stimulus/reward alignment during T1 learning.
2. L7: Query rewarded S1/L and S2/R trials in each phase, using stimulus alignment.
3. L36: Reduce every rewarded trial to two responses per neuron, then bin learning.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m](earlyLearningProgression/fn_analyzeStimRewardAlignment.m); [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](../organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m); [organizer/trialCuration/helper/fn_trialCondition.m](../organizer/trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L38
cfg.animalLabels=string(animals);
% L39
cfg.phaseOrder=phases;
% L40
cfg.eventFrame=selectionCfg.alignedEventFrame;
% L41
cfg.stimulusOffsets=1:3;
% L42
cfg.rewardOffsets=3:4;       % Relative to responseFrame (choice threshold).
% L43
cfg.binSize=50;
% L44
cfg.includePartialBin=true;
% L45
cfg.baselineOffsets=[];     % Optional -5:-1, shared prestimulus baseline.
% L46
cfg.normalization='zscore'; % One scale per neuron across all input phases/types/trials/time.
% L47
cfg.nEarlyTrials=500;       % Up to 10 pooled subplots per stimulus, stopping when data ends.
% L48
cfg.pooledBinSize=50;       % Panels: 1:50, 51:100, ..., 451:500. Separate S1 and S2 figures.
% L49
plotCfg.showPooledEarlyTrials=true;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L22: `loaded=load(fullfile(aniPath,[animals{a} '_animal.mat']),'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningProgression/example_trialProgression.m`

**Role:** MATLAB script. **Source:** [analysis/earlyLearningProgression/example_trialProgression.m](earlyLearningProgression/example_trialProgression.m).

**Purpose / source contract:**

> 

**Execution sections (source order):**

1. L7: Load animal Data
2. L14: load data accoridng to cfg
3. L53: Analyze tempAct: condition x animal; neuron x time x chronological trial.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_analyzeTrialProgression.m](earlyLearningProgression/fn_analyzeTrialProgression.m); [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](../organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [analysis/earlyLearningProgression/fn_trialProgressionConfig.m](earlyLearningProgression/fn_trialProgressionConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L58
cfg.animalLabels=string(animals);
% L59
cfg.groupBy='outcome';            % Three groups: rewarded / incorrect / probe, across phases.
% L60
cfg.phaseOrder=["T1E","T1M","T1L"];
% L61
cfg.nProgressionTrials=Inf;         % First 50 AFTER merging. Set Inf for the full common sequence.
% L62
cfg.nStimulusBins=10;              % Additional plot: all trials split per animal and stimulus.
% L63
cfg.psthTrials=1:3;
% L64
cfg.startTrials=1:10;
% L65
cfg.endTrials=[]; cfg.nEndTrials=10;
% L66
cfg.timeWindow = [-0.5 0.5];
% L67
cfg.scoreTimeWindow = [0.15 0.35]; % Seconds relative to eventFrame
% L68
cfg.comparisonReference='progression'; % Last 10 of first 50 (41:50 when available).
% L70
cfg.selectionMethod='variance';   % Or 'progression' for trial-order trend.
% L71
cfg.progressionDirection='positive'; % Only affects progression selection.
% L72
cfg.selectedFraction=0.2;         % Top 20% per condition; or cfg.nSelectedNeurons=50.
% L73
cfg.normalization='rms';        % 'zscore' or 'rms'; one normalization across all phases/types.
% L74
cfg.time=[]; cfg.frameRate=15; cfg.eventFrame=31;
% L75
plotCfg.heatmapMethod='bin';      % 'smooth' for moving average; 'none' for raw trials.
% L76
plotCfg.heatmapWindow=5;          % Five trials per bin (or smoothing window).
% L77
plotCfg.showAnimals=true;        % Also show main progression plots separately for each animal.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L10: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m](earlyLearningProgression/fn_analyzeStimRewardAlignment.m).

**Purpose / source contract:**

> FN_ANALYZESTIMREWARDALIGNMENT Compare stimulus and reward response patterns.
> activity: condition x animal cells of neuron x time x trial dffStim.
> conditions: table, conditionDef struct array, or complete selection config.
> trialInfo: same-size cells of trialInfoNeural, in exact activity trial order.
> Keep identical tracked neuron rows across conditions within each animal.
> Correlations are ACROSS NEURONS, computed separately for every animal/S.
> Frames after choice are a reward-period proxy, not measured reward onset.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures] = fn_analyzeStimRewardAlignment(activity,conditions,cfg,plotCfg,trialInfo)
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_plotStimRewardAlignment.m](earlyLearningProgression/fn_plotStimRewardAlignment.m); [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L14
cfg.normalization=validatestring(cfg.normalization,{'none','zscore'});
% L42
cfg.phaseOrder=string(cfg.phaseOrder(:));
% L47
cfg.animalLabels=string(cfg.animalLabels(:));
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L111
if ~isempty(baselineBins), baseline=mean(double(X(:,baselineBins,keep(j))),2); end
% L112
S(:,j)=mean(double(X(:,stimulusBins,keep(j))),2)-baseline;
% L113
R(:,j)=mean(double(X(:,rewardBins,keep(j))),2)-baseline;
% L164
X=reshape(double(blocks{c}),nn,[]); finite=isfinite(X);
% L165
X(~finite)=0; offset=offset+sum(X,2); count=count+sum(finite,2);
% L169
X=reshape(double(blocks{c}),nn,[]); finite=isfinite(X);
% L170
X=X-offset; X(~finite)=0; ss=ss+sum(X.^2,2);
% L172
scale=sqrt(ss./max(count-1,1));
% L193
good=isfinite(x)&isfinite(y); counts{s,a}(:,b)=sum(good,2);
% L195
S{s,a}(:,b)=mean(x,2,'omitnan'); R{s,a}(:,b)=mean(y,2,'omitnan');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeStimRewardAlignment`**, L1: `function [result,figures] = fn_analyzeStimRewardAlignment(activity,conditions,cfg,plotCfg,trialInfo)` — FN_ANALYZESTIMREWARDALIGNMENT Compare stimulus and reward response patterns. activity: condition x animal cells of neuron x time x trial dffStim. conditions: table, conditionDef struct array, or complete selection config. trialInfo: same-size cells of trialInfoNeural, in exact activity trial order.
  - Operations: L111 `if ~isempty(baselineBins), baseline=mean(double(X(:,baselineBins,keep(j))),2); end`; L112 `S(:,j)=mean(double(X(:,stimulusBins,keep(j))),2)-baseline;`; L113 `R(:,j)=mean(double(X(:,rewardBins,keep(j))),2)-baseline;`

- **`normalizationStats`**, L153: `function [offset,scale,count,degenerate]=normalizationStats(blocks,method)`
  - Operations: L164 `X=reshape(double(blocks{c}),nn,[]); finite=isfinite(X);`; L165 `X(~finite)=0; offset=offset+sum(X,2); count=count+sum(finite,2);`; L169 `X=reshape(double(blocks{c}),nn,[]); finite=isfinite(X);`

- **`poolEarlyTrials`**, L177: `function P=poolEarlyTrials(groups,nTrials,binSize)` — Each row is a neuron-stimulus pair; each column averages a fixed trial bin. Use identical finite trial pairs for S and R; missing trials never shift bins.
  - Operations: L193 `good=isfinite(x)&isfinite(y); counts{s,a}(:,b)=sum(good,2);`; L195 `S{s,a}(:,b)=mean(x,2,'omitnan'); R{s,a}(:,b)=mean(y,2,'omitnan');`; L214 `P.nPoints(j)=sum(good); P.nAnimals(j)=numel(unique(P.points.animalIndex(good)));`

- **`splitPooledStimuli`**, L219: `function groups=splitPooledStimuli(P,stimuli)` — Keep separate correlations and actual contributing-animal counts per stimulus.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`summarizeBins`**, L245: `function B=summarizeBins(B,cfg)`
  - Operations: L258 `B.stimulusMean=nan(sum(mask),nb); B.rewardMean=B.stimulusMean;`; L262 `nValidTrials(b)=numel(trials); overlappingTrials(b)=sum(B.trials.overlappingWindows(trials));`; L264 `B.stimulusMean(:,b)=mean(B.stimulusActivity(mask,trials),2);`

- **`pearson`**, L280: `function r=pearson(x,y)`
  - Operations: L283 `x=x-mean(x); y=y-mean(y); denominator=norm(x)*norm(y);`

- **`options`**, L287: `function out=options(in,defaults)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningProgression/fn_analyzeTrialProgression.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_analyzeTrialProgression.m](earlyLearningProgression/fn_analyzeTrialProgression.m).

**Purpose / source contract:**

> FN_ANALYZETRIALPROGRESSION Early trials and condition-specific subpopulations.
> activity: condition x animal cells, each neuron x time x chronological trial.
> conditions: a table, selectionCfg.conditionDef, or full selectionCfg.
> Condition order must match activity rows; empty cells are skipped per row.
> For cfg.groupBy='outcome' or 'phaseOutcome', pass trialInfoNeural cells as input 5.
> Neurons pool across animals; trial r means the r-th occurrence within each
> condition/animal, NOT a simultaneous trial. Normalization is optional and
> uses one scale per neuron across all input conditions/trials in timeWindow.
> Phase/outcome mode restores trial order from sourceTrialRow before analysis.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures] = fn_analyzeTrialProgression(activity,conditions,cfg,plotCfg,trialInfo)
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_binStimulusProgression.m](earlyLearningProgression/fn_binStimulusProgression.m); [analysis/earlyLearningProgression/fn_groupTrialProgression.m](earlyLearningProgression/fn_groupTrialProgression.m); [analysis/earlyLearningProgression/fn_plotTrialProgression.m](earlyLearningProgression/fn_plotTrialProgression.m); [analysis/earlyLearningProgression/fn_trialProgressionConfig.m](earlyLearningProgression/fn_trialProgressionConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.groupBy=validatestring(cfg.groupBy,{'condition','phaseOutcome','outcome'});
% L17
cfg.normalization=validatestring(cfg.normalization,{'none','zscore','rms'});
% L18
cfg.selectionMethod=validatestring(cfg.selectionMethod,{'variance','progression'});
% L19
cfg.progressionDirection=validatestring(cfg.progressionDirection,{'positive','negative','both'});
% L20
cfg.comparisonReference=validatestring(cfg.comparisonReference,{'all','progression'});
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L96
time=reshape(cfg.time,1,[]);
% L132
displayTrials=reshape(cfg.psthTrials(cfg.psthTrials<=R),1,[]);
% L137
starts{a}=reshape(cfg.startTrials(cfg.startTrials<=limit),1,[]);
% L141
ends{a}=reshape(cfg.endTrials(cfg.endTrials<=limit),1,[]);
% L151
valid=all(reshape(isfinite(A(:,:,used)),size(A,1),[]),2);
% L153
dropped(a)=sum(~valid);
% L156
first{a}=mean(double(A(valid,:,starts{a})),3);
% L157
last{a}=mean(double(A(valid,:,ends{a})),3); included(a)=true;
% L158
maps{a}=table(repmat(a,sum(valid),1),repmat(labels(a),sum(valid),1),find(valid), ...
% L175
x=(1:R)-mean(1:R); S=E(:,scoreBins,:);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeTrialProgression`**, L1: `function [result,figures] = fn_analyzeTrialProgression(activity,conditions,cfg,plotCfg,trialInfo)` — FN_ANALYZETRIALPROGRESSION Early trials and condition-specific subpopulations. activity: condition x animal cells, each neuron x time x chronological trial. conditions: a table, selectionCfg.conditionDef, or full selectionCfg. Condition order must match activity rows; empty cells are skipped per row.
  - Operations: L96 `time=reshape(cfg.time,1,[]);`; L132 `displayTrials=reshape(cfg.psthTrials(cfg.psthTrials<=R),1,[]);`; L137 `starts{a}=reshape(cfg.startTrials(cfg.startTrials<=limit),1,[]);`

- **`summarize`**, L224: `function s=summarize(E,D,F,L,bins)`
  - Operations: L232 `s.trialPsth=reshape(mean(E,1),nt,nr); s.trialPsthSEM=reshape(std(E,0,1)/sqrt(nn),nt,nr);`; L233 `trialMean=mean(E,3); s.meanPsth=mean(trialMean,1)'; s.meanSEM=std(trialMean,0,1)'/sqrt(nn);`; L234 `s.displayPsth=reshape(mean(D,1),nt,[]); s.displayPsthSEM=reshape(std(D,0,1)/sqrt(nn),nt,[]);`

- **`normalizationInfo`**, L246: `function info=normalizationInfo(activity,nNeurons,labels,bins,method)` — Fit once per animal/neuron, weighting every finite time x trial sample equally. Two passes avoid subtracting large raw second moments for zscore variance.
  - Operations: L260 `X=reshape(double(activity{c,a}(:,bins,:)),nn,[]);`; L261 `finite=isfinite(X); counts=counts+sum(finite,2); X(~finite)=0;`; L262 `total=total+sum(X,2);`

- **`options`**, L284: `function cfg=options(cfg,defaults)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningProgression/fn_binStimulusProgression.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_binStimulusProgression.m](earlyLearningProgression/fn_binStimulusProgression.m).

**Purpose / source contract:**

> FN_BINSTIMULUSPROGRESSION Equal-count bins per animal/stimulus after phase concatenation.
> Uses every supplied trial, independent of nProgressionTrials. Stores only
> population means and provenance, not the neural arrays. Outcomes are pooled.

**Inputs → outputs (MATLAB signature):**

```matlab
function b = fn_binStimulusProgression(activity,conditions,trialInfo,cfg,timeBins,animalLabels,normalization)
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_groupTrialProgression.m](earlyLearningProgression/fn_groupTrialProgression.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L34
valid=all(reshape(isfinite(X),size(X,1),[]),2);
% L37
b.neuronRows{s,a}=find(valid); b.nNeurons(s,a)=sum(valid);
% L38
b.nDroppedNeurons(s,a)=sum(~valid);
% L42
trialMean=mean(double(X(valid,:,first(j):last(j))),3);
% L43
b.meanPsth(:,j,s,a)=mean(trialMean,1)';
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_binStimulusProgression`**, L1: `function b = fn_binStimulusProgression(activity,conditions,trialInfo,cfg,timeBins,animalLabels,normalization)` — FN_BINSTIMULUSPROGRESSION Equal-count bins per animal/stimulus after phase concatenation. Uses every supplied trial, independent of nProgressionTrials. Stores only population means and provenance, not the neural arrays. Outcomes are pooled.
  - Operations: L34 `valid=all(reshape(isfinite(X),size(X,1),[]),2);`; L37 `b.neuronRows{s,a}=find(valid); b.nNeurons(s,a)=sum(valid);`; L38 `b.nDroppedNeurons(s,a)=sum(~valid);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningProgression/fn_groupTrialProgression.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_groupTrialProgression.m](earlyLearningProgression/fn_groupTrialProgression.m).

**Purpose / source contract:**

> FN_GROUPTRIALPROGRESSION Pool stimuli by phase and actual trial outcome.
> trialInfo{condition,animal} must match activity's third dimension exactly.
> sourceTrialRow restores chronological order within each animal. Overlapping
> selections are rejected, so one trial cannot silently contribute twice.

**Inputs → outputs (MATLAB signature):**

```matlab
function [grouped,conditions,trialMap] = fn_groupTrialProgression(activity,definitions,trialInfo,groupBy,phaseOrder)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L82
dayLabel=reshape(repelem(phases,3),[],1); outcome=repmat(outcomes,numel(phases),1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_groupTrialProgression`**, L1: `function [grouped,conditions,trialMap] = fn_groupTrialProgression(activity,definitions,trialInfo,groupBy,phaseOrder)` — FN_GROUPTRIALPROGRESSION Pool stimuli by phase and actual trial outcome. trialInfo{condition,animal} must match activity's third dimension exactly. sourceTrialRow restores chronological order within each animal. Overlapping selections are rejected, so one trial cannot silently contribute twice.
  - Operations: L82 `dayLabel=reshape(repelem(phases,3),[],1); outcome=repmat(outcomes,numel(phases),1);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningProgression/fn_plotStimRewardAlignment.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_plotStimRewardAlignment.m](earlyLearningProgression/fn_plotStimRewardAlignment.m).

**Purpose / source contract:**

> FN_PLOTSTIMREWARDALIGNMENT Replot reduced responses without neural time series.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files] = fn_plotStimRewardAlignment(result,p)
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L120: `exportgraphics(fig,file,'Resolution',150); files.(key)=file;`
- L121: `savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotStimRewardAlignment`**, L1: `function [figures,files] = fn_plotStimRewardAlignment(result,p)` — FN_PLOTSTIMREWARDALIGNMENT Replot reduced responses without neural time series.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`finish`**, L115: `function finish(fig,key)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`axisRange`**, L127: `function limits=axisRange(x)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/earlyLearningProgression/fn_plotTrialProgression.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_plotTrialProgression.m](earlyLearningProgression/fn_plotTrialProgression.m).

**Purpose / source contract:**

> FN_PLOTTRIALPROGRESSION Replot saved aggregate responses without raw trials.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files] = fn_plotTrialProgression(r,p)
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_trialProgressionConfig.m](earlyLearningProgression/fn_trialProgressionConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L12
p.heatmapMethod=validatestring(p.heatmapMethod,{'bin','smooth','none'});
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L17
nc=numel(r.byCondition); time=reshape(r.time,1,[]);
% L163
x=reshape(x,1,[]); mu=reshape(mu,1,[]); se=reshape(se,1,[]);
% L190
H(:,j)=mean(X(:,starts(j):stop),2);
% L194
H=movmean(X,p.heatmapWindow,2,'Endpoints','shrink');
```

**File / serialization boundaries:**

- L175: `exportgraphics(fig,file,'Resolution',150); files.(key)=file;`
- L176: `savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTrialProgression`**, L1: `function [figures,files] = fn_plotTrialProgression(r,p)` — FN_PLOTTRIALPROGRESSION Replot saved aggregate responses without raw trials.
  - Operations: L17 `nc=numel(r.byCondition); time=reshape(r.time,1,[]);`

- **`scopeKey`**, L153: `function key=scopeKey(base)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`limitTime`**, L157: `function limitTime(ax)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`trace`**, L162: `function h=trace(ax,x,mu,se,color)`
  - Operations: L163 `x=reshape(x,1,[]); mu=reshape(mu,1,[]); se=reshape(se,1,[]);`

- **`finish`**, L170: `function finish(fig,key)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`heatmapData`**, L182: `function [H,labels]=heatmapData(X,p)` — Process only the displayed trial axis; scoring and comparison PSTHs stay raw.
  - Operations: L190 `H(:,j)=mean(X(:,starts(j):stop),2);`; L194 `H=movmean(X,p.heatmapWindow,2,'Endpoints','shrink');`

- **`rangeLabel`**, L200: `function label=rangeLabel(prefix,sets)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m).

**Purpose / source contract:**

> FN_STIMREWARDALIGNMENTCONFIG Stimulus/reward population alignment in AC.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg] = fn_stimRewardAlignmentConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.neuralField='dffStim';           % Input MUST be stimulus aligned.
% L4
cfg.eventFrame=31;                  % Stimulus onset, MATLAB 1-based index.
% L5
cfg.stimulusOffsets=1:3;             % Frames strictly AFTER stimulus onset.
% L6
cfg.rewardOffsets=3:4;              % Frames after CHOICE THRESHOLD, not rewardFrame.
% L7
cfg.stimulusFrameField='stimulusFrame';
% L8
cfg.choiceFrameField='responseFrame';
% L9
cfg.baselineOffsets=[];             % Optional, e.g. -5:-1; same baseline for both responses.
% L10
cfg.normalization='none';           % 'zscore': per neuron across ALL supplied time/trials/conditions.
% L11
cfg.phaseOrder=["T1E","T1M","T1L"];
% L12
cfg.stimuli=[1 2];
% L13
cfg.binSize=50;                     % Separate rewarded-trial sequences for S1 and S2.
% L14
cfg.includePartialBin=true;         % Keep final <50-trial bin; actual counts reported.
% L15
cfg.animalLabels=strings(0,1);
% L16
cfg.nEarlyTrials=500;               % Pooled scatter: up to first 500 trials per stimulus/animal.
% L17
cfg.pooledBinSize=50;               % Up to 10 panels: 1:50, 51:100, ...; stop when data ends.
% L19
plotCfg.makePlot=true;
% L20
plotCfg.visible=true;
% L21
plotCfg.savePath='';                % With visible=false: save PNGs + FIGs, close figures.
% L22
plotCfg.prefix='stimRewardAlignment';
% L23
plotCfg.maxScatterPanels=12;        % Paginate long learning sequences.
% L24
plotCfg.showPooledEarlyTrials=true;  % Pool animals in separate S1/S2 figures and correlations.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_stimRewardAlignmentConfig`**, L1: `function [cfg,plotCfg] = fn_stimRewardAlignmentConfig()` — FN_STIMREWARDALIGNMENTCONFIG Stimulus/reward population alignment in AC.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningProgression/fn_trialProgressionConfig.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/fn_trialProgressionConfig.m](earlyLearningProgression/fn_trialProgressionConfig.m).

**Purpose / source contract:**

> FN_TRIALPROGRESSIONCONFIG Preliminary, chronological trial progression.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg] = fn_trialProgressionConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.groupBy='condition';      % 'outcome': concatenate phases; 'phaseOutcome': separate phases.
% L4
cfg.phaseOrder=["T1E","T1M","T1L"]; % Order for groupBy='outcome'; [] uses definition order.
% L5
cfg.nProgressionTrials=50;     % First N occurrences per group/animal; Inf = full common sequence.
% L6
cfg.nStimulusBins=10;          % Equal-count bins of ALL trials per stimulus/animal; 0 disables.
% L7
cfg.psthTrials=1:3;            % Individual trial ordinals to overlay as PSTHs.
% L8
cfg.startTrials=1:10;          % Absolute within-condition ordinals.
% L9
cfg.endTrials=[];              % []: last nEndTrials in comparisonReference.
% L10
cfg.nEndTrials=10;
% L11
cfg.comparisonReference='progression'; % Last ten of first common N; 'all' uses all input trials.
% L12
cfg.selectionMethod='variance'; % 'variance' or 'progression' (linear trend energy).
% L13
cfg.progressionDirection='positive'; % For progression: 'positive', 'negative', 'both'.
% L14
cfg.selectedFraction=0.2;      % Top fraction of eligible pooled neurons, per condition.
% L15
cfg.nSelectedNeurons=[];       % Set an integer to override selectedFraction.
% L16
cfg.normalization='none';     % 'none', 'zscore', 'rms'; per neuron pooled across phases/types/trials.
% L17
cfg.time=[];                  % Explicit seconds, one entry per time bin.
% L18
cfg.frameRate=15; cfg.eventFrame=31;
% L19
cfg.timeWindow=[];             % [start end] seconds: restrict BOTH analysis and plots.
% L20
cfg.scoreTimeWindow=[];        % Optional narrower scoring window within timeWindow.
% L21
cfg.animalLabels=strings(0,1);
% L22
cfg.dropNonfiniteNeurons=true;
% L23
cfg.verbose=true;
% L25
plotCfg.makePlot=true;
% L26
plotCfg.visible=true;
% L27
plotCfg.savePath='';            % Save PNG + editable FIG files when nonempty.
% L28
plotCfg.prefix='trialProgression';
% L29
plotCfg.showSEM=true;          % Descriptive SEM across neurons, not animal-level CI.
% L30
plotCfg.heatmapMethod='bin';    % 'bin', 'smooth', or 'none'; display only.
% L31
plotCfg.heatmapWindow=5;        % Trial-bin size or moving-average window.
% L32
plotCfg.showStimulusBins=true; % Additional per-animal stimulus heatmaps.
% L33
plotCfg.showAnimals=true;      % Main progression and outcome comparisons for each animal too.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_trialProgressionConfig`**, L1: `function [cfg,plotCfg] = fn_trialProgressionConfig()` — FN_TRIALPROGRESSIONCONFIG Preliminary, chronological trial progression.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/earlyLearningProgression/tests/testStimRewardAlignment.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/tests/testStimRewardAlignment.m](earlyLearningProgression/tests/testStimRewardAlignment.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testStimRewardAlignment
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_analyzeStimRewardAlignment.m](earlyLearningProgression/fn_analyzeStimRewardAlignment.m); [analysis/earlyLearningProgression/fn_plotStimRewardAlignment.m](earlyLearningProgression/fn_plotStimRewardAlignment.m); [analysis/earlyLearningProgression/fn_stimRewardAlignmentConfig.m](earlyLearningProgression/fn_stimRewardAlignmentConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L63
p.makePlot=true; p.visible=false; p.savePath=folder.Folder; p.maxScatterPanels=2;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L96
X=[reshape(A{1},4,[]) reshape(A{2},4,[])];
% L97
mu=mean(X,2,'omitnan'); sd=std(X,0,2,'omitnan');
% L100
verifyEqual(t,r.normalization.nSamples{1},sum(isfinite(X),2));
% L140
x=x-mean(x); y=y-mean(y);
% L141
verifyEqual(t,P.correlation(1),dot(x,y)/(norm(x)*norm(y)),'AbsTol',1e-12);
% L160
verifyEqual(t,P.stimulusActivity(1,1),mean(B.stimulusActivity(1,2:10)),'AbsTol',1e-12);
% L161
verifyEqual(t,P.rewardActivity(1,1),mean(B.rewardActivity(1,2:10)),'AbsTol',1e-12);
% L162
verifyEqual(t,P.stimulusActivity(:,2),mean(B.stimulusActivity(:,11:20),2),'AbsTol',1e-12);
% L163
verifyEqual(t,P.rewardActivity(:,11),mean(B.rewardActivity(:,101:105),2),'AbsTol',1e-12);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testStimRewardAlignment`**, L1: `function tests=testStimRewardAlignment`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testOffsetsOrderAndCrossBinCorrelation`**, L7: `function testOffsetsOrderAndCrossBinCorrelation(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testRewardFilterInvalidWindowsAndFiniteCohort`**, L24: `function testRewardFilterInvalidWindowsAndFiniteCohort(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testInputSafetyAndEmptyAnimals`**, L41: `function testInputSafetyAndEmptyAnimals(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testConstantResponsesAndPlotExport`**, L55: `function testConstantResponsesAndPlotExport(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSeparateStimuliAndAnimals`**, L75: `function testSeparateStimuliAndAnimals(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testZscorePoolsAllInputSamples`**, L91: `function testZscorePoolsAllInputSamples(t)`
  - Operations: L96 `X=[reshape(A{1},4,[]) reshape(A{2},4,[])];`; L97 `mu=mean(X,2,'omitnan'); sd=std(X,0,2,'omitnan');`; L100 `verifyEqual(t,r.normalization.nSamples{1},sum(isfinite(X),2));`

- **`testPooledEarlyTrialOrdinalsAndMissingData`**, L115: `function testPooledEarlyTrialOrdinalsAndMissingData(t)`
  - Operations: L140 `x=x-mean(x); y=y-mean(y);`; L141 `verifyEqual(t,P.correlation(1),dot(x,y)/(norm(x)*norm(y)),'AbsTol',1e-12);`

- **`testPooledTenTrialBins`**, L147: `function testPooledTenTrialBins(t)`
  - Operations: L160 `verifyEqual(t,P.stimulusActivity(1,1),mean(B.stimulusActivity(1,2:10)),'AbsTol',1e-12);`; L161 `verifyEqual(t,P.rewardActivity(1,1),mean(B.rewardActivity(1,2:10)),'AbsTol',1e-12);`; L162 `verifyEqual(t,P.stimulusActivity(:,2),mean(B.stimulusActivity(:,11:20),2),'AbsTol',1e-12);`

- **`testSeparatePooledCorrelationsAndRemainingAnimals`**, L166: `function testSeparatePooledCorrelationsAndRemainingAnimals(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L195: `function [A,D,T,c,p]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/earlyLearningProgression/tests/testTrialProgression.m`

**Role:** function. **Source:** [analysis/earlyLearningProgression/tests/testTrialProgression.m](earlyLearningProgression/tests/testTrialProgression.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTrialProgression
```

**Direct named dependencies:** [analysis/earlyLearningProgression/fn_analyzeTrialProgression.m](earlyLearningProgression/fn_analyzeTrialProgression.m); [organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m](../organizer/trialCuration/config/fn_earlyT1TrialSelectionConfig.m); [analysis/earlyLearningProgression/fn_plotTrialProgression.m](earlyLearningProgression/fn_plotTrialProgression.m); [analysis/earlyLearningProgression/fn_trialProgressionConfig.m](earlyLearningProgression/fn_trialProgressionConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L79
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
% L160
p.makePlot=true; p.visible=true;
% L194
p.makePlot=true; p.visible=true;
% L218
p.makePlot=true; p.visible=true;
% L220
p.heatmapMethod=method{1}; f=fn_plotTrialProgression(r,p);
% L276
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
% L387
p.makePlot=true; p.showAnimals=true; p.visible=false; p.savePath=folder.Folder;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L20
A{k,a}=repmat(reshape(1:35,1,1,[]),a+2,4,1)*(k+a)/10;
% L46
verifyEqual(t,S.neurons.varianceScore(2),var(1:30,0),'AbsTol',1e-12);
% L47
verifyEqual(t,S.neurons.varianceScore(3),4*var(1:30,0),'AbsTol',1e-12);
% L50
verifyEqual(t,S.allPopulation.displayPsth(:,1),mean(A{1}(:,:,1),1)');
% L51
verifyEqual(t,S.allPopulation.endPsth,mean(mean(A{1}(:,:,36:40),3),1)');
% L111
verifyEqual(t,r.byCondition(g).allPopulation.meanPsth,repmat(mean(expected),4,1));
% L200
for ax=reshape(axesList,1,[])
% L203
for h=reshape(findall(ax,'Type','line'),1,[])
% L206
for h=reshape(findall(ax,'Type','image'),1,[])
% L226
case 'bin', expected=reshape(mean(reshape(raw,4,5,10),2),4,10)';
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTrialProgression`**, L1: `function tests=testTrialProgression`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSelectionConfigWithEmptyProbeCells`**, L11: `function testSelectionConfigWithEmptyProbeCells(t)`
  - Operations: L20 `A{k,a}=repmat(reshape(1:35,1,1,[]),a+2,4,1)*(k+a)/10;`

- **`testVarianceAtFixedTimeAndConditionSelection`**, L42: `function testVarianceAtFixedTimeAndConditionSelection(t)`
  - Operations: L46 `verifyEqual(t,S.neurons.varianceScore(2),var(1:30,0),'AbsTol',1e-12);`; L47 `verifyEqual(t,S.neurons.varianceScore(3),4*var(1:30,0),'AbsTol',1e-12);`; L50 `verifyEqual(t,S.allPopulation.displayPsth(:,1),mean(A{1}(:,:,1),1)');`

- **`testProgressionDirectionAndComparison`**, L55: `function testProgressionDirectionAndComparison(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPoolingAndShortTrials`**, L65: `function testPoolingAndShortTrials(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testConstantAndHiddenPlots`**, L75: `function testConstantAndHiddenPlots(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L86: `function [A,T,c,p]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPhaseOutcomeChronologyAndDefaults`**, L98: `function testPhaseOutcomeChronologyAndDefaults(t)`
  - Operations: L111 `verifyEqual(t,r.byCondition(g).allPopulation.meanPsth,repmat(mean(expected),4,1));`

- **`testGroupingRejectsMisalignedOrOverlappingTrials`**, L126: `function testGroupingRejectsMisalignedOrOverlappingTrials(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testConcatenatePhasesInExplicitOrder`**, L135: `function testConcatenatePhasesInExplicitOrder(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTimeWindowMatchesManualCrop`**, L169: `function testTimeWindowMatchesManualCrop(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTimeWindowRestrictsEveryTimePlot`**, L191: `function testTimeWindowRestrictsEveryTimePlot(t)`
  - Operations: L200 `for ax=reshape(axesList,1,[])`; L203 `for h=reshape(findall(ax,'Type','line'),1,[])`; L206 `for h=reshape(findall(ax,'Type','image'),1,[])`

- **`testBinnedAndSmoothedOutcomePlots`**, L214: `function testBinnedAndSmoothedOutcomePlots(t)`
  - Operations: L226 `case 'bin', expected=reshape(mean(reshape(raw,4,5,10),2),4,10)';`; L227 `case 'smooth', expected=movmean(raw,5,2,'Endpoints','shrink')';`

- **`testEqualCountStimulusBinsUseAllTrialsPerAnimal`**, L235: `function testEqualCountStimulusBinsUseAllTrialsPerAnimal(t)`
  - Operations: L252 `verifyEqual(t,sum(B.binCounts(:,1,2)),7);`; L263 `verifyEqual(t,B.meanPsth(:,j,s,1),repmat(1.5*mean(M.sourceTrialRow(take)),2,1));`

- **`groupFixture`**, L283: `function [A,T,info,c,p]=groupFixture()`
  - Operations: L294 `A{k,1}=repmat(reshape(source,1,1,[]),2,4,1).*[1;2];`

- **`testNormalizationPoolsPhasesTypesAndAllTrials`**, L300: `function testNormalizationPoolsPhasesTypesAndAllTrials(t)`
  - Operations: L317 `if ~isempty(A{k,a}), chunks{k}=reshape(A{k,a}(:,2:3,:),2,[]); end`; L320 `if strcmp(method{1},'zscore'), offset=mean(pooled,2); scale=std(pooled,0,2);`; L321 `else, offset=zeros(2,1); scale=sqrt(mean(pooled.^2,2)); end`

- **`testNormalizationConstantMissingAndEmptyNeurons`**, L341: `function testNormalizationConstantMissingAndEmptyNeurons(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testAnimalSummariesAndMainPlots`**, L360: `function testAnimalSummariesAndMainPlots(t)`
  - Operations: L373 `expected=reshape(mean(X(rows,:,1:C.nProgressionTrials),1),4,[]);`; L376 `nExpected=sum(C.neurons.animalIndex==a&C.neurons.selected);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/learningChoiceAxes/example_learningChoiceAxes.m`

**Role:** MATLAB script. **Source:** [analysis/learningChoiceAxes/example_learningChoiceAxes.m](learningChoiceAxes/example_learningChoiceAxes.m).

**Purpose / source contract:**

> 

**Execution sections (source order):**

1. L7: Load animal Data
2. L15: Run after defining allAni (cell array of Animal objects) and animals.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/learningChoiceAxes/fn_analyzeLearningChoiceAxes.m](learningChoiceAxes/fn_analyzeLearningChoiceAxes.m); [ziyiFunction/cell/fn_cell2matFillNan.m](../../ziyiFunction/cell/fn_cell2matFillNan.m); [analysis/learningChoiceAxes/fn_learningChoiceAxesConfig.m](learningChoiceAxes/fn_learningChoiceAxesConfig.m); [analysis/learningChoiceAxes/fn_plotLearningChoiceAxes.m](learningChoiceAxes/fn_plotLearningChoiceAxes.m); [analysis/learningChoiceAxes/fn_prepareLearningChoiceData.m](learningChoiceAxes/fn_prepareLearningChoiceData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L21
cfg.nT2Bins=4; cfg.windowWidthChunks=1;
% L22
cfg.decoder='svm'; % Or 'svm': linear support-vector classifier.
% L27
plotCfg.savePath='B:/analysis/learningChoiceAxes'; plotCfg.visible=false;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L10: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`
- L44: `save(fullfile(plotCfg.savePath,'learningChoiceAxes_svm_chunk4_bin1.mat'),'learningAxes','learningPlans','learningAudits','-v7.3');`

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/learningChoiceAxes/fn_analyzeLearningChoiceAxes.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/fn_analyzeLearningChoiceAxes.m](learningChoiceAxes/fn_analyzeLearningChoiceAxes.m).

**Purpose / source contract:**

> FN_ANALYZELEARNINGCHOICEAXES Per-animal T1/T2 choice axes in overlapping bins.
> No pseudo-trial pairing or cross-animal axes. Common neuron rows across bins.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures]=fn_analyzeLearningChoiceAxes(curated,cfg,plotCfg)
```

**Direct named dependencies:** [analysis/learningChoiceAxes/fn_fitLearningChoiceDecoder.m](learningChoiceAxes/fn_fitLearningChoiceDecoder.m); [analysis/learningChoiceAxes/fn_learningChoiceAxesConfig.m](learningChoiceAxes/fn_learningChoiceAxesConfig.m); [analysis/learningChoiceAxes/fn_plotLearningChoiceAxes.m](learningChoiceAxes/fn_plotLearningChoiceAxes.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L7
cfg.decoder=validatestring(cfg.decoder,{'lda','svm'});
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L26
assert(sum(W.period=="T2")==cfg.nT2Bins,'learningAxes:Bins','Reprepare data after changing bin settings.');
% L44
features{end+1}=reshape(mean(double(s.neuralRaw(ids,frames,:)),2),numel(ids),[])'; %#ok<AGROW>
% L55
accuracy=nan(nb,2,nr); axesByRepeat=nan(numel(ids),2,nb,nr);
% L88
accuracy(b,taskID,rep)=mean([mean(predicted(y==-1)==-1),mean(predicted(y==1)==1)]);
% L89
direction=mean(directions,2); length=norm(direction);
% L95
cosine=nan(nb,nr);
% L97
for rep=1:nr, cosine(b,rep)=sum(axesByRepeat(:,1,b,rep).*axesByRepeat(:,2,b,rep)); end
% L99
cosine=clipCosine(cosine); angle=acosd(cosine);
% L100
consensus=mean(axesByRepeat,4); consensus=consensus./sqrt(sum(consensus.^2,1));
% L103
directions=reshape(consensus(:,taskID,:),numel(ids),nb);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeLearningChoiceAxes`**, L1: `function [result,figures]=fn_analyzeLearningChoiceAxes(curated,cfg,plotCfg)` — FN_ANALYZELEARNINGCHOICEAXES Per-animal T1/T2 choice axes in overlapping bins. No pseudo-trial pairing or cross-animal axes. Common neuron rows across bins.
  - Operations: L26 `assert(sum(W.period=="T2")==cfg.nT2Bins,'learningAxes:Bins','Reprepare data after changing bin settings.');`; L44 `features{end+1}=reshape(mean(double(s.neuralRaw(ids,frames,:)),2),numel(ids),[])'; %#ok<AGROW>`; L55 `accuracy=nan(nb,2,nr); axesByRepeat=nan(numel(ids),2,nb,nr);`

- **`clipCosine`**, L125: `function x=clipCosine(x)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fill`**, L128: `function s=fill(s,d)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/learningChoiceAxes/fn_fitLearningChoiceDecoder.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/fn_fitLearningChoiceDecoder.m](learningChoiceAxes/fn_fitLearningChoiceDecoder.m).

**Purpose / source contract:**

> FN_FITLEARNINGCHOICEDECODER Training-only scaling; raw-coordinate L -> R axis.
> X is trials x fixed tracked neurons; y is -1 (L), +1 (R).

**Inputs → outputs (MATLAB signature):**

```matlab
function model=fn_fitLearningChoiceDecoder(X,y,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `fitcsvm`: scikit-learn linear SVC (match scaling and weights).

**Analysis / mathematics:**

- SVM fit: linear decision score wᵀx + b when a linear kernel is selected; reproduce kernel, C, class weights and training-only standardization.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L4
offset=mean(X,1); scale=std(X,0,1); scale(scale<1e-12)=1;
% L7
classifier=fitcsvm(Z,y,'KernelFunction','linear','BoxConstraint',cfg.svmBoxConstraint, ...
% L9
w=classifier.Beta; bias=classifier.Bias;
% L12
muL=mean(left,1); muR=mean(right,1);
% L13
variance=((size(left,1)-1)*var(left,0,1)+(size(right,1)-1)*var(right,0,1)) ...
% L15
ridge=cfg.ldaRidge*max(mean(variance),eps);
% L16
w=((muR-muL)./(variance+ridge))'; bias=-(muR+muL)*w/2;
% L19
if norm(raw)>0, axis=raw/norm(raw); else, axis=nan(size(raw)); end
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_fitLearningChoiceDecoder`**, L1: `function model=fn_fitLearningChoiceDecoder(X,y,cfg)` — FN_FITLEARNINGCHOICEDECODER Training-only scaling; raw-coordinate L -> R axis. X is trials x fixed tracked neurons; y is -1 (L), +1 (R).
  - Operations: L4 `offset=mean(X,1); scale=std(X,0,1); scale(scale<1e-12)=1;`; L7 `classifier=fitcsvm(Z,y,'KernelFunction','linear','BoxConstraint',cfg.svmBoxConstraint, ...`; L9 `w=classifier.Beta; bias=classifier.Bias;`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/learningChoiceAxes/fn_learningChoiceAxesConfig.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/fn_learningChoiceAxesConfig.m](learningChoiceAxes/fn_learningChoiceAxesConfig.m).

**Purpose / source contract:**

> FN_LEARNINGCHOICEAXESCONFIG Trial-order learning bins; per-animal fixed cells.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg,selectionCfg]=fn_learningChoiceAxesConfig()
```

**Direct named dependencies:** [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.nT2Bins=10;
% L4
cfg.windowWidthChunks=2;       % Centers one chunk apart; width 2 -> 50% overlap.
% L5
cfg.t2AnchorLabel='T2E'; cfg.intAnchorLabel='Int';
% L6
cfg.preTrainingLabel='T1L';
% L7
cfg.dayLabels=["T1L","T2E","T2M","T2L","T1R","Int"];
% L8
cfg.decoder='lda';            % 'lda' (regularized diagonal LDA) or linear 'svm'.
% L9
cfg.choiceOffsets=-3:-1;      % Same 200 ms strictly pre-choice window at 15 Hz.
% L10
cfg.frameRate=15;
% L11
cfg.folds=5; cfg.repeats=5; cfg.minTrialsPerClass=10;
% L12
cfg.ldaRidge=1e-3; cfg.svmBoxConstraint=1;
% L13
cfg.seed=1; cfg.verbose=true;
% L14
plotCfg.makePlot=true; plotCfg.visible=true; plotCfg.savePath='';
% L15
plotCfg.prefix='learningChoiceAxes';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_learningChoiceAxesConfig`**, L1: `function [cfg,plotCfg,selectionCfg]=fn_learningChoiceAxesConfig()` — FN_LEARNINGCHOICEAXESCONFIG Trial-order learning bins; per-animal fixed cells.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/learningChoiceAxes/fn_learningTrialWindows.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/fn_learningTrialWindows.m](learningChoiceAxes/fn_learningTrialWindows.m).

**Purpose / source contract:**

> FN_LEARNINGTRIALWINDOWS Define anchors BEFORE behavioral/session filtering.
> TrialInfo row order is the behavioral clock; no compression of excluded trials.

**Inputs → outputs (MATLAB signature):**

```matlab
function plan=fn_learningTrialWindows(T,cfg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_learningTrialWindows`**, L1: `function plan=fn_learningTrialWindows(T,cfg)` — FN_LEARNINGTRIALWINDOWS Define anchors BEFORE behavioral/session filtering. TrialInfo row order is the behavioral clock; no compression of excluded trials.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/learningChoiceAxes/fn_plotLearningChoiceAxes.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/fn_plotLearningChoiceAxes.m](learningChoiceAxes/fn_plotLearningChoiceAxes.m).

**Purpose / source contract:**

> FN_PLOTLEARNINGCHOICEAXES Group SEM uses animals; individual SEM uses repeats.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files]=fn_plotLearningChoiceAxes(result,p)
```

**Direct named dependencies:** [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L5
acc=nan(n,2,na); cosine=nan(n,na); drift=acc; rows=cell(na,1);
% L26
[mu,se]=stats(reshape(acc(:,task,:),n,na)); band(ax,mu,se,colors(task,:),"T"+task);
% L33
[mu,se]=stats(reshape(drift(:,task,:),n,na)); band(ax,mu,se,colors(task,:),"T"+task);
% L36
ax=nexttile(layout); stairs(ax,1:n,sum(isfinite(cosine),2),'k','LineWidth',1.5);
% L95
n=sum(isfinite(X),2); mu=mean(X,2,'omitnan'); se=std(X,0,2,'omitnan')./sqrt(n); se(n<2)=NaN;
```

**File / serialization boundaries:**

- L59: `writetable(vertcat(rows{:}),fullfile(p.savePath,[p.prefix '_summary.csv']));`
- L78: `exportgraphics(fig,[stem '.png'],'Resolution',150); savefig(fig,[stem '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotLearningChoiceAxes`**, L1: `function [figures,files]=fn_plotLearningChoiceAxes(result,p)` — FN_PLOTLEARNINGCHOICEAXES Group SEM uses animals; individual SEM uses repeats.
  - Operations: L5 `acc=nan(n,2,na); cosine=nan(n,na); drift=acc; rows=cell(na,1);`; L26 `[mu,se]=stats(reshape(acc(:,task,:),n,na)); band(ax,mu,se,colors(task,:),"T"+task);`; L33 `[mu,se]=stats(reshape(drift(:,task,:),n,na)); band(ax,mu,se,colors(task,:),"T"+task);`

- **`decorate`**, L61: `function decorate(ax,nb)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`finish`**, L74: `function finish(fig,key)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`band`**, L84: `function band(ax,mu,se,color,label)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`stats`**, L94: `function [mu,se]=stats(X)`
  - Operations: L95 `n=sum(isfinite(X),2); mu=mean(X,2,'omitnan'); se=std(X,0,2,'omitnan')./sqrt(n); se(n<2)=NaN;`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/learningChoiceAxes/fn_prepareLearningChoiceData.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/fn_prepareLearningChoiceData.m](learningChoiceAxes/fn_prepareLearningChoiceData.m).

**Purpose / source contract:**

> FN_PREPARELEARNINGCHOICEDATA One tracking selection across the entire timeline.

**Inputs → outputs (MATLAB signature):**

```matlab
function [curated,plan]=fn_prepareLearningChoiceData(trialInfo,sessionInfoBeh,neuralSource,selectionCfg,cfg)
```

**Direct named dependencies:** [analysis/learningChoiceAxes/fn_learningTrialWindows.m](learningChoiceAxes/fn_learningTrialWindows.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [organizer/trialCuration/helper/fn_selectTrialsByCondition.m](../organizer/trialCuration/helper/fn_selectTrialsByCondition.m); [organizer/trialCuration/helper/fn_trialCondition.m](../organizer/trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareLearningChoiceData`**, L1: `function [curated,plan]=fn_prepareLearningChoiceData(trialInfo,sessionInfoBeh,neuralSource,selectionCfg,cfg)` — FN_PREPARELEARNINGCHOICEDATA One tracking selection across the entire timeline.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/learningChoiceAxes/tests/testLearningChoiceAxes.m`

**Role:** function. **Source:** [analysis/learningChoiceAxes/tests/testLearningChoiceAxes.m](learningChoiceAxes/tests/testLearningChoiceAxes.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testLearningChoiceAxes
```

**Direct named dependencies:** [analysis/learningChoiceAxes/fn_analyzeLearningChoiceAxes.m](learningChoiceAxes/fn_analyzeLearningChoiceAxes.m); [analysis/learningChoiceAxes/fn_fitLearningChoiceDecoder.m](learningChoiceAxes/fn_fitLearningChoiceDecoder.m); [analysis/learningChoiceAxes/fn_learningChoiceAxesConfig.m](learningChoiceAxes/fn_learningChoiceAxesConfig.m); [analysis/learningChoiceAxes/fn_plotLearningChoiceAxes.m](learningChoiceAxes/fn_plotLearningChoiceAxes.m); [analysis/learningChoiceAxes/fn_prepareLearningChoiceData.m](learningChoiceAxes/fn_prepareLearningChoiceData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L51
cfg.decoder=decoder; m=fn_fitLearningChoiceDecoder(X,y,cfg);
% L103
cfg.minTrialsPerClass=4; cfg.verbose=false; p.makePlot=false;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L17
verifyEqual(t,p.chunkWidthTrials,40); verifyEqual(t,sum(p.windows.period=="T2"),4);
% L18
verifyEqual(t,sum(p.windows.period=="Int"),3);
% L30
verifyLessThan(t,mean(r.cosine(1:4)),.4);
% L31
verifyGreaterThan(t,mean(r.cosine(5:end)),.7);
% L33
verifyEqual(t,r.accuracySEM,std(r.accuracyByRepeat,0,3)/sqrt(2),'AbsTol',1e-12);
% L38
verifyEqual(t,sum(y==1),sum(y==2)); verifyEqual(t,numel(unique(rows)),numel(rows));
% L47
verifyLessThan(t,mean(r.animals{1}.cosine(1:4)),.5);
% L48
verifyGreaterThan(t,mean(r.animals{1}.cosine(5:end)),.6);
% L52
verifyEqual(t,norm(m.axis),1,'AbsTol',1e-12);
% L53
verifyGreaterThan(t,mean(X(y==1,:)*m.weights)-mean(X(y==-1,:)*m.weights),0);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testLearningChoiceAxes`**, L1: `function tests=testLearningChoiceAxes`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testAnchorsAndWindows`**, L14: `function testAnchorsAndWindows(t)`
  - Operations: L17 `verifyEqual(t,p.chunkWidthTrials,40); verifyEqual(t,sum(p.windows.period=="T2"),4);`; L18 `verifyEqual(t,sum(p.windows.period=="Int"),3);`

- **`testFixedCellsAccuracyAndAngle`**, L26: `function testFixedCellsAccuracyAndAngle(t)`
  - Operations: L30 `verifyLessThan(t,mean(r.cosine(1:4)),.4);`; L31 `verifyGreaterThan(t,mean(r.cosine(5:end)),.7);`; L33 `verifyEqual(t,r.accuracySEM,std(r.accuracyByRepeat,0,3)/sqrt(2),'AbsTol',1e-12);`

- **`testSVMAndRawCoordinateWeights`**, L43: `function testSVMAndRawCoordinateWeights(t)`
  - Operations: L47 `verifyLessThan(t,mean(r.animals{1}.cosine(1:4)),.5);`; L48 `verifyGreaterThan(t,mean(r.animals{1}.cosine(5:end)),.6);`; L52 `verifyEqual(t,norm(m.axis),1,'AbsTol',1e-12);`

- **`testCompositeMatchesChoiceDecoder`**, L56: `function testCompositeMatchesChoiceDecoder(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMissingTrialsDoNotShiftWindows`**, L65: `function testMissingTrialsDoNotShiftWindows(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPlotsAndExport`**, L80: `function testPlotsAndExport(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testBinningChangeRequiresPreparation`**, L87: `function testBinningChangeRequiresPreparation(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testNonfiniteTrialAndSourceClock`**, L91: `function testNonfiniteTrialAndSourceClock(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L101: `function [T,S,cfg,sc,p]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits.

### `analysis/learningProgressionEmbedding/example_learningProgressionEmbedding.m`

**Role:** MATLAB script. **Source:** [analysis/learningProgressionEmbedding/example_learningProgressionEmbedding.m](learningProgressionEmbedding/example_learningProgressionEmbedding.m).

**Purpose / source contract:**

> Use already loaded intAct, intNames, allTrialsel, and animals.
> Default example: four rows ordered S1, S2, S3, S4; columns are animals.
> Keep ALL animal columns. Missing phase cells are allowed; missing required
> progression groups/insufficient bins cause automatic exclusion of that animal.

**Execution sections (source order):**

1. L1: Use already loaded intAct, intNames, allTrialsel, and animals.
2. L25: Select the learning interval and trial types to follow.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m); [analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m](learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L27
cfg.animalLabels=string(animals);
% L28
cfg.learningPeriods=["T1L","T2E"]; % Or "Int", or any subset of phaseOrder.
% L30
cfg.select=struct('task',["T1","T2"]);  % Follow both tasks.
% L32
cfg.trialTypes=[];                       % Or explicit conditions.conditionName entries.
% L33
cfg.responseTypes=[];                    % Optional actual outcome filter: 1 rewarded, 2 probe.
% L34
cfg.groupBy=["stimulus","action","task"];
% L35
cfg.responsePeriods=["stimulus","reward"]; % Or "stimulus" / "reward" alone.
% L36
cfg.eventFrame=31; cfg.stimulusOffsets=1:3; cfg.rewardOffsets=3:4;
% L37
cfg.nBins=30; cfg.overlap=1/3; cfg.minTrialsPerBin=2;
% L38
cfg.normalization='none';                % Or zscore across selected reduced responses.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m`

**Role:** function. **Source:** [analysis/learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m).

**Purpose / source contract:**

> FN_ANALYZELEARNINGPROGRESSIONEMBEDDING Shared UMAP/PCA of selected learning bins.

**Inputs → outputs (MATLAB signature):**

```matlab
function [r,figures]=fn_analyzeLearningProgressionEmbedding(intAct,conditions,cfg,plotCfg,trialInfo)
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m](taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m); [analysis/learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m); [analysis/learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L21
X=double(r.populationVectors); r.pca.mean=mean(X,1); X=X-r.pca.mean;
% L22
[~,S,V]=svd(X,'econ'); latent=diag(S).^2/(size(X,1)-1);
% L24
r.pca.scores=X*r.pca.weights; r.pca.latent=latent(1:nPC); r.pca.totalVariance=sum(latent);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeLearningProgressionEmbedding`**, L1: `function [r,figures]=fn_analyzeLearningProgressionEmbedding(intAct,conditions,cfg,plotCfg,trialInfo)` — FN_ANALYZELEARNINGPROGRESSIONEMBEDDING Shared UMAP/PCA of selected learning bins.
  - Operations: L21 `X=double(r.populationVectors); r.pca.mean=mean(X,1); X=X-r.pca.mean;`; L22 `[~,S,V]=svd(X,'econ'); latent=diag(S).^2/(size(X,1)-1);`; L24 `r.pca.scores=X*r.pca.weights; r.pca.latent=latent(1:nPC); r.pca.totalVariance=sum(latent);`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m`

**Role:** function. **Source:** [analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m](learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m).

**Purpose / source contract:**

> FN_LEARNINGPROGRESSIONEMBEDDINGCONFIG Selection, reduction, bins and embedding.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,p]=fn_learningProgressionEmbeddingConfig()
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.phaseOrder=["T1E","T1M","T1L","T2E","T2M","T2L","Int"];
% L4
cfg.learningPeriods=cfg.phaseOrder; % Select any subset; phaseOrder determines chronology.
% L5
cfg.trialTypes=strings(0,1);       % []: all conditionName rows; otherwise select names.
% L6
cfg.select=struct();              % E.g. struct('task',"T2") or struct('stimulus',["S3","S4"]).
% L7
cfg.responseTypes=[];             % []: honor supplied trials; 1: rewarded, 2: probe, -1: incorrect.
% L8
cfg.groupBy=["stimulus","action","task"]; % One progression per unique label combination.
% L9
cfg.responsePeriods=["stimulus","reward"]; % Either one or both; future response layers go here.
% L10
cfg.eventFrame=31;                % Input must be stimulus-aligned dffStim.
% L11
cfg.stimulusOffsets=1:3;
% L12
cfg.rewardOffsets=3:4;            % After CHOICE THRESHOLD, not measured reward delivery.
% L13
cfg.stimulusFrameField='stimulusFrame';
% L14
cfg.choiceFrameField='responseFrame';
% L15
cfg.nBins=30;                     % Equal-progress windows per group per animal.
% L16
cfg.overlap=1/3;                  % 0: disjoint bins; 1/3: overlapping windows.
% L17
cfg.minTrialsPerBin=2;
% L18
cfg.normalization='none';         % 'zscore': pool selected reduced responses, all groups/events.
% L19
cfg.missingAnimal='exclude';      % Exclude if a required GROUP cannot supply all bins.
% L20
cfg.animalLabels=strings(0,1);
% L21
cfg.runUMAP=true;                 % false: prepare and run PCA only.
% L25
p.makePlot=true; p.visible=true; p.savePath=''; p.prefix='learningProgressionEmbedding'; % PNG + FIG exports.
% L26
p.colorBy=["stimulus","action","task","responsePeriod","learningBin"];
% L27
p.connectBins=true; p.pointSize=30; p.showPCA=true;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_learningProgressionEmbeddingConfig`**, L1: `function [cfg,p]=fn_learningProgressionEmbeddingConfig()` — FN_LEARNINGPROGRESSIONEMBEDDINGCONFIG Selection, reduction, bins and embedding.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m`

**Role:** function. **Source:** [analysis/learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m).

**Purpose / source contract:**

> FN_PLOTLEARNINGPROGRESSIONEMBEDDING Recolor a shared embedding and show PCA pairs.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files]=fn_plotLearningProgressionEmbedding(r,p)
```

**Direct named dependencies:** [analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m](learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L9
p.colorBy=string(p.colorBy(:));
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L75
upper(mode),ng,numel(periods),r.cfg.nBins,height(r.neurons),sum(r.animalAudit.included)), ...
```

**File / serialization boundaries:**

- L79: `file=fullfile(p.savePath,[char(p.prefix) '_' mode '.png']); exportgraphics(fig,file,'Resolution',150);`
- L80: `savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotLearningProgressionEmbedding`**, L1: `function [figures,files]=fn_plotLearningProgressionEmbedding(r,p)` — FN_PLOTLEARNINGPROGRESSIONEMBEDDING Recolor a shared embedding and show PCA pairs.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`draw`**, L23: `function [handle,file]=draw(r,p,mode)`
  - Operations: L75 `upper(mode),ng,numel(periods),r.cfg.nBins,height(r.neurons),sum(r.animalAudit.included)), ...`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m`

**Role:** function. **Source:** [analysis/learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m).

**Purpose / source contract:**

> FN_PREPARELEARNINGPROGRESSIONEMBEDDING Filter, order, reduce and bin any learning period.
> activity: condition x animal; each cell neuron x time x trial, dffStim.
> conditions: matching conditionName, stimulus, action, task, plus optional labels.
> trialInfo: matching tables with dayLabel and sourceTrialRow, in exact trial order.

**Inputs → outputs (MATLAB signature):**

```matlab
function [r,meanActivity]=fn_prepareLearningProgressionEmbedding(activity,conditions,cfg,trialInfo)
```

**Direct named dependencies:** [analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m](learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L26
cfg.phaseOrder=uniqueText(cfg.phaseOrder,'phaseOrder');
% L27
cfg.learningPeriods=uniqueText(cfg.learningPeriods,'learningPeriods');
% L29
cfg.groupBy=uniqueText(cfg.groupBy,'groupBy');
% L32
cfg.responsePeriods=uniqueText(cfg.responsePeriods,'responsePeriods');
% L35
cfg.normalization=validatestring(cfg.normalization,{'none','zscore'});
% L36
cfg.missingAnimal=validatestring(cfg.missingAnimal,{'exclude','error'});
% L48
cfg.trialTypes=uniqueText(cfg.trialTypes,'trialTypes');
% L82
cfg.animalLabels=string(cfg.animalLabels(:));
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L134
if validWindow(j,e), values(:,j,e)=mean(double(A(:,frames,source(j))),2); end
% L152
samples=reshape(allZ,nn,[]); mu=mean(samples,2,'omitnan'); scale=std(samples,0,2,'omitnan'); scale(scale==0)=1;
% L171
for ph=1:numel(cfg.phaseOrder), phaseCounts(b,ph)=sum(M.phaseRank(first(b):last(b))==ph); end
% L177
ix=first(b):last(b); good=all(isfinite(V(:,ix,:)),3); n=sum(good,2);
% L180
v=mean(V(:,ix,e),2,'omitnan'); v(n<cfg.minTrialsPerBin)=NaN;
% L186
valid=all(isfinite(values),2); dropped(a)=sum(~valid); nNeurons(a)=sum(valid);
% L190
neurons{a}=table(repmat(a,sum(valid),1),repmat(cfg.animalLabels(a),sum(valid),1),find(valid), ...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareLearningProgressionEmbedding`**, L1: `function [r,meanActivity]=fn_prepareLearningProgressionEmbedding(activity,conditions,cfg,trialInfo)` — FN_PREPARELEARNINGPROGRESSIONEMBEDDING Filter, order, reduce and bin any learning period. activity: condition x animal; each cell neuron x time x trial, dffStim. conditions: matching conditionName, stimulus, action, task, plus optional labels. trialInfo: matching tables with dayLabel and sourceTrialRow, in exact trial order.
  - Operations: L134 `if validWindow(j,e), values(:,j,e)=mean(double(A(:,frames,source(j))),2); end`; L152 `samples=reshape(allZ,nn,[]); mu=mean(samples,2,'omitnan'); scale=std(samples,0,2,'omitnan'); scale(scale==0)=1;`; L171 `for ph=1:numel(cfg.phaseOrder), phaseCounts(b,ph)=sum(M.phaseRank(first(b):last(b))==ph); end`

- **`uniqueText`**, L211: `function x=uniqueText(x,name)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/learningProgressionEmbedding/tests/testLearningProgressionEmbedding.m`

**Role:** function. **Source:** [analysis/learningProgressionEmbedding/tests/testLearningProgressionEmbedding.m](learningProgressionEmbedding/tests/testLearningProgressionEmbedding.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testLearningProgressionEmbedding
```

**Direct named dependencies:** [analysis/learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_analyzeLearningProgressionEmbedding.m); [analysis/learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m](learningProgressionEmbedding/fn_learningProgressionEmbeddingConfig.m); [analysis/learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_plotLearningProgressionEmbedding.m); [analysis/learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m](learningProgressionEmbedding/fn_prepareLearningProgressionEmbedding.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L111
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L33
expected=[expected mean(A{row,a}(:,frames,tr),2)]; %#ok<AGROW>
% L37
verifyEqual(t,r.populationVectors(point,feature),mean(expected,2)','AbsTol',1e-12);
% L78
samples=[samples reshape(mean(A{row,a}(:,5:7,:),2),size(A{row,a},1),[])]; %#ok<AGROW>
% L81
verifyEqual(t,z.normalization.offset{a},mean(samples,2),'AbsTol',1e-12);
% L83
(r.populationVectors(:,ix)-mean(samples,2)')./std(samples,0,2)','AbsTol',1e-12);
% L98
verifyEqual(t,sum(~all(r.trialMap{1,1}.validWindow,2)),1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testLearningProgressionEmbedding`**, L1: `function tests=testLearningProgressionEmbedding`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSelectionChronologyAndExactBinMeans`**, L9: `function testSelectionChronologyAndExactBinMeans(t)`
  - Operations: L33 `expected=[expected mean(A{row,a}(:,frames,tr),2)]; %#ok<AGROW>`; L37 `verifyEqual(t,r.populationVectors(point,feature),mean(expected,2)','AbsTol',1e-12);`

- **`testPhaseTypeAndOutcomeFilters`**, L43: `function testPhaseTypeAndOutcomeFilters(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMissingPhasesGroupsAndNonfiniteNeurons`**, L58: `function testMissingPhasesGroupsAndNonfiniteNeurons(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testResponsePeriodsNormalizationAndDuplicateDetection`**, L70: `function testResponsePeriodsNormalizationAndDuplicateDetection(t)`
  - Operations: L78 `samples=[samples reshape(mean(A{row,a}(:,5:7,:),2),size(A{row,a},1),[])]; %#ok<AGROW>`; L81 `verifyEqual(t,z.normalization.offset{a},mean(samples,2),'AbsTol',1e-12);`; L83 `(r.populationVectors(:,ix)-mean(samples,2)')./std(samples,0,2)','AbsTol',1e-12);`

- **`testOverlapGroupingAndInvalidRewardWindows`**, L90: `function testOverlapGroupingAndInvalidRewardWindows(t)`
  - Operations: L98 `verifyEqual(t,sum(~all(r.trialMap{1,1}.validWindow,2)),1);`

- **`testActualUmapAndExports`**, L101: `function testActualUmapAndExports(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L120: `function [A,C,c,p,T]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m`

**Role:** function. **Source:** [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m](oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [weights, proj, explained] = fn_pcaNeuronEvo(selRespMat)
```

**Direct named dependencies:** [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L4
tempPCA = reshape(selRespMat,nNeuron,nTrials*nPeriod);
% L7
[weights, proj, ~, ~, explained] = pca(tempPCA');
% L9
proj = reshape(proj,nPeriod,nTrials,[]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_pcaNeuronEvo`**, L1: `function [weights, proj, explained] = fn_pcaNeuronEvo(selRespMat)`
  - Operations: L4 `tempPCA = reshape(selRespMat,nNeuron,nTrials*nPeriod);`; L7 `[weights, proj, ~, ~, explained] = pca(tempPCA');`; L9 `proj = reshape(proj,nPeriod,nTrials,[]);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m`

**Role:** function. **Source:** [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m](oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m).

**Purpose / source contract:**

> Project a parsed table T onto given PC weights.
> T: {nPeriods x 1}, each {1x8}, inner: [N x Time x nTrials]
> W: PC weights either as [P*K x R] OR [P x K x R] (P=periods, K=#trialTypes)
> 

**Inputs → outputs (MATLAB signature):**

```matlab
function [T] = fn_projectTableOnWeights(T, W)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L12
temp = reshape(temp,nNeuron,nTime*nTrials);
% L15
tempProj = reshape(tempProj,size(tempProj,1),nTime,nTrials);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_projectTableOnWeights`**, L1: `function [T] = fn_projectTableOnWeights(T, W)` — Project a parsed table T onto given PC weights. T: {nPeriods x 1}, each {1x8}, inner: [N x Time x nTrials] W: PC weights either as [P*K x R] OR [P x K x R] (P=periods, K=#trialTypes)
  - Operations: L12 `temp = reshape(temp,nNeuron,nTime*nTrials);`; L15 `tempProj = reshape(tempProj,size(tempProj,1),nTime,nTrials);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m`

**Role:** function. **Source:** [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m](oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m).

**Purpose / source contract:**

> Reduce a parsed activity table T into [N x P x K] matrices using stim - baseline.
> T is the nested cell array: {nPeriods x 1} each {1x8} with [N x Time x nTrials].
> Optionally: per-trial detrend, global per-neuron z-score (via fn_zscoreTable).
> 
> Name-Value
>   'periodIdx'     : periods to include (default: all existing)
>   'trialTypes'    : trial types to include (default: [1 4 5 8])
>   'stimWindow'    : frames for stimulus window (recommended)
>   'baseWindow'    : frames for baseline window (recommended)
>   'detrendWin'    : [] (default) or scalar frames for movmean per trial
>   'zscoreAll'     : false (default) | true  (calls fn_zscoreTable on the fly)
>   'frameAgg'      : 'sum' (default) | 'mean' (within-window aggregation)
>   'cap'           : d′ cap (default 3)
>   'minTrials'     : min trials for stats (default 3)
>   'dprimeThresh'  : responsiveness threshold on |d′| (default 1)
> 
> Output
>   meanDiff  : [N x P x K] mean over trials of (stim - base)

**Inputs → outputs (MATLAB signature):**

```matlab
function [meanDiff, stdDiff, respMask, dprimeMat, details] = fn_reduceStimByPeriod(T, varargin)
```

**Direct named dependencies:** [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m](oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L26
addParameter(p,'periodIdx',[]);
% L27
addParameter(p,'trialTypes',[1 4 5 8]);
% L28
addParameter(p,'stimWindow',[]);
% L29
addParameter(p,'baseWindow',[]);
% L30
addParameter(p,'detrendWin',[]);
% L31
addParameter(p,'zscoreAll',false);
% L32
addParameter(p,'frameAgg','sum');          % 'sum' | 'mean'
% L33
addParameter(p,'cap',3);
% L34
addParameter(p,'minTrials',3);
% L35
addParameter(p,'dprimeThresh',1);
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L84
if ndims(XS)==2, XS = reshape(XS, size(XS,1), size(XS,2), 1); end
% L85
if ndims(XB)==2, XB = reshape(XB, size(XB,1), size(XB,2), 1); end
% L91
Ssum = squeeze(nanmean(XS, 2));
% L92
Bsum = squeeze(nanmean(XB, 2));
% L99
nS = sum(~isnan(Ssum), 2);  nB = sum(~isnan(Bsum), 2);
% L100
muS = nanmean(Ssum, 2);     muB = nanmean(Bsum, 2);
% L101
sdS = nanstd (Ssum, 0, 2);  sdB = nanstd (Bsum, 0, 2);
% L102
pooled = sqrt(0.5*(sdS.^2 + sdB.^2)) + eps;
% L118
blk = blk - movmean(blk, detrendWinEff, 2, 'omitnan');
% L125
meanDiff(:, ip, ik) = nanmean(D, 2);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_reduceStimByPeriod`**, L1: `function [meanDiff, stdDiff, respMask, dprimeMat, details] = fn_reduceStimByPeriod(T, varargin)` — Reduce a parsed activity table T into [N x P x K] matrices using stim - baseline. T is the nested cell array: {nPeriods x 1} each {1x8} with [N x Time x nTrials]. Optionally: per-trial detrend, global per-neuron z-score (via fn_zscoreTable).
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getWinSums`**, L78: `function [Ssum,Bsum] = getWinSums(blk, stimWin, baseWin)`
  - Operations: L84 `if ndims(XS)==2, XS = reshape(XS, size(XS,1), size(XS,2), 1); end`; L85 `if ndims(XB)==2, XB = reshape(XB, size(XB,1), size(XB,2), 1); end`; L91 `Ssum = squeeze(nanmean(XS, 2));`

- **`dprime_from_SB`**, L98: `function d = dprime_from_SB(Ssum, Bsum, capVal, minTr)`
  - Operations: L99 `nS = sum(~isnan(Ssum), 2);  nB = sum(~isnan(Bsum), 2);`; L100 `muS = nanmean(Ssum, 2);     muB = nanmean(Bsum, 2);`; L101 `sdS = nanstd (Ssum, 0, 2);  sdB = nanstd (Bsum, 0, 2);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_splitTableTrials.m`

**Role:** function. **Source:** [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_splitTableTrials.m](oldAnalysis/analyzeRespByPeriodPCA/fn_splitTableTrials.m).

**Purpose / source contract:**

> Project a parsed table T onto given PC weights.
> T: {nPeriods x 1}, each {1x8}, inner: [N x Time x nTrials]
> W: PC weights either as [P*K x R] OR [P x K x R] (P=periods, K=#trialTypes)
> 

**Inputs → outputs (MATLAB signature):**

```matlab
function [T] = fn_splitTableTrials(T)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L22
temp = reshape(temp,nNeuron,nTime*nTrials);
% L25
tempProj = reshape(tempProj,size(tempProj,1),nTime,nTrials);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_splitTableTrials`**, L1: `function [T] = fn_splitTableTrials(T)` — Project a parsed table T onto given PC weights. T: {nPeriods x 1}, each {1x8}, inner: [N x Time x nTrials] W: PC weights either as [P*K x R] OR [P x K x R] (P=periods, K=#trialTypes)
  - Operations: L22 `temp = reshape(temp,nNeuron,nTime*nTrials);`; L25 `tempProj = reshape(tempProj,size(tempProj,1),nTime,nTrials);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m`

**Role:** function. **Source:** [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m](oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m).

**Purpose / source contract:**

> Z-score each neuron across ALL periods, ALL trial types, ALL time points (and trials).
> Optionally detrend each trial first (moving-average along time).
> 
> Input:
>   T : {nPeriods x 1} each {1x8} with numeric [N x Time x nTrials] (dffStim/dffChoice-like)
> 
> Name-Value:
>   'detrendWin' : [] (default) or scalar frames for movmean per trial BEFORE z-stats
>   'types'      : trial types to include when computing mu/sd (default 1:8)
> 
> Output:
>   Tz    : same structure as T, but (detrended if requested) and z-scored per neuron
>   muAll : [N x 1] per-neuron global mean used
>   sdAll : [N x 1] per-neuron global std used (zeros/NaNs protected → 1)
>   info  : struct with fields N, nPeriods, types, detrendWin

**Inputs → outputs (MATLAB signature):**

```matlab
function [Tz, muAll, sdAll, info] = fn_zscoreTable(T, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L19
addParameter(p,'detrendWin',[]);
% L20
addParameter(p,'types',1:8);
```

**Analysis / mathematics:**

- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L52
blk = blk - movmean(blk, opt.detrendWin, 2, 'omitnan');
% L54
X = reshape(blk, N, []);       % [N x (Time*Trials)]
% L57
sumX  = sumX  + sum(X, 2);
% L58
sumX2 = sumX2 + sum(X.^2, 2);
% L59
cnt   = cnt   + sum(valid, 2);
% L68
varAll(nz) = max(sumX2(nz)./cnt(nz) - muAll(nz).^2, 0);
% L69
sdAll(nz)  = sqrt(varAll(nz));
% L81
blk = blk - movmean(blk, opt.detrendWin, 2, 'omitnan');
% L84
blk = (blk - reshape(muAll,[],1,1)) ./ reshape(sdAll,[],1,1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_zscoreTable`**, L1: `function [Tz, muAll, sdAll, info] = fn_zscoreTable(T, varargin)` — Z-score each neuron across ALL periods, ALL trial types, ALL time points (and trials). Optionally detrend each trial first (moving-average along time). Input:
  - Operations: L52 `blk = blk - movmean(blk, opt.detrendWin, 2, 'omitnan');`; L54 `X = reshape(blk, N, []);       % [N x (Time*Trials)]`; L57 `sumX  = sumX  + sum(X, 2);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m`

**Role:** MATLAB script. **Source:** [analysis/oldAnalysis/analyzeStimResponse/analyzeStimOnly.m](oldAnalysis/analyzeStimResponse/analyzeStimOnly.m).

**Purpose / source contract:**

> load animal data

**Execution sections (source order):**

1. L1: load animal data
2. L4: load animal data
3. L9: load animal data
4. L13: save data for trial type separated info(with spk norm)
5. L21: step 1.1 -- check stimulus and chocie evoked activity
6. L35: regroup the periods, reduce neural response to a matrix over periods, + also reduce neural reponse over trial bins
7. L62: do PCA across periods
8. L75: project weights back to table
9. L80: correlation analysis in T2 
10. L156: location of the PCs
11. L170: find neurons over the full course of learning
12. L187: plot individual plots
13. L202: plot neurons in one period
14. L206: find neuron type
15. L219: plo neural type
16. L225: plot label flow plot
17. L242: plot the expTone in tuning sessino
18. L254: plot the PT in the tuning session
19. L295: step 1.2 -- check stimulus evoked activity
20. L348: step 1.3 -- check high stimulus weight neurons
21. L483: plot RT comparison

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [analysis/taskSpecific/fn_findTaskSelectiveNeuron.m](taskSpecific/fn_findTaskSelectiveNeuron.m); [analysis/oldAnalysis/analyzeTuning/fn_getTuningAni.m](oldAnalysis/analyzeTuning/fn_getTuningAni.m); [analysis/oldAnalysis/clustering/fn_hierarchicalClustering.m](oldAnalysis/clustering/fn_hierarchicalClustering.m); [analysis/oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m](oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m); [ziyiFunction/math/fn_matchScale.m](../../ziyiFunction/math/fn_matchScale.m); [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m](oldAnalysis/analyzeRespByPeriodPCA/fn_pcaNeuronEvo.m); [ziyiFunction/plot/histogram/fn_plotHistLine.m](../../ziyiFunction/plot/histogram/fn_plotHistLine.m); [analysis/oldAnalysis/visualization/fn_plotNeuronByPeriod.m](oldAnalysis/visualization/fn_plotNeuronByPeriod.m); [analysis/oldAnalysis/visualization/fn_plotNeuronOnePeriod.m](oldAnalysis/visualization/fn_plotNeuronOnePeriod.m); [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m](oldAnalysis/analyzeRespByPeriodPCA/fn_projectTableOnWeights.m); [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m](oldAnalysis/analyzeRespByPeriodPCA/fn_reduceStimByPeriod.m); [analysis/oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m](oldAnalysis/analyzeRespByPeriodPCA/fn_zscoreTable.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L57
tempFlagCount = squeeze(sum(sum(respMat.flag(:,:,:),2),3)); figure; histogram(tempFlagCount); xlabel('Total count of significant period'); ylabel('nNeuron')
% L58
tempSel = tempFlagCount>=2; title(['selected neuron of n>=2 is ' int2str(sum(tempSel))])
% L87
tempL_T1 = nanmean(Tz{7}{1}(:,:,:),3); tempL_T1 =  squeeze(tempL_T1(:,22,:) - tempL_T1(:,20,:));
% L88
tempR_T1 = nanmean(Tz{7}{4}(:,:,:),3); tempR_T1 =  squeeze(tempR_T1(:,22,:) - tempR_T1(:,20,:));
% L90
tempR_T2 = smoothdata(tempR_T2,2,'movmean',50); tempCorr = [];
% L92
tempCorr(i) = corr(tempR_T1,tempR_T2(:,i));
% L98
tempL_T2 = smoothdata(tempL_T2,2,'movmean',50); tempCorr = [];
% L100
tempCorr(i) = corr(tempL_T1,tempL_T2(:,i));
% L112
corrVal = nan(2,length(movingBin)-1); acc = nan(1,length(movingBin)-1); bias = nan(1,length(movingBin)-1); corrValT2 = nan(1,length(movingBin)-1);
% L120
if sum(tempBehBin.stimuli==3 & tempBehBin.outcome==1)>4 && sum(tempBehBin.stimuli==4 & tempBehBin.outcome==1)>4
```

**File / serialization boundaries:**

- L20: `save(['C:\Users\zzhu34\Documents\tempdata\' 'zz151_AC' '\' ani.ID '_trialTypeInfo_spkNorm.mat'], 'trialTypeInfo');`
- L33: `save(['C:\Users\zzhu34\Documents\tempdata\' ani.ID '\' ani.ID '_trialTypeInfo.mat'], 'trialTypeInfo','clusterLabel');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`getPeakAct`**, L531: `function [peakF] = getPeakAct(mat,peakFrame,baselineFrame,selFlag)`
  - Operations: L533 `baselineF = squeeze(nanmean(mat(selFlag,baselineFrame,:),2));`; L534 `peakF = squeeze(nanmean(mat(selFlag,peakFrame,:),2));`

- **`plotCorrelation`**, L538: `function [corrMatrix,trialBoundaries] = plotCorrelation(sessionData,sessionLabels)` — analyzeNeuronCorrelation - Concatenate neural activity from multiple sessions, compute neuron correlation, and visualize with percentile-based color scaling. INPUT:
  - Operations: L588 `corrMatrix = corr(concatData); % neurons as variables`; L595 `pLow = prctile(offDiagVals, 10);`; L596 `pHigh = prctile(offDiagVals, 99);`

- **`make_ticks_unique`**, L627: `function adjusted = make_ticks_unique(tickPositions, epsilon)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotTuning`**, L641: `function [selIndexOut] = plotTuning(ani,session, sessionParam,L,R,cellFlag)`
  - Operations: L665 `plot(nanmean(tempL(:,cellFlag{i}),2)); hold on;  plot(nanmean(tempR(:,cellFlag{i}),2));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/analyzeTuning/fn_getTuningAni.m`

**Role:** function. **Source:** [analysis/oldAnalysis/analyzeTuning/fn_getTuningAni.m](oldAnalysis/analyzeTuning/fn_getTuningAni.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [TCout, peakAct,baseAct, peakIndex, peakStd] = fn_getTuningAni(TC,funcParam)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L13
TC = circshift(TC,1-toneOnset,1); % shift 1 on 1st axix so that tone is on frame 1 instead of 0
% L15
TC = smoothdata(TC,1,'movmean',smoothWindow);
% L16
TCpretone = circshift(TC,pretoneFrames,1);
% L24
TC=reshape(TC,nFramesPerTone,nTones,nTrials,nNeuron);
% L25
TCpretone = reshape(TCpretone,nFramesPerTone,nTones,nTrials,nNeuron);
% L35
trialMean = squeeze(nanmean(TCpretone_reorder,3));
% L36
trialMeanTrialTC = reshape(trialMean,[nFramesPerTrial,nNeuron]);
% L37
trialSEM = squeeze(nanstd(TCpretone_reorder,0,3)) ./sqrt(nTrials);
% L39
trialMedianTrialTC = reshape(trialMedian,[nFramesPerTrial,nNeuron]);
% L40
toneMean = squeeze(nanmean(nanmean(TCpretone_reorder,2),3));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getTuningAni`**, L1: `function [TCout, peakAct,baseAct, peakIndex, peakStd] = fn_getTuningAni(TC,funcParam)`
  - Operations: L13 `TC = circshift(TC,1-toneOnset,1); % shift 1 on 1st axix so that tone is on frame 1 instead of 0`; L15 `TC = smoothdata(TC,1,'movmean',smoothWindow);`; L16 `TCpretone = circshift(TC,pretoneFrames,1);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/clustering/fn_hierarchicalClustering.m`

**Role:** function. **Source:** [analysis/oldAnalysis/clustering/fn_hierarchicalClustering.m](oldAnalysis/clustering/fn_hierarchicalClustering.m).

**Purpose / source contract:**

> Perform hierarchical clustering on neural data
> 
> Inputs:
>   X      : [nNeurons x nFeatures] matrix
>   k      : number of clusters to form
>   method : linkage method (e.g., 'ward', 'average', 'single', 'complete') [default: 'ward']
>   metric : distance metric (e.g., 'euclidean', 'cosine', 'correlation') [default: 'euclidean']
> 
> Outputs:
>   labels : cluster labels for each neuron
>   Z      : linkage matrix (for dendrogram plotting)

**Inputs → outputs (MATLAB signature):**

```matlab
function [labels, Z] = fn_hierarchicalClustering(X, k, method, metric)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Clustering: preserve distance metric, feature scaling, cluster-count selection and handling of excluded/nonfinite rows.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_hierarchicalClustering`**, L1: `function [labels, Z] = fn_hierarchicalClustering(X, k, method, metric)` — Perform hierarchical clustering on neural data Inputs:   X      : [nNeurons x nFeatures] matrix
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m`

**Role:** function. **Source:** [analysis/oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m](oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m).

**Purpose / source contract:**

> Find best number of clusters for hierarchical clustering using silhouette score
> Inputs:
>   X       : [n x m] data matrix
>   kRange  : vector of k values to evaluate (e.g., 2:10)
>   method  : linkage method (e.g., 'ward', 'average')
>   metric  : distance metric (e.g., 'euclidean', 'correlation')
> 
> Outputs:
>   bestK       : optimal number of clusters based on max silhouette score
>   allScores   : silhouette scores for each k

**Inputs → outputs (MATLAB signature):**

```matlab
function [bestK, allScores] = fn_hierarchicalClusteringGetK(X, kRange, method, metric)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Clustering: preserve distance metric, feature scaling, cluster-count selection and handling of excluded/nonfinite rows.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L24
allScores(i) = mean(sil);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_hierarchicalClusteringGetK`**, L1: `function [bestK, allScores] = fn_hierarchicalClusteringGetK(X, kRange, method, metric)` — Find best number of clusters for hierarchical clustering using silhouette score Inputs:   X       : [n x m] data matrix   kRange  : vector of k values to evaluate (e.g., 2:10)
  - Operations: L24 `allScores(i) = mean(sil);`

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/clustering/fn_runClustering.m`

**Role:** function. **Source:** [analysis/oldAnalysis/clustering/fn_runClustering.m](oldAnalysis/clustering/fn_runClustering.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function clustering = fn_runClustering(selTrialType, varargin)
```

**Direct named dependencies:** [analysis/oldAnalysis/clustering/fn_hierarchicalClustering.m](oldAnalysis/clustering/fn_hierarchicalClustering.m); [analysis/oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m](oldAnalysis/clustering/fn_hierarchicalClusteringGetK.m); [analysis/oldAnalysis/helper/fn_mapLabels.m](oldAnalysis/helper/fn_mapLabels.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `run_umap`: umap-learn; compare neighborhoods rather than exact coordinate signs.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
addParameter(p, 'projIdx', []);
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- UMAP builds a neighborhood graph and optimizes low-dimensional fuzzy-set cross entropy. Coordinates are descriptive, not explained-variance axes.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L9
selTrialType = cellfun(@(x)(nanmean(x,3)), selTrialType, 'UniformOutput', false);
% L14
rawMatrix = double(reshape(rawMatrix, size(rawMatrix, 1), []));
% L28
[reducedData_umap, ~, ~] = run_umap(outmatClean, ...
% L57
plot(squeeze(nanmean(nanmean(tempPlot(labelsClean==i, :, :), 1),3)),...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_runClustering`**, L1: `function clustering = fn_runClustering(selTrialType, varargin)`
  - Operations: L9 `selTrialType = cellfun(@(x)(nanmean(x,3)), selTrialType, 'UniformOutput', false);`; L14 `rawMatrix = double(reshape(rawMatrix, size(rawMatrix, 1), []));`; L28 `[reducedData_umap, ~, ~] = run_umap(outmatClean, ...`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/clustering/fn_spectralClustering.m`

**Role:** function. **Source:** [analysis/oldAnalysis/clustering/fn_spectralClustering.m](oldAnalysis/clustering/fn_spectralClustering.m).

**Purpose / source contract:**

> Spectral clustering on neural data using similarity graph
> Inputs:
>   X       : [nNeurons x nFeatures] activity matrix
>   maxK    : (optional) max number of clusters to try (default = 10)
>   method  : (optional) 'eigengap' or 'silhouette' (default = 'eigengap')
> 
> Outputs:
>   labels  : [nNeurons x 1] cluster assignments
>   k_opt   : optimal number of clusters selected

**Inputs → outputs (MATLAB signature):**

```matlab
function [labels, k_opt] = fn_spectralClustering(X, maxK, method)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Eigenproblem: A v = λ v (or a generalized eigenproblem); preserve matrix symmetry, eigenvalue ordering and sign conventions.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Clustering: preserve distance metric, feature scaling, cluster-count selection and handling of excluded/nonfinite rows.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
sigma = mean(pdist(X));  % or choose fixed sigma
% L20
W = exp(-D.^2 / (2 * sigma^2));  % RBF kernel similarity
% L23
Dmat = diag(sum(W,2));
% L28
[eigVecs, eigVals] = eig(Lsym);
% L44
sils(k) = mean(silhouette(V, labels));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_spectralClustering`**, L1: `function [labels, k_opt] = fn_spectralClustering(X, maxK, method)` — Spectral clustering on neural data using similarity graph Inputs:   X       : [nNeurons x nFeatures] activity matrix   maxK    : (optional) max number of clusters to try (default = 10)
  - Operations: L18 `sigma = mean(pdist(X));  % or choose fixed sigma`; L20 `W = exp(-D.^2 / (2 * sigma^2));  % RBF kernel similarity`; L23 `Dmat = diag(sum(W,2));`

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/clustering/multiDay_dimReduction.m`

**Role:** MATLAB script. **Source:** [analysis/oldAnalysis/clustering/multiDay_dimReduction.m](oldAnalysis/clustering/multiDay_dimReduction.m).

**Purpose / source contract:**

> load animal data

**Execution sections (source order):**

1. L1: load animal data
2. L7: load animal data
3. L11: load animal data
4. L15: load animal data
5. L19: step 1.0 -- do two-step clustering, this help us select 
6. L23: step 1.1 -- check stimulus evoked activity
7. L32: step 2.1 -- plot umap and spatial location of cluster
8. L64: 2.2 -- Plot task 1 activity between clusters, using imagesc
9. L90: 2.3 -- Plot task 1 activity between clusters, using plot mean
10. L134: step 1.3 -- check location of clustered neurons
11. L179: check dPCA
12. L204: do pls-da
13. L223: do pls-da across days
14. L256: look at pls-da weights
15. L354: do PCA
16. L370: all functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [analysis/oldAnalysis/clustering/fn_runClustering.m](oldAnalysis/clustering/fn_runClustering.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L57
tempAct = cellfun(@(x)(nanmean(x{1},3)+nanmean(x{4},3)), trialTypeInfoStim.dffStim,'UniformOutput',false);
% L59
imagesc(tempAct{3}(clusterLabel==1,:)); clim([0 prctile(tempAct{4}(:),99)]);
% L62
imagesc(tempAct{3}(clusterLabel==2,:)); clim([0 prctile(tempAct{4}(:),99)])
% L71
selAct = cellfun(@(x)(nanmean(x,3)),selAct,'UniformOutput',false); selAct = fn_cell2mat(selAct,3);% take only task 1 trial types
% L74
tempRT = nanmean(trialTypeInfoChoice.behSelTrialType{selDay(i)}{j}.RT);
% L78
plot(nanmean(selAct(clusterLabel==k,:,j),1),'Color',matlabColors(k),'LineWidth',1.5);
% L97
selAct = cellfun(@(x)(nanmean(x,3)),selAct,'UniformOutput',false); selAct = fn_cell2mat(selAct,3);% take only task 1 trial types
% L101
plot(nanmean(selAct(clusterLabel==k,:,j+4),1),'Color',matlabColors(k)); hold on;
% L117
selActAvg = squeeze(nanmean(nanmean(selAct,1),3));
% L119
selWheelAvg = nanmean(selWheel,2);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`organizeDataInDay`**, L372: `function outmat = organizeDataInDay(matCell,daySel)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`organizeDataMultiDay`**, L376: `function [outmat,outmatLabel,dayLabel] = organizeDataMultiDay(matCell,daySel)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selTrialType`**, L387: `function [selmat,selFlag] = selTrialType(inmat, inbeh, stim, choice)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`runPLSDA`**, L408: `function [Xscores, XL, PCTVAR, Xproj, XL_tensor] = runPLSDA(data, labels, nComponents)` — RUNPLSDA - Perform PLS-DA on neural data (neurons × time × trials) Inputs:   - data: [neurons × time × trials] neural activity
  - Operations: L424 `X = reshape(data, nNeurons * nTime, nTrials)';  % [trials × features]`; L436 `XL_tensor = reshape(XL, nNeurons, nTime, nComponents);`; L444 `Xproj(c,:,i) = sum(trialData .* weights, 1);  % weighted sum across neurons`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/decoding/fn_runPLSDA.m`

**Role:** MATLAB script. **Source:** [analysis/oldAnalysis/decoding/fn_runPLSDA.m](oldAnalysis/decoding/fn_runPLSDA.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/oldAnalysis/decoding/runDecoder.m`

**Role:** function. **Source:** [analysis/oldAnalysis/decoding/runDecoder.m](oldAnalysis/decoding/runDecoder.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [neuronW,neuronAcc,tempAccShuf] = runDecoder(data1,data2,subSample)
```

**Direct named dependencies:** [ziyiFunction/analysis/fn_runDecoder.m](../../ziyiFunction/analysis/fn_runDecoder.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L11
tempS1a1 = smoothdata(data1{i},2,'movmean',1);
% L12
tempS2a2 = smoothdata(data2{i},2,'movmean',1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`runDecoder`**, L1: `function [neuronW,neuronAcc,tempAccShuf] = runDecoder(data1,data2,subSample)`
  - Operations: L11 `tempS1a1 = smoothdata(data1{i},2,'movmean',1);`; L12 `tempS2a2 = smoothdata(data2{i},2,'movmean',1);`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/oldAnalysis/fn_plotPSTH.m`

**Role:** function. **Source:** [analysis/oldAnalysis/fn_plotPSTH.m](oldAnalysis/fn_plotPSTH.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function sortIdx = fn_plotPSTH(dffStim,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L4
p.KeepUnmatched = true;
% L5
p.addParameter('sortIdx', 1:size(dffStim,1));
% L6
p.addParameter('sortSelIdx', 1:size(dffStim,2));
% L7
p.addParameter('selFlag', true(1,size(dffStim,3)));
% L8
p.addParameter('xaxis', 1:size(dffStim,2));
% L9
p.addParameter('yaxis', 1:size(dffStim,1));
% L10
p.addParameter('xlim', []);
% L11
p.addParameter('title', []);
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L15
temp = nanmean(nanmean(dffStim(:,p.Results.sortSelIdx,p.Results.selFlag),3),2);
% L22
tempPSTH = nanmean(dffStim(sortIdx,:,p.Results.selFlag),3);
% L25
clim([prctile(tempPSTH(:),1.5), prctile(tempPSTH(:),98.5)]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotPSTH`**, L1: `function sortIdx = fn_plotPSTH(dffStim,varargin)`
  - Operations: L15 `temp = nanmean(nanmean(dffStim(:,p.Results.sortSelIdx,p.Results.selFlag),3),2);`; L22 `tempPSTH = nanmean(dffStim(sortIdx,:,p.Results.selFlag),3);`; L25 `clim([prctile(tempPSTH(:),1.5), prctile(tempPSTH(:),98.5)]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/fn_plotPSTHmean.m`

**Role:** function. **Source:** [analysis/oldAnalysis/fn_plotPSTHmean.m](oldAnalysis/fn_plotPSTHmean.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotPSTHmean(dffStim,varargin)
```

**Direct named dependencies:** [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L4
p.KeepUnmatched = true;
% L5
p.addParameter('sortIdx', 1:size(dffStim,1));
% L6
p.addParameter('selFlag', true(1,size(dffStim,3)));
% L7
p.addParameter('xaxis', 1:size(dffStim,2));
% L8
p.addParameter('yaxis', 1:size(dffStim,1));
% L9
p.addParameter('xlim', []);
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L12
tempPSTH = nanmean(dffStim(p.Results.sortIdx,:,p.Results.selFlag),3);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotPSTHmean`**, L1: `function fn_plotPSTHmean(dffStim,varargin)`
  - Operations: L12 `tempPSTH = nanmean(dffStim(p.Results.sortIdx,:,p.Results.selFlag),3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/oldAnalysis/GLM/analyzeRegressorWeights.m`

**Role:** MATLAB script. **Source:** [analysis/oldAnalysis/GLM/analyzeRegressorWeights.m](oldAnalysis/GLM/analyzeRegressorWeights.m).

**Purpose / source contract:**

> 

**Execution sections (source order):**

1. L21: plot the regressor weights by cluster

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L9
avgParam = cellfun(@(x)(nanmean(regParam(:,x),2)),regressorAvgIdx,'UniformOutput',false);
% L30
avgParam = cellfun(@(x)(nanmean(regParam(:,x),2)),regressorAvgIdx,'UniformOutput',false);
```

**File / serialization boundaries:**

- L6: `load(['GLMFit_day' int2str(i) '.mat'])`
- L24: `load(['GLMFit_day' int2str(i) '.mat'])`
- L44: `load(['GLMFit_day' int2str(i) '.mat']);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/GLM/fn_buildGLM.m`

**Role:** MATLAB script. **Source:** [analysis/oldAnalysis/GLM/fn_buildGLM.m](oldAnalysis/GLM/fn_buildGLM.m).

**Purpose / source contract:**

> chunk days and select time

**Execution sections (source order):**

1. L1: chunk days and select time 

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/oldAnalysis/helper/fn_analyzeTaskTransition.m`

**Role:** function. **Source:** [analysis/oldAnalysis/helper/fn_analyzeTaskTransition.m](oldAnalysis/helper/fn_analyzeTaskTransition.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function data = fn_analyzeTaskTransition(data,ops,plotFlag)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/math/fn_nansem.m](../../ziyiFunction/math/fn_nansem.m); [analysis/oldAnalysis/fn_plotPSTH.m](oldAnalysis/fn_plotPSTH.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L11
subplot(2,3,2);hold on; bar(cellfun(@(x)(sum(x<1/3)),responseTime)); title('trials with 1 note')
% L12
subplot(2,3,3);hold on; bar(cellfun(@(x)(sum(x<2/3 & x>=1/3)),responseTime)); title('trials with 2 notes')
% L13
subplot(2,3,4);hold on; bar(cellfun(@(x)(sum(x<1 & x>=2/3)),responseTime)); title('trials with 3 notes')
% L14
subplot(2,3,5);hold on; bar(cellfun(@(x,y)(sum(x>1 & y~=1)),responseTime,miss)); title('trials with more than 3 notes')
% L15
subplot(2,3,6);hold on; bar(cellfun(@(y)(sum(y==1)),miss)); title('miss trials');
% L79
[~, sortIdx] = sort(nanmean(nanmean(data.dffStimList{align2Session}(:,toneIdx,oneNoteFlag{align2Session}),3),2),'descend');
% L84
fn_plotPSTH(nanmean(data.dffStimList{k}(:,1:xFrameLim,oneNoteFlag{k}),3),'sortIdx', sortIdx,'xlim',[-2 5],'xaxis',xAxisStim);            subplot_tight(2,nDays,k+nDays,[0.04 0.02]);
% L85
fn_plotPSTH(nanmean(data.dffStimList{k}(:,1:xFrameLim,twoNoteFlag{k}),3),'sortIdx', sortIdx,'xlim',[-2 5],'xaxis',xAxisStim);
% L97
tempImg = nanmean(data.dffStimList{i},3); if i==1; tempAxis = prctile(tempImg(:),95); end
% L98
imagesc(nanmean(data.dffStimList{i},3)); xlim([0 100]); clim([-tempAxis tempAxis])
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeTaskTransition`**, L1: `function data = fn_analyzeTaskTransition(data,ops,plotFlag)`
  - Operations: L11 `subplot(2,3,2);hold on; bar(cellfun(@(x)(sum(x<1/3)),responseTime)); title('trials with 1 note')`; L12 `subplot(2,3,3);hold on; bar(cellfun(@(x)(sum(x<2/3 & x>=1/3)),responseTime)); title('trials with 2 notes')`; L13 `subplot(2,3,4);hold on; bar(cellfun(@(x)(sum(x<1 & x>=2/3)),responseTime)); title('trials with 3 notes')`

- **`alignPlotPSTH`**, L68: `function [actCell1,actCell2,actCell3] = alignPlotPSTH(align2Session,stimulus,choice,plotFlag)`
  - Operations: L79 `[~, sortIdx] = sort(nanmean(nanmean(data.dffStimList{align2Session}(:,toneIdx,oneNoteFlag{align2Session}),3),2),'descend');`; L84 `fn_plotPSTH(nanmean(data.dffStimList{k}(:,1:xFrameLim,oneNoteFlag{k}),3),'sortIdx', sortIdx,'xlim',[-2 5],'xaxis',xAxisStim);            subplot_tight(2,nDays,k+nDays,[0.04 0.02]);`; L85 `fn_plotPSTH(nanmean(data.dffStimList{k}(:,1:xFrameLim,twoNoteFlag{k}),3),'sortIdx', sortIdx,'xlim',[-2 5],'xaxis',xAxisStim);`

- **`plotPSTH_allTrial`**, L92: `function plotPSTH_allTrial()`
  - Operations: L97 `tempImg = nanmean(data.dffStimList{i},3); if i==1; tempAxis = prctile(tempImg(:),95); end`; L98 `imagesc(nanmean(data.dffStimList{i},3)); xlim([0 100]); clim([-tempAxis tempAxis])`; L107 `tempImg = nanmean(data.dffChoiceList{i},3); if i==1; tempAxis = prctile(tempImg(:),95); end`

- **`alignPlotPSTH`**, L118: `function actCell = alignPlotPSTH(nDays,toneIdx,align2Session,data,selFlag)`
  - Operations: L120 `[~, sortIdx] = sort(nanmean(nanmean(data.dffStimActive{align2Session}(:,toneIdx,selFlag{align2Session}),3),2),'descend');`; L124 `fn_plotPSTH(nanmean(data.dffStimActive{i}(:,:,selFlag{i}),3),'sortIdx', sortIdx,'xlim',[-2 6],'xaxis',xdata);`; L125 `actCell{i}= squeeze(nanmean(data.dffStimActive{i}(:,toneIdx,selFlag{i}),2));`

- **`testCorrelation`**, L131: `function corrMat=testCorrelation(actCell,align2Session)`
  - Operations: L139 `tempAlignIdx = randperm(size(actCellalign,2)); tempAlign = nanmean(actCellalign(:,tempAlignIdx(1:selTrial)),2);`; L140 `tempAlignIdx = randperm(size(actCellpre,2)); corrMat(1,i) = corr(tempAlign,nanmean(actCellpre(:,tempAlignIdx(1:selTrial)),2));`; L141 `tempAlignIdx = randperm(size(actCellalign,2)); corrMat(2,i) = corr(tempAlign,nanmean(actCellalign(:,tempAlignIdx(1:selTrial)),2));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/helper/fn_loadBehNeuroData.m`

**Role:** function. **Source:** [analysis/oldAnalysis/helper/fn_loadBehNeuroData.m](oldAnalysis/helper/fn_loadBehNeuroData.m).

**Purpose / source contract:**

> load the data

**Inputs → outputs (MATLAB signature):**

```matlab
function [data, beh, behOps,Fops]= fn_loadBehNeuroData(behOps)
```

**Direct named dependencies:** [analysis/oldAnalysis/helper/fn_loadData.m](oldAnalysis/helper/fn_loadData.m); [organizer/object_organzier/fn_parseTrial.m](../organizer/object_organzier/fn_parseTrial.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_loadBehNeuroData`**, L1: `function [data, beh, behOps,Fops]= fn_loadBehNeuroData(behOps)` — load the data
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/oldAnalysis/helper/fn_loadData.m`

**Role:** function. **Source:** [analysis/oldAnalysis/helper/fn_loadData.m](oldAnalysis/helper/fn_loadData.m).

**Purpose / source contract:**

> 0.1 -- load F data
> area = 'PPC';
> datapath = ['D:\zz142\committee\110423_111223\green_' area '\suite2p_110623_111223\plane0'];

**Inputs → outputs (MATLAB signature):**

```matlab
function [F, beh, Fops,behOps] = fn_loadData(behOps)
```

**Direct named dependencies:** [behavior/helper/fn_getBehav.m](../behavior/helper/fn_getBehav.m); [helper_function/fn_mmddyy2yyyymmdd.m](../helper_function/fn_mmddyy2yyyymmdd.m); [ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m](../../ziyiFunction/npy-matlab-master/npy-matlab/readNPY.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L7: `data = load([behOps.Fpath filesep 'Fall.mat']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_loadData`**, L1: `function [F, beh, Fops,behOps] = fn_loadData(behOps)` — 0.1 -- load F data area = 'PPC'; datapath = ['D:\zz142\committee\110423_111223\green_' area '\suite2p_110623_111223\plane0'];
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/oldAnalysis/helper/fn_mapLabels.m`

**Role:** function. **Source:** [analysis/oldAnalysis/helper/fn_mapLabels.m](oldAnalysis/helper/fn_mapLabels.m).

**Purpose / source contract:**

> FN_EXPANDLABELS Maps labels from a subset back to the original population size.
> 
> USAGE:
>   labelsFull = fn_expandLabels(labelsSub, mask, 0)
> 
> INPUTS:
>   labelsSub    - Vector of labels (size: [sum(mask) x 1])
>   mask         - Logical mask used to subset the data (size: [TotalNeurons x 1])
>   defaultValue - Value to assign to neurons that were masked out (default: 0)

**Inputs → outputs (MATLAB signature):**

```matlab
function labelsFull = fn_mapLabels(labelsSub, mask, defaultValue)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_mapLabels`**, L1: `function labelsFull = fn_mapLabels(labelsSub, mask, defaultValue)` — FN_EXPANDLABELS Maps labels from a subset back to the original population size. USAGE:   labelsFull = fn_expandLabels(labelsSub, mask, 0)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/oldAnalysis/visualization/fn_plotNeuronByPeriod.m`

**Role:** function. **Source:** [analysis/oldAnalysis/visualization/fn_plotNeuronByPeriod.m](oldAnalysis/visualization/fn_plotNeuronByPeriod.m).

**Purpose / source contract:**

> Plot a given neuron's (or group's) mean activity (±SEM) over periods, by tasks.
> Top row: Task 1 ([1 4]); Bottom row: Task 2 ([5 8]).
> If neuronIdx is a vector/logical, plot group mean ± SEM across neurons.
> 
> Name-Value:
>   'alignVar'         : 'dffStim' (default) or 'dffChoice')
>   'periodIdx'        : vector of periods to show (default: all)
>   'timeWindow'       : frame indices to plot (default: all)
>   'frameRate'        : Hz for x-axis in seconds (default: 15)
>   'stimFrame'        : frame index of stimulus within trial (default: 20)
>   'smoothWin'        : movmean window (frames). 0/1 disables (default: 1)
>   'colors'           : 2×3 RGB for the two curves (default: lines(2))
>   'yLim'             : [ymin ymax] (manual override; applies to all subplots)
>   'sameAxis'         : true to use the same y-limits for both tasks (default: false)
>   'padFrac'          : fraction padding added to auto y-lims (default: 0.05)
>   'useSEMInYLim'     : include ±SEM in auto limits (default: true)
>   'zscore'           : true to z-score each neuron per period (per trial-type) before averaging (default: false)
>   'plotMode'         : 'task' (default) or 'compareTask'. compareTask plots

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotNeuronByPeriod(T, neuronIdx, varargin)
```

**Direct named dependencies:** [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L24
addParameter(p,'alignVar','dffStim');
% L25
addParameter(p,'periodIdx',[]);
% L26
addParameter(p,'timeWindow',[]);
% L27
addParameter(p,'frameRate',15);
% L28
addParameter(p,'stimFrame',20);
% L29
addParameter(p,'smoothWin',1);
% L30
addParameter(p,'colors',[]);
% L31
addParameter(p,'yLim',[]);
% L32
addParameter(p,'sameAxis',false);
% L33
addParameter(p,'padFrac',0.05);
% L34
addParameter(p,'useSEMInYLim',true);
% L35
addParameter(p,'zscore',false);                 % <-- NEW
% L36
addParameter(p,'plotMode','task');
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L123
Xr = reshape(X, numel(idx), []);           % [nSel x (time*trials)]
% L124
mu = nanmean(Xr, 2);
% L125
sd = nanstd (Xr, 0, 2);  sd(sd==0 | ~isfinite(sd)) = 1;
% L126
X  = (X - reshape(mu, [],1,1)) ./ reshape(sd, [],1,1);
% L129
perNeuron = squeeze(nanmean(X,3));             % [nSel x |twinL|] (trial-avg per neuron)
% L130
if isvector(perNeuron), perNeuron = reshape(perNeuron, numel(idx), []); end
% L131
mLocal  = nanmean(perNeuron, 1).';             % [|twinL| x 1]
% L132
seLocal = nanstd (perNeuron, 0, 1).' ./ sqrt(size(perNeuron,1));
% L137
if isvector(X), X = reshape(X, numel(twinLocal), []); end
% L141
mu = nanmean(X(:));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotNeuronByPeriod`**, L1: `function fn_plotNeuronByPeriod(T, neuronIdx, varargin)` — Plot a given neuron's (or group's) mean activity (±SEM) over periods, by tasks. Top row: Task 1 ([1 4]); Bottom row: Task 2 ([5 8]). If neuronIdx is a vector/logical, plot group mean ± SEM across neurons.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`meanSem_cell`**, L100: `function [m,se,nBase] = meanSem_cell(ttCell)` — Return mean/SEM timecourse for either a single neuron or a group
  - Operations: L123 `Xr = reshape(X, numel(idx), []);           % [nSel x (time*trials)]`; L124 `mu = nanmean(Xr, 2);`; L125 `sd = nanstd (Xr, 0, 2);  sd(sd==0 | ~isfinite(sd)) = 1;`

- **`curve`**, L158: `function [mOut,seOut,nOut] = curve(ttCell)`
  - Operations: L161 `mOut  = smoothdata(mOut,'movmean',p.Results.smoothWin);`; L162 `seOut = smoothdata(seOut,'movmean',p.Results.smoothWin);`

- **`shaded`**, L166: `function shaded(x, m, se, col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`autoYLim`**, L174: `function yl = autoYLim(statsCell)` — statsCell: cell array of structs with fields m1,se1,m2,se2 (per period)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`tern`**, L299: `function out = tern(cond, a, b)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`rowLabelText`**, L303: `function label = rowLabelText(rowName,isGroup,nNeuron,zscoreFlag)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`defaultTaskColors`**, L311: `function C = defaultTaskColors()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/visualization/fn_plotNeuronOnePeriod.m`

**Role:** function. **Source:** [analysis/oldAnalysis/visualization/fn_plotNeuronOnePeriod.m](oldAnalysis/visualization/fn_plotNeuronOnePeriod.m).

**Purpose / source contract:**

> Plot a given neuron's mean activity (±SEM) over all periods, separated by tasks.
> Top row: Task 1 (trial types [1 4]); Bottom row: Task 2 (trial types [5 8]).
> Skips Task 2 panels for periods where T2 hasn't appeared yet.
> 
> Name-Value:
>   'alignVar'         : 'dffStim' (default) or 'dffChoice')
>   'periodIdx'        : vector of periods to show (default: all)
>   'timeWindow'       : frame indices to plot (default: all)
>   'frameRate'        : Hz for x-axis in seconds (default: 15)
>   'stimFrame'        : frame index of stimulus within trial (default: 20)
>   'smoothWin'        : movmean window (frames). 0/1 disables (default: 4)
>   'colors'           : 2×3 RGB for the two curves (default: lines(2))
>   'yLim'             : [ymin ymax] (manual override; applies to all subplots)
>   'sameAxis' : true to use the same y-limits for both tasks (default: false)
>   'padFrac'          : fraction padding added to auto y-lims (default: 0.05)
>   'useSEMInYLim'     : include ±SEM in auto limits (default: true)

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotNeuronOnePeriod(obj, groupIdx, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L20
addParameter(p,'alignVar','dffStim');
% L21
addParameter(p,'periods',7);
% L22
addParameter(p,'timeWindow',[]);
% L23
addParameter(p,'frameRate',15);
% L24
addParameter(p,'stimFrame',20);
% L25
addParameter(p,'smoothWin',1);
% L26
addParameter(p,'colors',[]);
% L27
addParameter(p,'yLim',[]);
% L28
addParameter(p,'sameAxis',false);
% L29
addParameter(p,'padFrac',0.05);
% L30
addParameter(p,'useSEMInYLim',true);
% L31
addParameter(p,'zscore',false);
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L63
if isvector(X), X = reshape(X, numel(twin), []); end
% L73
X   = nanmean(X, 3);
% L74
m   = nanmean(X, 1);
% L76
se  = nanstd(X, 0, 1) ./ sqrt(max(nNeu,1));
% L82
mOut  = smoothdata(mOut,'movmean',p.Results.smoothWin);
% L83
seOut = smoothdata(seOut,'movmean',p.Results.smoothWin);
% L182
tempCount = sum(groupIdx{ip}~=0);
% L203
tempCount = sum(groupIdx{ip}~=0);
% L267
A2 = reshape(A2, N, []);              % [N x (nTime*nTrials)]
% L271
sumX   = sumX  + sum(A2, 2);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotNeuronOnePeriod`**, L1: `function fn_plotNeuronOnePeriod(obj, groupIdx, varargin)` — Plot a given neuron's mean activity (±SEM) over all periods, separated by tasks. Top row: Task 1 (trial types [1 4]); Bottom row: Task 2 (trial types [5 8]). Skips Task 2 panels for periods where T2 hasn't appeared yet.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`meanSem`**, L60: `function [m,se,nNeu] = meanSem(ttCell,groupIdx)`
  - Operations: L63 `if isvector(X), X = reshape(X, numel(twin), []); end`; L73 `X   = nanmean(X, 3);`; L74 `m   = nanmean(X, 1);`

- **`curve`**, L79: `function [mOut,seOut,nOut] = curve(ttCell,groupIdx)`
  - Operations: L82 `mOut  = smoothdata(mOut,'movmean',p.Results.smoothWin);`; L83 `seOut = smoothdata(seOut,'movmean',p.Results.smoothWin);`

- **`shaded`**, L87: `function shaded(x, m, se, col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`autoYLim`**, L95: `function yl = autoYLim(statsCell)` — statsCell: cell array of structs with fields m1,se1,m2,se2
  - Operations: L182 `tempCount = sum(groupIdx{ip}~=0);`; L203 `tempCount = sum(groupIdx{ip}~=0);`

- **`zscoreTrialTypeTable`**, L213: `function [Tz, stats] = zscoreTrialTypeTable(T)` — ZSCORETRIALTYPETABLE Z-score per neuron across all periods/types/trials/time.   [Tz, stats] = zscoreTrialTypeTable(T)   Input
  - Operations: L267 `A2 = reshape(A2, N, []);              % [N x (nTime*nTrials)]`; L271 `sumX   = sumX  + sum(A2, 2);`; L272 `sumX2  = sumX2 + sum(A2.^2, 2);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m`

**Role:** function. **Source:** [analysis/oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m](oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m).

**Purpose / source contract:**

> FN_PLOTOUTDFFNEURONBYSTAGE Plot trial-by-trial mean +/- SEM for outDff.
> 
> outDff is a nPeriod x 4 cell array. Each cell is [neuron x time x trial].
> Trial type order is expected to be: T1L, T1R, T2L, T2R.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotOutDffNeuronByStage(outDff, neuronIdx, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L8
addParameter(p,'periodLabels',{'E','M','L','Int'});
% L9
addParameter(p,'trialLabels',{'T1L','T1R','T2L','T2R'});
% L10
addParameter(p,'timeWindow',[]);
% L11
addParameter(p,'frameRate',15);
% L12
addParameter(p,'eventFrame',10);
% L13
addParameter(p,'smoothWin',1);
% L14
addParameter(p,'colors',[]);
% L15
addParameter(p,'yLim',[]);
% L16
addParameter(p,'xLim',[]);
% L17
addParameter(p,'sameAxis',true);
% L18
addParameter(p,'padFrac',0.05);
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L105
m = smoothdata(m,'movmean',p.Results.smoothWin);
% L106
se = smoothdata(se,'movmean',p.Results.smoothWin);
% L131
perNeuron = squeeze(nanmean(X,3));
% L133
perNeuron = reshape(perNeuron,numel(idx),[]);
% L135
mLocal = nanmean(perNeuron,1).';
% L136
seLocal = nanstd(perNeuron,0,1).' ./ max(sqrt(size(perNeuron,1)),1);
% L141
trialMat = reshape(trialMat,numel(tLocal),[]);
% L143
mLocal = nanmean(trialMat,2);
% L144
seLocal = nanstd(trialMat,0,2) ./ max(sqrt(size(trialMat,2)),1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotOutDffNeuronByStage`**, L1: `function fn_plotOutDffNeuronByStage(outDff, neuronIdx, varargin)` — FN_PLOTOUTDFFNEURONBYSTAGE Plot trial-by-trial mean +/- SEM for outDff. outDff is a nPeriod x 4 cell array. Each cell is [neuron x time x trial]. Trial type order is expected to be: T1L, T1R, T2L, T2R.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`findFirstNonEmpty`**, L92: `function firstMat = findFirstNonEmpty(T)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`curve`**, L102: `function [m,se,nBase] = curve(mat)`
  - Operations: L105 `m = smoothdata(m,'movmean',p.Results.smoothWin);`; L106 `se = smoothdata(se,'movmean',p.Results.smoothWin);`

- **`meanSemOutDff`**, L110: `function [m,se,nBase] = meanSemOutDff(mat)`
  - Operations: L131 `perNeuron = squeeze(nanmean(X,3));`; L133 `perNeuron = reshape(perNeuron,numel(idx),[]);`; L135 `mLocal = nanmean(perNeuron,1).';`

- **`plotOnePanel`**, L152: `function plotOnePanel(statRow,colors,labels,ylLocal)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`shaded`**, L168: `function lineHandle = shaded(x,m,se,col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`autoYLim`**, L179: `function ylOut = autoYLim(statCell)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getYLabel`**, L205: `function yLabel = getYLabel(isGroupPlot,idx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/visualization/functions/fn_plotCluster.m`

**Role:** function. **Source:** [analysis/oldAnalysis/visualization/functions/fn_plotCluster.m](oldAnalysis/visualization/functions/fn_plotCluster.m).

**Purpose / source contract:**

> plot cluster function

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotCluster(data,period,selDay,mouseStr)
```

**Direct named dependencies:** [ziyiFunction/figure/fn_figureSizePDF.m](../../ziyiFunction/figure/fn_figureSizePDF.m); [ziyiFunction/plot/histogram/fn_plotHistLine.m](../../ziyiFunction/plot/histogram/fn_plotHistLine.m); [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [ziyiFunction/figure/fn_textOnImg.m](../../ziyiFunction/figure/fn_textOnImg.m); [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `run_umap`: umap-learn; compare neighborhoods rather than exact coordinate signs.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- UMAP builds a neighborhood graph and optimizes low-dimensional fuzzy-set cross entropy. Coordinates are descriptive, not explained-variance axes.
- Clustering: preserve distance metric, feature scaling, cluster-count selection and handling of excluded/nonfinite rows.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L28
selAct = cat(1,selAct,[smoothdata(nanmean(tempSel{selDay(i)}(:,selFrame,flagList{1}),3),2,'movmean',3),...
% L29
smoothdata(nanmean(tempSel{selDay(i)}(:,selFrame,flagList{2}),3),2,'movmean',3)]);
% L30
selActOrig = cat(1,selAct,[nanmean(tempSel{selDay(i)}(:,selFrame,flagList{1}),3),...
% L31
nanmean(tempSel{selDay(i)}(:,selFrame,flagList{2}),3)]);
% L37
tempnanFlag = sum(isnan(selAct),2)==size(selAct,2);
% L39
selAct(:,sum(isnan(selAct),1)==size(selAct,1)) = []; selActOrig(:,sum(isnan(selActOrig),1)==size(selActOrig,1)) = [];
% L41
[reducedData_umap, umapStruct, ~] = run_umap(selAct,...
% L53
avgSilhouette(k) = mean(silhouetteVals);
% L61
colorLim = prctile(selAct(:),98); colorLim = [-colorLim colorLim];
% L75
corrmat = corr(selAct(sortIdx,:)');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotCluster`**, L1: `function fn_plotCluster(data,period,selDay,mouseStr)` — plot cluster function
  - Operations: L28 `selAct = cat(1,selAct,[smoothdata(nanmean(tempSel{selDay(i)}(:,selFrame,flagList{1}),3),2,'movmean',3),...`; L29 `smoothdata(nanmean(tempSel{selDay(i)}(:,selFrame,flagList{2}),3),2,'movmean',3)]);`; L30 `selActOrig = cat(1,selAct,[nanmean(tempSel{selDay(i)}(:,selFrame,flagList{1}),3),...`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/visualization/functions/fn_plotPCA.m`

**Role:** function. **Source:** [analysis/oldAnalysis/visualization/functions/fn_plotPCA.m](oldAnalysis/visualization/functions/fn_plotPCA.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotPCA(dataCell)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L31
reshapedData = reshape(neuralData, nNeurons, nTime * nTrials);  % nNeuron x (time * trials)
% L39
smoothedData = smoothdata(zScoredData, 2, 'gaussian', 5);  % Example smoothing with window size 5
% L42
[coeff, score, ~, ~, explained] = pca(smoothedData');  % PCA on neurons' activity
% L49
projData{dayIdx} = reshape(projScore, [nComponents, nTime, nTrials]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotPCA`**, L1: `function fn_plotPCA(dataCell)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getPCA`**, L16: `function [projData,explainedVar] = getPCA(dataCell)` — Assuming dataCell is your 1*n cell array containing neural data for each day
  - Operations: L31 `reshapedData = reshape(neuralData, nNeurons, nTime * nTrials);  % nNeuron x (time * trials)`; L39 `smoothedData = smoothdata(zScoredData, 2, 'gaussian', 5);  % Example smoothing with window size 5`; L42 `[coeff, score, ~, ~, explained] = pca(smoothedData');  % PCA on neurons' activity`

- **`plotPCAResults`**, L57: `function plotPCAResults(projData, explainedVar, dayIdx)` — Function to plot PCA results for a given day’s neural data Inputs:   projData - Projected data after PCA, reshaped as nComponents x Time x TrialType   explainedVar - Variance explained by each principal component
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/oldAnalysis/visualization/functions/plotPSTH.m`

**Role:** function. **Source:** [analysis/oldAnalysis/visualization/functions/plotPSTH.m](oldAnalysis/visualization/functions/plotPSTH.m).

**Purpose / source contract:**

> plot PSTH function

**Inputs → outputs (MATLAB signature):**

```matlab
function plotPSTH(data,mouse,alignStr,stim,closeupFlag)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/figure/fn_figureSizePDF.m](../../ziyiFunction/figure/fn_figureSizePDF.m); [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [analysis/oldAnalysis/fn_plotPSTH.m](oldAnalysis/fn_plotPSTH.m); [ziyiFunction/figure/fn_textOnImg.m](../../ziyiFunction/figure/fn_textOnImg.m); [ziyiFunction/figure/fn_textOnPlot.m](../../ziyiFunction/figure/fn_textOnPlot.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L15
tempMeanColorAxis = cellfun(@(x)(nanmean(x,3)),data.dffStimList,'UniformOutput',false);
% L16
tempMeanColorAxis = max(cellfun(@(x)(prctile(x(:),98)),tempMeanColorAxis));
% L39
tempRT{j} = nanmean(tempBehav(tempFlag{j},9) - tempBehav(tempFlag{j},8));
% L51
fn_textOnImg(gca,['n=' int2str(sum(tempFlag{j}))],16 );  xline(0, '-','Color',[0.4 0.4 0.4], 'LineWidth', 1);
% L53
tempMean{j} = nanmean(nanmean(selAct{i}(:,:,tempFlag{j}),1),3);
% L61
tempProbeAcc = sum(tempAct==choiceStim) / sum(tempAct~=0);
% L81
tempMean = squeeze(nanmean(selAct{i}(:,:,tempFlag{j}),1)); if isrow(tempMean); tempMean  = tempMean'; end
% L82
fn_plotMeanErrorbar(xAxLabel,smoothdata(tempMean,1,'movmean',1)',matlabColors(j),matlabColors(j), {'LineWidth',2},...
% L85
tempRT = nanmean(tempBehav(tempFlag{j},9) - tempBehav(tempFlag{j},8));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`plotPSTH`**, L1: `function plotPSTH(data,mouse,alignStr,stim,closeupFlag)` — plot PSTH function
  - Operations: L15 `tempMeanColorAxis = cellfun(@(x)(nanmean(x,3)),data.dffStimList,'UniformOutput',false);`; L16 `tempMeanColorAxis = max(cellfun(@(x)(prctile(x(:),98)),tempMeanColorAxis));`; L39 `tempRT{j} = nanmean(tempBehav(tempFlag{j},9) - tempBehav(tempFlag{j},8));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/oldAnalysis/visualization/run_plotByDay.m`

**Role:** MATLAB script. **Source:** [analysis/oldAnalysis/visualization/run_plotByDay.m](oldAnalysis/visualization/run_plotByDay.m).

**Purpose / source contract:**

> plot cluster
> plot PCA 
> retrieve data

**Execution sections (source order):**

1. L18: plot cluster
2. L40: plot PCA 
3. L57: retrieve data

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/oldAnalysis/helper/fn_loadBehNeuroData.m](oldAnalysis/helper/fn_loadBehNeuroData.m); [analysis/oldAnalysis/visualization/functions/fn_plotCluster.m](oldAnalysis/visualization/functions/fn_plotCluster.m); [analysis/oldAnalysis/visualization/functions/fn_plotPCA.m](oldAnalysis/visualization/functions/fn_plotPCA.m); [ziyiFunction/struct/fn_structfun.m](../../ziyiFunction/struct/fn_structfun.m); [analysis/oldAnalysis/visualization/functions/plotPSTH.m](oldAnalysis/visualization/functions/plotPSTH.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L59
ops.mouse = mouse;
% L62
ops.mouse = 'zz153';ops.area = 'PPC'; ops.behavPath = ['G:\ziyi\mesoData\' ops.mouse '_behavior\matlab\'];
% L63
ops.task = 'task1';
% L64
ops.Fpath = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task filesep ];
% L65
ops.dayRange = {'20240516','20240522'};
% L67
ops.task2 = 'task2';
% L68
ops.Fpath2 = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task2 filesep ];
% L69
ops.dayRange2 = {'20240523','20240528'};
% L72
ops.mouse = 'zz153';
% L73
ops.area = 'PPC'; ops.task = 'task2';
% L74
ops.Fpath = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task filesep ];
% L75
ops.dayRange = {'20240523','20240618'};
% L76
ops.behavPath = ['G:\ziyi\mesoData\' ops.mouse '_behavior\matlab\'];
% L79
ops.mouse = 'zz159';
% L80
ops.area = 'PPC'; ops.task = 'task1';
% L81
ops.Fpath = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task filesep ];
% L82
ops.dayRange = {'20240613','20240628'}; % task 2 transition
% L83
ops.behavPath = ['G:\ziyi\mesoData\' ops.mouse '_behavior\matlab\'];
% L85
ops.task2 = 'task2';
% L86
ops.Fpath2 = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task2 filesep ];
% L87
ops.dayRange2 = {'20240629','20240706'};
% L89
ops.mouse = 'zz159';
% L90
ops.area = 'AC'; ops.task = 'task1';
% L91
ops.Fpath = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task filesep ];
% L92
ops.dayRange = {'20240613','20240628'}; % task 2 transition
% L93
ops.behavPath = ['G:\ziyi\mesoData\' ops.mouse '_behavior\matlab\'];
% L95
ops.task2 = 'task2';
% L96
ops.Fpath2 = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task2 filesep ];
% L97
ops.dayRange2 = {'20240629','20240706'};
% L100
ops.mouse = 'zz151';
% L101
ops.area = 'AC'; ops.task = 'task1';
% L102
ops.Fpath = ['C:\Users\zzhu34\Documents\tempdata\' ops.mouse '_' ops.area filesep ops.task filesep ];
% L103
ops.dayRange = {'20240325','20240417'};
% L104
ops.behavPath = ['G:\ziyi\mesoData\' ops.mouse '_behavior\matlab\'];
% L109
ops.Fpath = ops.Fpath2; ops.dayRange = ops.dayRange2;
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L48
temp{j} = nanmean(data.dffStimList{i}(:,selFrame,flagList{j}),3);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`retrieveT1`**, L58: `function data = retrieveT1(mouse)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/step0_createAnimals/createAnimals.m`

**Role:** MATLAB script. **Source:** [analysis/step0_createAnimals/createAnimals.m](step0_createAnimals/createAnimals.m).

**Purpose / source contract:**

> List of AC animals

**Execution sections (source order):**

1. L1: List of AC animals
2. L6: List of PPC animals
3. L9: Save animal Data

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L13: `save(['B:\animal' filesep animals{i} '_animal.mat'],'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/step0_createAnimals/fn_step0_organizeData.m`

**Role:** function. **Source:** [analysis/step0_createAnimals/fn_step0_organizeData.m](step0_createAnimals/fn_step0_organizeData.m).

**Purpose / source contract:**

> extract_and_resave_data - Reads data_F.mat from each subfolder and compiles traces and session info.
> Saves a .mat file containing allTraces (cell array), sessionInfo (table), and animalID (string).

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_step0_organizeData(inputDir, outputDir)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L33: `data = load(dataFile, 'dff');`
- L34: `dataSpk = load(spkFile, 'S');`
- L35: `fall = load(fallFile, 'ops');`
- L91: `save(outputFile, 'dff', '-v7.3');`
- L94: `save(outputFile, 'sessionInfo', 'animalID');`
- L97: `save(outputFile, 'spk','-v7.3');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_step0_organizeData`**, L1: `function fn_step0_organizeData(inputDir, outputDir)` — extract_and_resave_data - Reads data_F.mat from each subfolder and compiles traces and session info. Saves a .mat file containing allTraces (cell array), sessionInfo (table), and animalID (string).
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/step0_createAnimals/fn_step0_organizeData.py`

**Role:** Python module. **Source:** [analysis/step0_createAnimals/fn_step0_organizeData.py](step0_createAnimals/fn_step0_organizeData.py).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L65: `mat = scipy_io.loadmat(fall_file, squeeze_me=True, struct_as_record=False)`
- L76: `mat = scipy_io.loadmat(mat_file, variable_names=[variable_name])`
- L336: `scipy_io.savemat(`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`import_scipy_io`**, L28: `def import_scipy_io():`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`import_h5py`**, L39: `def import_h5py():`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`get_struct_field`**, L53: `def get_struct_field(obj: Any, field_name: str) -> Any:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`load_ops`**, L63: `def load_ops(fall_file: str):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`load_mat_variable`**, L71: `def load_mat_variable(mat_file: str, variable_name: str, row_slice: Optional[Tuple[int, int]] = None) -> np.ndarray:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalize_nframes`**, L103: `def normalize_nframes(nframes: Any) -> np.ndarray:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalize_filelist`**, L108: `def normalize_filelist(filelist: Any) -> List[str]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parse_session_name_from_folder`**, L119: `def parse_session_name_from_folder(folder_name: str) -> Tuple[int, str, str, int]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parse_session_name_from_raw_path`**, L129: `def parse_session_name_from_raw_path(raw_path: str, folder_name: str) -> Tuple[int, str, str, int]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parse_session_label`**, L140: `def parse_session_label(session_name: str, source_name: str) -> Tuple[str, int]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`find_trace_file`**, L163: `def find_trace_file(s2p_path: str, preferred_file: str, preferred_var: str) -> Tuple[str, str]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`build_entries`**, L180: `def build_entries(input_dir: str, trace_file_name: str, trace_var_name: str, spk_file_name: str, spk_var_name: str) -> List[TraceEntry]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`write_mat73_header`**, L264: `def write_mat73_header(path: str) -> None:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`write_cell_mat73`**, L278: `def write_cell_mat73(output_path: str, variable_name: str, entries: Sequence[TraceEntry], source_kind: str) -> None:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`write_session_info`**, L319: `def write_session_info(output_path: str, entries: Sequence[TraceEntry], animal_id: str) -> None:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`organize_data`**, L347: `def organize_data(input_dir: str, trace_file_name: str = "data_F.mat", trace_var_name: str = "allTraces", spk_file_name: str = "data_S.mat", spk_var_name: str = "S") -> None:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`main`**, L378: `def main() -> None:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/step1_prepareNeuralData/example_prepareNeuralDataAC.m`

**Role:** MATLAB script. **Source:** [analysis/step1_prepareNeuralData/example_prepareNeuralDataAC.m](step1_prepareNeuralData/example_prepareNeuralDataAC.m).

**Purpose / source contract:**

> load AC animal

**Execution sections (source order):**

1. L1: load AC animal
2. L7: Load animal Data
3. L39: Subspace and geometry: fully interleaved (Int) trials only.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m); [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m](taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m); [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m](taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L17
cfg.neuralField = 'dffStim';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L10: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/step1_prepareNeuralData/example_prepareNeuralDataPPC.m`

**Role:** MATLAB script. **Source:** [analysis/step1_prepareNeuralData/example_prepareNeuralDataPPC.m](step1_prepareNeuralData/example_prepareNeuralDataPPC.m).

**Purpose / source contract:**

> 
> Load animal Data
> find only the first day of t2
> find only the last day of Interleaved
> load data accoridng to cfg
> load data accoridng to cfg
> 
> Subspace and geometry: fully interleaved (Int) trials only.

**Execution sections (source order):**

1. L12: Load animal Data
2. L19: find only the first day of t2
3. L48: find only the last day of Interleaved
4. L82: load data accoridng to cfg
5. L92: load data accoridng to cfg
6. L115: Subspace and geometry: fully interleaved (Int) trials only.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/config/fn_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_Int_TrialSelectionConfig.m); [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m); [organizer/trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_T2E_T2L_Int_TrialSelectionConfig.m); [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m](taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m); [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m](taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m); [organizer/trialCuration/helper/fn_trialCondition.m](../organizer/trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L23
cfg.conditionDef = [
% L31
cfg.minSessionsPerStage = 1;
% L52
cfg.conditionDef = [
% L64
cfg.minSessionsPerStage = 1;
% L94
cfg.neuralField = 'dffStimChoice';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L15: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m`

**Role:** function. **Source:** [analysis/step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m](step1_prepareNeuralData/tests/testBatchPrepareNeuralData.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testBatchPrepareNeuralData
```

**Direct named dependencies:** [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m); [organizer/trialCuration/helper/fn_trialCondition.m](../organizer/trialCuration/helper/fn_trialCondition.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L63
cfg.selectSessionsByTracking=false; cfg.sessionCountMethod='fixed'; cfg.numSessions=Inf;
% L64
cfg.runTrackedNeuronQC=false; cfg.minTrials=1;
% L65
cfg.conditionDef=fn_trialCondition("left","T1E",[],1,1);
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L18: `d=load(fullfile(out,'early',id+"_neural.mat"),'neural');`
- L23: `d=load(fullfile(out,'late',id+"_neural.mat"),'neural');`
- L44: `d=load(s.outputFile(1),'neural'); verifyFalse(t,d.neural.neuralLoaded);`
- L79: `save(file,'sessionInfo'); save(fullfile(root,[ani.ID '_animal.mat']),'ani');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testBatchPrepareNeuralData`**, L1: `function tests=testBatchPrepareNeuralData`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testAcrossAnimalsAndQueries`**, L11: `function testAcrossAnimalsAndQueries(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSkipAndAnimalSubset`**, L27: `function testSkipAndAnimalSubset(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testEmptyOverwriteAndFailures`**, L36: `function testEmptyOverwriteAndFailures(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testNeuralTableReusedAcrossQueries`**, L46: `function testNeuralTableReusedAcrossQueries(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`removeFixtureFile`**, L55: `function X=removeFixtureFile(X,~,~,cfg)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L58: `function [root,out,q]=fixture(t,n)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionDecoding/example_taskActionDecoding.m`

**Role:** MATLAB script. **Source:** [analysis/taskActionDecoding/example_taskActionDecoding.m](taskActionDecoding/example_taskActionDecoding.m).

**Purpose / source contract:**

> Start with intAct and intNames from your existing custom_code_LDA loader.
> intAct: condition x animal, each cell = neuron x time x real trials.
> Load cfg.neuralField='dffChoice'; frame 31 is choice threshold at 15 Hz.
> This file does not reload or overwrite your activity/configuration scripts.

**Execution sections (source order):**

1. L1: Start with intAct and intNames from your existing custom_code_LDA loader.
2. L29: Outputs (no graphics handles or original activity arrays in decoding).

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/taskActionDecoding/fn_analyzeTaskActionDecoding.m](taskActionDecoding/fn_analyzeTaskActionDecoding.m); [analysis/taskActionDecoding/fn_taskActionDecodingConfig.m](taskActionDecoding/fn_taskActionDecodingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L21
plotCfg.savePath = 'B:\analysis\Int_IntBlock\decoding';
% L22
plotCfg.visible = false; % Save without displaying; true to also display
% L23
plotCfg.prefix = 'decoding'; % Optional filename prefix
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L27: `save([plotCfg.savePath filesep 'decoding.mat'],'decoding');`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionDecoding/fn_analyzeTaskActionDecoding.m`

**Role:** function. **Source:** [analysis/taskActionDecoding/fn_analyzeTaskActionDecoding.m](taskActionDecoding/fn_analyzeTaskActionDecoding.m).

**Purpose / source contract:**

> FN_ANALYZETASKACTIONDECODING Per-animal LDA cells and linear-SVM populations.
> activity: condition x animal cells, each neuron x time x REAL trials.
> conditions: conditionName/action/task. Input is choice-aligned dffChoice.
> Each trial is reduced to ONE mean response per neuron in the chosen frames.
> Neuron row identities must match across conditions within each animal.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures]=fn_analyzeTaskActionDecoding(activity,conditions,cfg,plotCfg)
```

**Direct named dependencies:** [analysis/taskActionDecoding/fn_plotTaskActionDecoding.m](taskActionDecoding/fn_plotTaskActionDecoding.m); [ziyiFunction/analysis/fn_runDecoder.m](../../ziyiFunction/analysis/fn_runDecoder.m); [analysis/taskActionDecoding/fn_taskActionDecodingConfig.m](taskActionDecoding/fn_taskActionDecodingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L42
allWindows=[{cfg.choiceFrames},reshape(cfg.taskWindows,1,[])];
% L66
for c=reshape(present,1,[])
% L92
keep=all(isfinite(A),1)&all(isfinite(B),1); rows=find(keep)'; nKept(index)=sum(keep);
% L94
if cfg.verbose, fprintf('Decoding %s, %s: %d / %d trials, %d neurons.\n',labels(a),cmp.name,size(A,1),size(B,1),sum(keep)); end
% L133
available=arrayfun(@(j)sum(trialActions==actions(j)),(1:2)');
% L147
for row=reshape(conditions,1,[])
% L149
N=size(A,3); X=[X;reshape(mean(A(:,frames,:),2),nn,N)']; %#ok<AGROW>
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeTaskActionDecoding`**, L1: `function [result,figures]=fn_analyzeTaskActionDecoding(activity,conditions,cfg,plotCfg)` — FN_ANALYZETASKACTIONDECODING Per-animal LDA cells and linear-SVM populations. activity: condition x animal cells, each neuron x time x REAL trials. conditions: conditionName/action/task. Input is choice-aligned dffChoice. Each trial is reduced to ONE mean response per neuron in the chosen frames.
  - Operations: L42 `allWindows=[{cfg.choiceFrames},reshape(cfg.taskWindows,1,[])];`; L66 `for c=reshape(present,1,[])`; L92 `keep=all(isfinite(A),1)&all(isfinite(B),1); rows=find(keep)'; nKept(index)=sum(keep);`

- **`balanceActions`**, L131: `function [X,source,counts]=balanceActions(X,source,conditions,actions,seed,task)`
  - Operations: L133 `available=arrayfun(@(j)sum(trialActions==actions(j)),(1:2)');`

- **`reduce`**, L145: `function [X,source]=reduce(activity,conditions,frames,nn)`
  - Operations: L147 `for row=reshape(conditions,1,[])`; L149 `N=size(A,3); X=[X;reshape(mean(A(:,frames,:),2),nn,N)']; %#ok<AGROW>`

- **`fill`**, L154: `function x=fill(x,d)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionDecoding/fn_plotTaskActionDecoding.m`

**Role:** function. **Source:** [analysis/taskActionDecoding/fn_plotTaskActionDecoding.m](taskActionDecoding/fn_plotTaskActionDecoding.m).

**Purpose / source contract:**

> FN_PLOTTASKACTIONDECODING Replot accuracy-only results without neural arrays.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files]=fn_plotTaskActionDecoding(r,p)
```

**Direct named dependencies:** [analysis/taskActionDecoding/fn_taskActionDecodingConfig.m](taskActionDecoding/fn_taskActionDecodingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L6
p.populationXAxis=validatestring(p.populationXAxis,{'percent','count'});
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L100: `file=fullfile(folder,[char(p.prefix) '_' name '.png']); exportgraphics(f,file,'Resolution',150); files.(name)=file;`
- L101: `savefig(f,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTaskActionDecoding`**, L1: `function [figures,files]=fn_plotTaskActionDecoding(r,p)` — FN_PLOTTASKACTIONDECODING Replot accuracy-only results without neural arrays.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`frameLabel`**, L44: `function label=frameLabel(frames)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`makeFigure`**, L93: `function [f,l]=makeFigure(name,rows,cols)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`finish`**, L97: `function finish(f,name)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/taskActionDecoding/fn_taskActionDecodingConfig.m`

**Role:** function. **Source:** [analysis/taskActionDecoding/fn_taskActionDecodingConfig.m](taskActionDecoding/fn_taskActionDecodingConfig.m).

**Purpose / source contract:**

> FN_TASKACTIONDECODINGCONFIG Accuracy-only analysis; input must be dffChoice.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg]=fn_taskActionDecodingConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.animalLabels=strings(0,1);
% L4
cfg.taskLabels=["T1","T2"];
% L5
cfg.actionLabels=["L","R"];
% L6
cfg.balanceTaskActions=true;    % Equal L/R counts within each task for task decoding.
% L7
cfg.choiceFrames=28:30;
% L8
cfg.taskWindows={16:20,28:30,31:37,16:37};
% L9
cfg.taskWindowNames=["preTrial","choice","postChoice","fullWindow"];
% L10
cfg.trainFraction=.8;           % Stratified 5-fold CV; uses every trial/class.
% L11
cfg.repeats=5;
% L12
cfg.innerFolds=3;               % Training-only ranking of individual neurons.
% L13
cfg.topFractions=.05:.05:1;
% L14
cfg.removeTopFractions=0:.05:.95; % All neurons, then remove best 5%, 10%, ... 95%.
% L16
cfg.svmBoxConstraint=1;         % Fixed regularization; not tuned on test data.
% L17
cfg.ldaRidge=1e-6;
% L18
cfg.seed=1;
% L19
cfg.shuffle=false;              % Optional label-shuffle control; adds runtime.
% L20
cfg.verbose=true;
% L21
plotCfg.makePlot=true;
% L22
plotCfg.visible=true;
% L23
plotCfg.savePath='';            % Save PNG + editable FIG files when nonempty.
% L24
plotCfg.prefix='taskActionDecoding';
% L25
plotCfg.histogramEdges=0:.05:1;
% L26
plotCfg.populationXAxis='percent'; % 'count' for actual number of neurons.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionDecodingConfig`**, L1: `function [cfg,plotCfg]=fn_taskActionDecodingConfig()` — FN_TASKACTIONDECODINGCONFIG Accuracy-only analysis; input must be dffChoice.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionDecoding/tests/testTaskActionDecoding.m`

**Role:** function. **Source:** [analysis/taskActionDecoding/tests/testTaskActionDecoding.m](taskActionDecoding/tests/testTaskActionDecoding.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTaskActionDecoding
```

**Direct named dependencies:** [analysis/taskActionDecoding/fn_analyzeTaskActionDecoding.m](taskActionDecoding/fn_analyzeTaskActionDecoding.m); [analysis/taskActionDecoding/fn_plotTaskActionDecoding.m](taskActionDecoding/fn_plotTaskActionDecoding.m); [ziyiFunction/analysis/fn_runDecoder.m](../../ziyiFunction/analysis/fn_runDecoder.m); [analysis/taskActionDecoding/fn_taskActionDecodingConfig.m](taskActionDecoding/fn_taskActionDecodingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L119
cfg.animalLabels=["mouseA","mouseB"]; p.makePlot=false;
% L162
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
% L175
p.populationXAxis='count'; p.prefix='counts'; fn_plotTaskActionDecoding(r,p);
% L177
p.makePlot=false; beforeRng=rng;
% L181
cfg.balanceTaskActions=false;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L24
for trial=1:numel(ids), verifyEqual(t,sum(ids(trial)==1:5),1); end
% L28
variance=(var(A(i,:),0,1)+var(B(j,:),0,1))/2;
% L29
expected=(mean(A(i,:),1)-mean(B(j,:),1))./(variance+d.options.Ridge*mean(variance));
% L30
mid=(mean(A(i,:),1)+mean(B(j,:),1))/2;
% L33
correct1=sum((A(~i,:)-mid).*expected>0,1)'; correct2=sum((B(~j,:)-mid).*expected<0,1)';
% L34
verifyEqual(t,d.cellAccBySplit(:,1,2),.5*(correct1/sum(~i)+correct2/sum(~j)),'AbsTol',1e-12);
% L38
expected=.5*(sum(d.cv.cellCorrect(:,ids,2,1),2)/23+sum(d.cv.cellCorrect(:,ids,2,2),2)/41);
% L46
w=d.population.weightsBySplit(:,q,1); bias=d.population.biasBySplit(q,1);
% L52
score=score+.5*mean(double(margin>0)+.5*double(margin==0));
% L79
verifyGreaterThan(t,d.popAcc(2),mean(d.cellAcc(:,2))+.1);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTaskActionDecoding`**, L1: `function tests=testTaskActionDecoding`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testUnequalCountsAndLdaMath`**, L18: `function testUnequalCountsAndLdaMath(t)`
  - Operations: L24 `for trial=1:numel(ids), verifyEqual(t,sum(ids(trial)==1:5),1); end`; L28 `variance=(var(A(i,:),0,1)+var(B(j,:),0,1))/2;`; L29 `expected=(mean(A(i,:),1)-mean(B(j,:),1))./(variance+d.options.Ridge*mean(variance));`

- **`testSvmRawWeightReconstructionAndSubset`**, L42: `function testSvmRawWeightReconstructionAndSubset(t)`
  - Operations: L46 `w=d.population.weightsBySplit(:,q,1); bias=d.population.biasBySplit(q,1);`; L52 `score=score+.5*mean(double(margin>0)+.5*double(margin==0));`

- **`testTestSetCannotChooseNeuronsOrWeights`**, L59: `function testTestSetCannotChooseNeuronsOrWeights(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testOneNeuronConstantAndShuffle`**, L68: `function testOneNeuronConstantAndShuffle(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDistributedSignalAndNullPopulation`**, L74: `function testDistributedSignalAndNullPopulation(t)`
  - Operations: L79 `verifyGreaterThan(t,d.popAcc(2),mean(d.cellAcc(:,2))+.1);`

- **`testRemoveBestNeuronsUsesTrainingRankingAndSvm`**, L85: `function testRemoveBestNeuronsUsesTrainingRankingAndSvm(t)`
  - Operations: L103 `expected=expected+.5*mean(double(margin>0)+.5*double(margin==0));`

- **`testAccuracyOnlyAnalysisAndPlots`**, L117: `function testAccuracyOnlyAnalysisAndPlots(t)`
  - Operations: L134 `A=reshape(mean(X{1,1}(rows,28:30,:),2),numel(rows),[])';`; L135 `B=reshape(mean(X{2,1}(rows,28:30,:),2),numel(rows),[])';`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/custom_code_LDA.m`

**Role:** MATLAB script. **Source:** [analysis/taskActionGeometry/custom_code_LDA.m](taskActionGeometry/custom_code_LDA.m).

**Purpose / source contract:**

> load animal

**Execution sections (source order):**

1. L1: load animal
2. L12: load neural data
3. L20: select trials
4. L50: Custom code for decoding

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m); [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [ziyiFunction/analysis/fn_runDecoder.m](../../ziyiFunction/analysis/fn_runDecoder.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L54
tempAct = cellfun(@(x)(squeeze(nanmean(x(:,tempTime,:),2))'), intAct([2 4],tempAni),'UniformOutput',false);
```

**File / serialization boundaries:**

- L8: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/taskActionGeometry/example_neuralGeometry.m`

**Role:** MATLAB script. **Source:** [analysis/taskActionGeometry/example_neuralGeometry.m](taskActionGeometry/example_neuralGeometry.m).

**Purpose / source contract:**

> Input: intAct is condition x animal; each entry is neuron x time x trials.
> Rows of this table MUST match rows of intAct. Labels are supplied explicitly;
> the analysis never guesses task/action from condition names.

**Execution sections (source order):**

1. L1: Input: intAct is condition x animal; each entry is neuron x time x trials.
2. L40: More conditions/variables: use tempAct and a matching table instead.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/taskActionGeometry/fn_analyzeNeuralGeometry.m](taskActionGeometry/fn_analyzeNeuralGeometry.m); [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L14
cfg.method='lda';              % 'meanSquared' or 'regression' to compare.
% L15
cfg.nAxes=3;                   % Independently fit up to 3 axes per variable.
% L16
cfg.timeWindow = [-1.0 0.5];         % Whole trial; or e.g. [-0.5 1] seconds.
% L17
cfg.normalization='zscore';      % Input has already been normalized.
% L18
cfg.frameRate=15; cfg.eventFrame=31;
% L19
cfg.separationSummary='choiceTask'; % Action [-0.15 0], task [-0.15 0], task [0 0.5] s.
% L20
cfg.separationTimeWindow=[]; cfg.separationTimePoints=[];
% L22
plotCfg.trialTypes=conditions.conditionName;
% L28
plotCfg.trajectory='both';     % 3D plus three 2D projections of the same axes.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/fn_addNeuralGeometryTrialSEM.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_addNeuralGeometryTrialSEM.m](taskActionGeometry/fn_addNeuralGeometryTrialSEM.m).

**Purpose / source contract:**

> FN_ADDNEURALGEOMETRYTRIALSEM Add explicit axis x time x condition trial SEM.
> Also upgrades saved geometry structures without reloading neural trials.

**Inputs → outputs (MATLAB signature):**

```matlab
function r=fn_addNeuralGeometryTrialSEM(r)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L7
variance=zeros(size(r.projection.conditionMean));
% L12
variance=variance+p.conditionSEM.^2;
% L14
r.projection.conditionTrialSEM=sqrt(variance./(F^2*R));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_addNeuralGeometryTrialSEM`**, L1: `function r=fn_addNeuralGeometryTrialSEM(r)` — FN_ADDNEURALGEOMETRYTRIALSEM Add explicit axis x time x condition trial SEM. Also upgrades saved geometry structures without reloading neural trials.
  - Operations: L7 `variance=zeros(size(r.projection.conditionMean));`; L12 `variance=variance+p.conditionSEM.^2;`; L14 `r.projection.conditionTrialSEM=sqrt(variance./(F^2*R));`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/fn_analyzeNeuralGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_analyzeNeuralGeometry.m](taskActionGeometry/fn_analyzeNeuralGeometry.m).

**Purpose / source contract:**

> FN_ANALYZENEURALGEOMETRY Pooled geometry; repeated held-out LDA by default.
> activity: condition x animal cells of neuron x time x real trials.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures] = fn_analyzeNeuralGeometry(activity,conditions,cfg,plotCfg)
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_crossvalidateNeuralGeometry.m](taskActionGeometry/fn_crossvalidateNeuralGeometry.m); [analysis/taskActionGeometry/fn_fitNeuralGeometry.m](taskActionGeometry/fn_fitNeuralGeometry.m); [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L8
cfg.method=validatestring(cfg.method,{'lda','meanSquared','regression'});
% L9
cfg.normalization=validatestring(cfg.normalization,{'none','zscore','rms'});
% L10
cfg.covariance=validatestring(cfg.covariance,{'diagonal','withinAnimal'});
% L11
cfg.missingAnimal=validatestring(cfg.missingAnimal,{'exclude','error'});
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L10
cfg.covariance=validatestring(cfg.covariance,{'diagonal','withinAnimal'});
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeNeuralGeometry`**, L1: `function [result,figures] = fn_analyzeNeuralGeometry(activity,conditions,cfg,plotCfg)` — FN_ANALYZENEURALGEOMETRY Pooled geometry; repeated held-out LDA by default. activity: condition x animal cells of neuron x time x real trials.
  - Operations: L10 `cfg.covariance=validatestring(cfg.covariance,{'diagonal','withinAnimal'});`

- **`fill`**, L18: `function s=fill(s,d)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/fn_crossvalidateNeuralGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_crossvalidateNeuralGeometry.m](taskActionGeometry/fn_crossvalidateNeuralGeometry.m).

**Purpose / source contract:**

> FN_CROSSVALIDATENEURALGEOMETRY Whole-trial repeated CV and nested decoders.

**Inputs → outputs (MATLAB signature):**

```matlab
function [r,figures]=fn_crossvalidateNeuralGeometry(activity,T,cfg,p)
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_addNeuralGeometryTrialSEM.m](taskActionGeometry/fn_addNeuralGeometryTrialSEM.m); [analysis/taskActionGeometry/fn_decodeNeuralGeometry.m](taskActionGeometry/fn_decodeNeuralGeometry.m); [analysis/taskActionGeometry/fn_fitNeuralGeometry.m](taskActionGeometry/fn_fitNeuralGeometry.m); [analysis/taskActionGeometry/fn_plotNeuralGeometry.m](taskActionGeometry/fn_plotNeuralGeometry.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L103
rawW(:,:,s)=raw./sqrt(sum(raw.^2,1));
% L114
r.meanWeights=mean(rawW,3);
% L115
r.weights=r.meanWeights./sqrt(sum(r.meanWeights.^2,1)); r.weightsRaw=r.weights;
% L127
r.projection.conditionSD=r.projection.conditionSEM*sqrt(R);
% L150
info.accuracy=r.decoding.mean.neuronSummary(:);
% L180
z.axisIndices=reshape(wanted,1,[]); z.nAxes=numel(wanted); x.factors(f)=z;
% L192
samples=cat(2,flat{:}); repeats=reshape(mean(reshape(samples,[],F,R),2,'omitnan'),[],R);
% L193
m.(key)=reshape(mean(repeats,2,'omitnan'),sz);
% L194
se.(key)=reshape(std(repeats,0,2,'omitnan')/sqrt(R),sz);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_crossvalidateNeuralGeometry`**, L1: `function [r,figures]=fn_crossvalidateNeuralGeometry(activity,T,cfg,p)` — FN_CROSSVALIDATENEURALGEOMETRY Whole-trial repeated CV and nested decoders.
  - Operations: L103 `rawW(:,:,s)=raw./sqrt(sum(raw.^2,1));`; L114 `r.meanWeights=mean(rawW,3);`; L115 `r.weights=r.meanWeights./sqrt(sum(r.meanWeights.^2,1)); r.weightsRaw=r.weights;`

- **`subsetSplit`**, L159: `function x=subsetSplit(x,ix)`
  - Operations: L180 `z.axisIndices=reshape(wanted,1,[]); z.nAxes=numel(wanted); x.factors(f)=z;`

- **`averageStruct`**, L184: `function [m,se]=averageStruct(values,F,R)` — Each repeat aggregates all folds before estimating partition-to-partition SEM.
  - Operations: L192 `samples=cat(2,flat{:}); repeats=reshape(mean(reshape(samples,[],F,R),2,'omitnan'),[],R);`; L193 `m.(key)=reshape(mean(repeats,2,'omitnan'),sz);`; L194 `se.(key)=reshape(std(repeats,0,2,'omitnan')/sqrt(R),sz);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/fn_decodeNeuralGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_decodeNeuralGeometry.m](taskActionGeometry/fn_decodeNeuralGeometry.m).

**Purpose / source contract:**

> FN_DECODENEURALGEOMETRY Real-trial single-neuron LDA; no population decoder.
> Choice fits/scores frames -3:-1 before choice. Task uses the selected window.
> The per-time threshold diagnostic is also fitted using training trials only.

**Inputs → outputs (MATLAB signature):**

```matlab
function d=fn_decodeNeuralGeometry(train,test,T,cfg,model,stream)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L16
fullTime=reshape(cfg.time,1,[]);
% L84
d.neuronSummary(:,f)=mean(singleTest(:,win,f),2);
% L85
d.timeResolvedNeuronSummary(:,f)=mean(timeTest(:,win,f),2);
% L86
[~,order]=sort(mean(validation(:,win,f),2),'descend'); d.ranking(:,f)=order;
% L89
d.singleTime(q,:,f)=mean(singleTest(chosen,:,f),1);
% L105
z=reshape(X{c,a},numel(ix),[]); sums=sums+sum(z,2); squares=squares+sum(z.^2,2); N=N+size(z,2);
% L109
m.offset(ix)=sums/N; m.scale(ix)=sqrt(max(0,(squares-sums.^2/N)/(N-1)));
% L111
m.scale(ix)=sqrt(squares/N);
% L116
timeMean(ix,:,c)=mean(X{c,a},3); timeVar(ix,:,c)=var(X{c,a},1,3);
% L124
M=reshape(mean(timeMean(:,win,:),2),n,nc);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_decodeNeuralGeometry`**, L1: `function d=fn_decodeNeuralGeometry(train,test,T,cfg,model,stream)` — FN_DECODENEURALGEOMETRY Real-trial single-neuron LDA; no population decoder. Choice fits/scores frames -3:-1 before choice. Task uses the selected window. The per-time threshold diagnostic is also fitted using training trials only.
  - Operations: L16 `fullTime=reshape(cfg.time,1,[]);`; L84 `d.neuronSummary(:,f)=mean(singleTest(:,win,f),2);`; L85 `d.timeResolvedNeuronSummary(:,f)=mean(timeTest(:,win,f),2);`

- **`singleModel`**, L98: `function m=singleModel(X,T,cfg,model,windows)`
  - Operations: L105 `z=reshape(X{c,a},numel(ix),[]); sums=sums+sum(z,2); squares=squares+sum(z.^2,2); N=N+size(z,2);`; L109 `m.offset(ix)=sums/N; m.scale(ix)=sqrt(max(0,(squares-sums.^2/N)/(N-1)));`; L111 `m.scale(ix)=sqrt(squares/N);`

- **`singleAccuracy`**, L143: `function acc=singleAccuracy(X,T,m,model,timeSpecific)`
  - Operations: L161 `acc(ix,:,f)=acc(ix,:,f)+mean(correct,3)/(2*sum(g==g(c)));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/fn_fitNeuralGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_fitNeuralGeometry.m](taskActionGeometry/fn_fitNeuralGeometry.m).

**Purpose / source contract:**

> FN_FITNEURALGEOMETRY Internal fit/evaluation engine for neural geometry.
> activity: nCondition x nAnimal cells, each neurons x time x trials.
> conditions: matching rows, conditionName plus categorical factor columns.
> One population is formed by concatenating ALL retained neurons across animals.
> Trials are never paired across animals. Noise covariance between animals is
> unobserved and assumed zero. Conditions, not their trial counts, are balanced.
> Axes pool time and trials; projections and variance retain individual bins.
> Optional model evaluates held-out data with fixed training weights and scaling.
> First output has no graphics or input trial arrays. See README.md for math.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures] = fn_fitNeuralGeometry(activity,conditions,cfg,plotCfg,model)
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_addNeuralGeometryTrialSEM.m](taskActionGeometry/fn_addNeuralGeometryTrialSEM.m); [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m); [analysis/taskActionGeometry/fn_plotNeuralGeometry.m](taskActionGeometry/fn_plotNeuralGeometry.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L16
cfg.method=validatestring(cfg.method,{'lda','meanSquared','regression'});
% L17
cfg.normalization=validatestring(cfg.normalization,{'none','zscore','rms'});
% L18
cfg.covariance=validatestring(cfg.covariance,{'diagonal','withinAnimal'});
% L19
cfg.missingAnimal=validatestring(cfg.missingAnimal,{'exclude','error'});
% L20
cfg.separationSummary=validatestring(cfg.separationSummary,{'selected','choiceTask'});
```

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Eigenproblem: A v = λ v (or a generalized eigenproblem); preserve matrix symmetry, eigenvalue ordering and sign conventions.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
cfg.covariance=validatestring(cfg.covariance,{'diagonal','withinAnimal'});
% L67
result.isPseudoPopulation=sum(audit.included)>1;
% L74
for l=1:L, mu(:,l)=mean(pooledMeans(:,g==l),2); end
% L75
D=(mu-mean(mu,2))/sqrt(L);
% L81
weight=1/(L*sum(g==g(c))); d=pooledMeans(ix,c)-mu(ix,g(c));
% L85
B=B+weight*(pooledCov{c,a}+d.^2);
% L102
target=(effect-mean(effect,2))/sqrt(nc);
% L104
base=mean(diagNoise); if base<=0, base=1; end
% L105
ridge=cfg.ridge*base;
% L134
P=reshape(W'*reshape(C,n,[]),K,nt,nc); V=zeros(K,nt,nc); populationNoise=zeros(nt,nc);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_fitNeuralGeometry`**, L1: `function [result,figures] = fn_fitNeuralGeometry(activity,conditions,cfg,plotCfg,model)` — FN_FITNEURALGEOMETRY Internal fit/evaluation engine for neural geometry. activity: nCondition x nAnimal cells, each neurons x time x trials. conditions: matching rows, conditionName plus categorical factor columns. One population is formed by concatenating ALL retained neurons across animals.
  - Operations: L18 `cfg.covariance=validatestring(cfg.covariance,{'diagonal','withinAnimal'});`; L67 `result.isPseudoPopulation=sum(audit.included)>1;`; L74 `for l=1:L, mu(:,l)=mean(pooledMeans(:,g==l),2); end`

- **`fillOptions`**, L248: `function cfg=fillOptions(cfg,defaults)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`factorDesign`**, L257: `function [D,columns,groups,levels]=factorDesign(T,vars)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`prepare`**, L271: `function [X,C,M,covariances,normInfo,neurons,audit,time,counts]=prepare(activity,cfg,model)`
  - Operations: L277 `X=cell(nc,na); meanCells=cell(na,1); poolCells=meanCells; covariances=X;`; L292 `time=reshape(cfg.time,1,[]);`; L311 `valid=valid&all(reshape(isfinite(X{c,a}),nn,[]),2);`

- **`solveNoise`**, L355: `function V=solveNoise(Y,blocks,indices,diagonal,method)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fitAxes`**, L364: `function [U,scores]=fitAxes(D,inverse,cfg)`
  - Operations: L365 `n=size(D,1); U=zeros(n,0); scores=zeros(0,1); base=norm(D,'fro');`; L369 `if norm(R,'fro')<=cfg.tolerance*base, break; end`; L378 `H=(D'*V+V'*D)/2; [Q,E]=eig(H,'vector');`

- **`varianceMetrics`**, L390: `function out=varianceMetrics(P,V,C,D,columns,groups,nf)`
  - Operations: L392 `centered=P-mean(P,3); signal=mean(centered.^2,3); noise=mean(V,3);`; L395 `'conditionSignalByTime',signal,'total',mean(total,2));`; L397 `contribution=centered.^2/nc;`

- **`safeDivide`**, L433: `function y=safeDivide(a,b)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/fn_neuralGeometryConfig.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m).

**Purpose / source contract:**

> FN_NEURALGEOMETRYCONFIG Analysis and display options for pooled neurons.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg] = fn_neuralGeometryConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.method='lda';              % 'lda', 'meanSquared', or 'regression'
% L4
cfg.nAxes=3;                   % Per variable; stop if residual signal vanishes.
% L5
cfg.normalization='none';      % 'none', 'zscore', or 'rms'; pooled time/trials.
% L6
cfg.covariance='diagonal';     % LDA: 'diagonal' or 'withinAnimal' full blocks.
% L7
cfg.ridge=1e-3;                % Relative within-group covariance regularization.
% L8
cfg.tolerance=1e-9;            % Relative stopping threshold for residual signal.
% L9
cfg.variables=strings(0,1);    % []: all table columns except conditionName.
% L10
cfg.time=[];                   % Explicit seconds, one entry per time bin.
% L11
cfg.frameRate=15;
% L12
cfg.eventFrame=31;
% L13
cfg.timeWindow=[];             % []: all bins; otherwise [start end] seconds.
% L14
cfg.separationTimeWindow=[];   % Summary bars only: inclusive [start end] seconds.
% L15
cfg.separationTimePoints=[];   % Alternatively, exact bin times in seconds (noncontiguous OK).
% L16
cfg.separationSummary='selected'; % 'choiceTask': fixed action-choice, task-choice, task-post bars.
% L17
cfg.animalLabels=strings(0,1);
% L18
cfg.missingAnimal='exclude';   % 'exclude' or 'error' if any condition is empty.
% L19
cfg.dropNonfiniteNeurons=true; % Drop a neuron across ALL analyzed conditions.
% L20
cfg.verbose=true;
% L21
cfg.crossValidate=true;        % LDA only; false restores descriptive full-data fits.
% L22
cfg.cvFolds=5;                 % Whole trials, stratified by animal and condition.
% L23
cfg.cvRepeats=5;               % Independent partitions; SEM across repeat means.
% L24
cfg.cvSeed=1;
% L25
cfg.decode=true;               % Real-trial single-neuron binary LDA decoders.
% L26
cfg.decoderTopFractions=[0.10 0.25];
% L27
cfg.decoderFractions=[];       % Deprecated/ignored; retained for saved cfg compatibility.
% L28
cfg.decoderInnerFolds=3;       % Training-only ranking for top-group time courses.
% L29
cfg.decoderChoiceVariable='action';
% L30
cfg.decoderWindowFrames=3;     % Fixed -3:-1, excluding choice frame; requires 15 Hz dffChoice.
% L31
cfg.decoderPseudoTrials=[];    % Deprecated/ignored; no pseudo-population decoding.
% L34
plotCfg.makePlot=true;
% L35
plotCfg.visible=true;
% L36
plotCfg.savePath='';           % PNG + editable FIG folder; visible=false saves without display.
% L37
plotCfg.prefix='neuralGeometry';
% L38
plotCfg.trialTypes=strings(0,1); % Condition names for extra traces; []: skip.
% L39
plotCfg.projectionError='trialsem'; % Trial SEM; 'sem' retains CV-repeat SEM, 'sd' repeat SD, 'none'.
% L40
plotCfg.trajectory='none';     % Separate figure: '3d', '2d', 'both', or 'none'; ALL conditions.
% L41
plotCfg.trajectoryAxes=[];     % []: first 3 per factor + same-rank cross-factor pairs; or custom triplet.
% L42
plotCfg.similarity='cosine';    % Also 'correlation' (Pearson) or unsigned 'angle'.
% L43
plotCfg.showConditionContribution=false; % Include condition-contribution heatmap and time courses.
% L44
plotCfg.columns=6;             % Maximum subplot columns (at least 3).
% L45
plotCfg.figureWidth=1800;      % Pixels; height grows with the number of rows.
% L46
plotCfg.rowHeight=280;         % Pixels per subplot row.
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L6
cfg.covariance='diagonal';     % LDA: 'diagonal' or 'withinAnimal' full blocks.
% L7
cfg.ridge=1e-3;                % Relative within-group covariance regularization.
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_neuralGeometryConfig`**, L1: `function [cfg,plotCfg] = fn_neuralGeometryConfig()` — FN_NEURALGEOMETRYCONFIG Analysis and display options for pooled neurons.
  - Operations: L6 `cfg.covariance='diagonal';     % LDA: 'diagonal' or 'withinAnimal' full blocks.`; L7 `cfg.ridge=1e-3;                % Relative within-group covariance regularization.`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/fn_neuralGeometryTrialSEM.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_neuralGeometryTrialSEM.m](taskActionGeometry/fn_neuralGeometryTrialSEM.m).

**Purpose / source contract:**

> Trial SEM conditional on fitted axes. Equal-condition marginalization.
> Combine disjoint held-out folds; RMS across repeats (trials are reused).

**Inputs → outputs (MATLAB signature):**

```matlab
function band=fn_neuralGeometryTrialSEM(r,k,rows)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L6
band=reshape(sqrt(sum(r.projection.conditionTrialSEM(k,:,rows).^2,3))/numel(rows),1,[]);
% L12
variance=zeros(numel(r.time),F*R);
% L16
variance(:,s)=reshape(sum(p.conditionSEM(k,:,rows).^2,3)/numel(rows)^2,[],1);
% L18
repeatVariance=reshape(sum(reshape(variance,[],F,R),2)/F^2,[],R);
% L19
band=sqrt(mean(repeatVariance,2))';
% L21
band=reshape(sqrt(sum(r.projection.conditionSEM(k,:,rows).^2,3))/numel(rows),1,[]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_neuralGeometryTrialSEM`**, L1: `function band=fn_neuralGeometryTrialSEM(r,k,rows)` — Trial SEM conditional on fitted axes. Equal-condition marginalization. Combine disjoint held-out folds; RMS across repeats (trials are reused).
  - Operations: L6 `band=reshape(sqrt(sum(r.projection.conditionTrialSEM(k,:,rows).^2,3))/numel(rows),1,[]);`; L12 `variance=zeros(numel(r.time),F*R);`; L16 `variance(:,s)=reshape(sum(p.conditionSEM(k,:,rows).^2,3)/numel(rows)^2,[],1);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/fn_plotNeuralGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/fn_plotNeuralGeometry.m](taskActionGeometry/fn_plotNeuralGeometry.m).

**Purpose / source contract:**

> FN_PLOTNEURALGEOMETRY Plot a saved result without loading neural trials again.
> Graphics are always separate from r. Hidden saved plots are closed.
> Grouped outputs: activity, projections, variance, and optional trajectories.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files] = fn_plotNeuralGeometry(r,p)
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m); [analysis/taskActionGeometry/fn_neuralGeometryTrialSEM.m](taskActionGeometry/fn_neuralGeometryTrialSEM.m); [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L13
p.trajectory=validatestring(p.trajectory,{'none','3d','2d','both'});
% L14
p.similarity=validatestring(p.similarity,{'correlation','angle','cosine'});
% L15
p.projectionError=validatestring(p.projectionError,{'trialsem','sem','sd','none'});
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L58
Y=mean(r.conditionMeans(:,:,rows),3); color=palette(l,:);
% L65
mu=mean(Y,1); se=std(Y,0,1)/sqrt(size(Y,1));
% L109
mu=reshape(F.marginalProjection(local,:,l),1,[]);
% L124
for c=reshape(selected,1,[])
% L125
mu=reshape(r.projection.conditionMean(k,:,c),1,[]);
% L151
projected=var(reshape(r.projection.conditionMean,K,numel(time)*nc),1,2);
% L152
population=sum(var(reshape(r.conditionMeans,height(r.neurons),numel(time)*nc),1,2));
% L154
noise=mean(r.variance.populationTotalVarianceByTime- ...
% L172
variableSummary=reshape(mean(energy,2),K,nf)./pooledPopulation;
% L184
varianceRows=ceil(K/cols);
```

**File / serialization boundaries:**

- L428: `exportgraphics(fig,file,'Resolution',150); files.(name)=file;`
- L429: `savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotNeuralGeometry`**, L1: `function [figures,files] = fn_plotNeuralGeometry(r,p)` — FN_PLOTNEURALGEOMETRY Plot a saved result without loading neural trials again. Graphics are always separate from r. Hidden saved plots are closed. Grouped outputs: activity, projections, variance, and optional trajectories.
  - Operations: L58 `Y=mean(r.conditionMeans(:,:,rows),3); color=palette(l,:);`; L65 `mu=mean(Y,1); se=std(Y,0,1)/sqrt(size(Y,1));`; L109 `mu=reshape(F.marginalProjection(local,:,l),1,[]);`

- **`newFigure`**, L417: `function [fig,tiles]=newFigure(name,nPanels,nColumns)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`finish`**, L423: `function finish(fig,name)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`projectionBand`**, L435: `function band=projectionBand(r,k,rows,mode)`
  - Operations: L442 `for s=1:S, Y(:,s)=reshape(mean(cv.splits{s}.projection.conditionMean(k,:,rows),3),[],1); end`; L443 `Y=reshape(mean(reshape(Y,[],cv.nFolds,cv.nRepeats),2),[],cv.nRepeats);`; L444 `band=std(Y,0,2)';`

- **`drawBand`**, L463: `function drawBand(ax,x,mu,se,color)`
  - Operations: L464 `x=reshape(x,1,[]); mu=reshape(mu,1,[]); se=reshape(se,1,[]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/taskActionGeometry/legacy/example_expertTaskActionGeometry.m`

**Role:** MATLAB script. **Source:** [analysis/taskActionGeometry/legacy/example_expertTaskActionGeometry.m](taskActionGeometry/legacy/example_expertTaskActionGeometry.m).

**Purpose / source contract:**

> Start from your expert curation output and existing Animal object a.
> Add analysis/taskActionGeometry to your MATLAB path.
> If selection has already run, KEEP that curated output and its sessions.
> Otherwise:
> cfg=fn_expertTrialSelectionConfig();
> curated=a.fn_prepareTrialData(cfg);
> 
> Load neural arrays once (this is the step that reads the large neural file).

**Execution sections (source order):**

1. L1: Start from your expert curation output and existing Animal object a.
2. L13: Compare stimulus sets and choices within the interleaved period.
3. L26: Inspect ranked axes and held-out performance.
4. L35: Optional: one static axis per binary factor, after window averaging.
5. L40: Optional: compare recorded context for the SAME T1 stimuli.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m](taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m); [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m](taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L29
varianceTable=linear.variance;
```

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m](taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m).

**Purpose / source contract:**

> FN_ANALYZETASKACTIONMANIFOLD Geometry of task/action population trajectories.
> Each time bin is a POINT in neuron space, not an independent replicate.
> Quantitative distances use the full neuron space. PCA is display only.
> Input: 4 x animal cells (T1L,T1R,T2L,T2R), or a curated neural structure.

**Inputs → outputs (MATLAB signature):**

```matlab
function result=fn_analyzeTaskActionManifold(curated,opts)
```

**Direct named dependencies:** [analysis/taskActionGeometry/legacy/fn_prepareTaskActionData.m](taskActionGeometry/legacy/fn_prepareTaskActionData.m); [analysis/taskActionGeometry/legacy/fn_taskActionBasis.m](taskActionGeometry/legacy/fn_taskActionBasis.m); [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m); [analysis/taskActionGeometry/legacy/fn_taskActionMarginals.m](taskActionGeometry/legacy/fn_taskActionMarginals.m); [analysis/taskActionGeometry/legacy/fn_taskActionOverlap.m](taskActionGeometry/legacy/fn_taskActionOverlap.m); [analysis/taskActionGeometry/legacy/fn_taskActionPopulationMeans.m](taskActionGeometry/legacy/fn_taskActionPopulationMeans.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L11
n=size(C,1); nt=size(C,2); P=reshape(C,n,[]); Z=W*P;
% L17
CW=reshape(Z,n,nt,4); M=fn_taskActionMarginals(CW);
% L29
sum(M.task.^2,1)'/n,sum(M.action.^2,1)'/n,sum(M.interaction.^2,1)'/n, ...
% L32
result.interactionFraction=sum(M.interaction.^2,'all')/max( ...
% L33
sum(M.task.^2+M.action.^2+M.interaction.^2,'all'),eps);
% L35
center=mean(Z,2); [U,S,~]=svd(Z-center,'econ'); nPC=min(3,size(U,2));
% L38
'coordinates',reshape(coordinates,3,nt,4),'axes',U(:,1:nPC), ...
% L39
'varianceFraction',diag(S).^2/max(sum(diag(S).^2),eps));
% L42
tangent=diff(CW(:,:,g),1,2); arc(g)=sum(sqrt(sum(tangent.^2,1)/n));
% L43
if nt>2, turning(g)=mean(fn_angle(tangent(:,1:end-1),tangent(:,2:end)),'omitnan'); end
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeTaskActionManifold`**, L1: `function result=fn_analyzeTaskActionManifold(curated,opts)` — FN_ANALYZETASKACTIONMANIFOLD Geometry of task/action population trajectories. Each time bin is a POINT in neuron space, not an independent replicate. Quantitative distances use the full neuron space. PCA is display only. Input: 4 x animal cells (T1L,T1R,T2L,T2R), or a curated neural structure.
  - Operations: L11 `n=size(C,1); nt=size(C,2); P=reshape(C,n,[]); Z=W*P;`; L17 `CW=reshape(Z,n,nt,4); M=fn_taskActionMarginals(CW);`; L29 `sum(M.task.^2,1)'/n,sum(M.action.^2,1)'/n,sum(M.interaction.^2,1)'/n, ...`

- **`fn_angle`**, L106: `function angle=fn_angle(A,B)`
  - Operations: L107 `denominator=sqrt(sum(A.^2,1).*sum(B.^2,1));`; L108 `c=sum(A.*B,1)./denominator; c(denominator<=eps)=NaN;`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m](taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m).

**Purpose / source contract:**

> FN_ANALYZETASKACTIONSUBSPACES Ranked task/action axes from balanced contrasts.
> Input: 4 x animal cells of neuron x time x trials, ordered T1L,T1R,T2L,T2R.
> Also accepts the output of a.fn_prepareNeuralData(curated).
> SVD maximizes contrast energy, not classification accuracy. Each factor has
> its own orthonormal basis; task and action bases are NOT forced orthogonal.

**Inputs → outputs (MATLAB signature):**

```matlab
function result=fn_analyzeTaskActionSubspaces(curated,opts)
```

**Direct named dependencies:** [analysis/taskActionGeometry/legacy/fn_prepareTaskActionData.m](taskActionGeometry/legacy/fn_prepareTaskActionData.m); [analysis/taskActionGeometry/legacy/fn_taskActionBasis.m](taskActionGeometry/legacy/fn_taskActionBasis.m); [analysis/taskActionGeometry/legacy/fn_taskActionMarginals.m](taskActionGeometry/legacy/fn_taskActionMarginals.m); [analysis/taskActionGeometry/legacy/fn_taskActionOverlap.m](taskActionGeometry/legacy/fn_taskActionOverlap.m); [analysis/taskActionGeometry/legacy/fn_taskActionPopulationMeans.m](taskActionGeometry/legacy/fn_taskActionPopulationMeans.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L15
name=factors{f}; energy(f)=sum(M.(name).^2,'all');
% L18
result.(name).trajectories=reshape(U'*reshape(C,size(C,1),[]),size(U,2),size(C,2),4);
% L20
fraction=energy/max(sum(energy),eps);
% L21
result.variance=table(string(factors(:)),energy,fraction, ...
% L28
if energy(g)>0, capture(f,g)=sum((U'*M.(factors{g})).^2,'all')/energy(g); end
% L40
denominator=sum(MB.(name).^2,'all');
% L44
scores(s,r,f)=1-sum((MB.(name)-prediction).^2,'all')/denominator;
% L50
'meanPredictiveVariance',reshape(mean(scores,1,'omitnan'),opts.nComponents,3), ...
% L51
'sdPredictiveVariance',reshape(std(scores,0,1,'omitnan'),opts.nComponents,3), ...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeTaskActionSubspaces`**, L1: `function result=fn_analyzeTaskActionSubspaces(curated,opts)` — FN_ANALYZETASKACTIONSUBSPACES Ranked task/action axes from balanced contrasts. Input: 4 x animal cells of neuron x time x trials, ordered T1L,T1R,T2L,T2R. Also accepts the output of a.fn_prepareNeuralData(curated). SVD maximizes contrast energy, not classification accuracy. Each factor has
  - Operations: L15 `name=factors{f}; energy(f)=sum(M.(name).^2,'all');`; L18 `result.(name).trajectories=reshape(U'*reshape(C,size(C,1),[]),size(U,2),size(C,2),4);`; L20 `fraction=energy/max(sum(energy),eps);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/taskActionGeometry/legacy/fn_prepareTaskActionCells.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_prepareTaskActionCells.m](taskActionGeometry/legacy/fn_prepareTaskActionCells.m).

**Purpose / source contract:**

> FN_PREPARETASKACTIONCELLS Raw cells: rows T1L,T1R,T2L,T2R; columns animals.
> Entries are tracked-neuron x time x trial arrays. Counts may differ freely.
> All four entries within one animal must have identical neuron row identities.

**Inputs → outputs (MATLAB signature):**

```matlab
function [data,opts]=fn_prepareTaskActionCells(activity,opts)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L5
if isvector(activity)&&numel(activity)==4, activity=reshape(activity,4,1); end
% L47
X=cat(3,X{:}); finite=all(reshape(isfinite(X),nNeuron,[]),2);
% L55
X=X(finite,:,:); if opts.averageTime, X=mean(X,2); end
% L68
if opts.averageTime, time=mean(time); end
% L73
'isPseudoPopulation',sum(kept)>1,'animalLabels',labels(kept), ...
% L76
data.counts=table(cellNames,sum(counts(:,kept),2),nan(4,1), ...
% L82
fprintf('Geometry: %d neurons from %d animals; independent trial halves within each animal.\n',height(neurons),sum(kept));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareTaskActionCells`**, L1: `function [data,opts]=fn_prepareTaskActionCells(activity,opts)` — FN_PREPARETASKACTIONCELLS Raw cells: rows T1L,T1R,T2L,T2R; columns animals. Entries are tracked-neuron x time x trial arrays. Counts may differ freely. All four entries within one animal must have identical neuron row identities.
  - Operations: L5 `if isvector(activity)&&numel(activity)==4, activity=reshape(activity,4,1); end`; L47 `X=cat(3,X{:}); finite=all(reshape(isfinite(X),nNeuron,[]),2);`; L55 `X=X(finite,:,:); if opts.averageTime, X=mean(X,2); end`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/legacy/fn_prepareTaskActionData.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_prepareTaskActionData.m](taskActionGeometry/legacy/fn_prepareTaskActionData.m).

**Purpose / source contract:**

> FN_PREPARETASKACTIONDATA Accept raw 4 x animal cells or a curated structure.

**Inputs → outputs (MATLAB signature):**

```matlab
function [data,opts]=fn_prepareTaskActionData(curated,opts)
```

**Direct named dependencies:** [analysis/taskActionGeometry/legacy/fn_prepareTaskActionCells.m](taskActionGeometry/legacy/fn_prepareTaskActionCells.m); [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L69
excludedLabelCount=sum(~keep); task=task(keep); T=T(keep,:); X=X(:,:,keep);
% L81
finite=all(reshape(isfinite(X),numel(ids),[]),2);
% L86
if opts.averageTime, X=mean(X,2); time=mean(time); end
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_prepareTaskActionData`**, L1: `function [data,opts]=fn_prepareTaskActionData(curated,opts)` — FN_PREPARETASKACTIONDATA Accept raw 4 x animal cells or a curated structure.
  - Operations: L69 `excludedLabelCount=sum(~keep); task=task(keep); T=T(keep,:); X=X(:,:,keep);`; L81 `finite=all(reshape(isfinite(X),numel(ids),[]),2);`; L86 `if opts.averageTime, X=mean(X,2); time=mean(time); end`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/legacy/fn_taskActionBasis.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionBasis.m](taskActionGeometry/legacy/fn_taskActionBasis.m).

**Purpose / source contract:**

> FN_TASKACTIONBASIS Ordered axes maximize captured marginal signal energy.

**Inputs → outputs (MATLAB signature):**

```matlab
function result=fn_taskActionBasis(M,nComponents)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L3
[U,S,~]=svd(M,'econ'); values=diag(S); energy=sum(values.^2);
% L5
r=min(nComponents,sum(values>tolerance));
% L13
result.varianceFraction=values(1:r).^2/energy;
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionBasis`**, L1: `function result=fn_taskActionBasis(M,nComponents)` — FN_TASKACTIONBASIS Ordered axes maximize captured marginal signal energy.
  - Operations: L3 `[U,S,~]=svd(M,'econ'); values=diag(S); energy=sum(values.^2);`; L5 `r=min(nComponents,sum(values>tolerance));`; L13 `result.varianceFraction=values(1:r).^2/energy;`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m).

**Purpose / source contract:**

> FN_TASKACTIONGEOMETRYCONFIG Options shared by linear and trajectory analyses.

**Inputs → outputs (MATLAB signature):**

```matlab
function opts=fn_taskActionGeometryConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionGeometryConfig`**, L1: `function opts=fn_taskActionGeometryConfig()` — FN_TASKACTIONGEOMETRYCONFIG Options shared by linear and trajectory analyses.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/taskActionGeometry/legacy/fn_taskActionMarginals.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionMarginals.m](taskActionGeometry/legacy/fn_taskActionMarginals.m).

**Purpose / source contract:**

> FN_TASKACTIONMARGINALS Balanced contrasts; columns retain the time bins.

**Inputs → outputs (MATLAB signature):**

```matlab
function M=fn_taskActionMarginals(C)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L6
grand=mean(C,3);
% L7
M.time=2*(grand-mean(grand,2)); % Scaling makes sum of energies equal total SS.
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionMarginals`**, L1: `function M=fn_taskActionMarginals(C)` — FN_TASKACTIONMARGINALS Balanced contrasts; columns retain the time bins.
  - Operations: L6 `grand=mean(C,3);`; L7 `M.time=2*(grand-mean(grand,2)); % Scaling makes sum of energies equal total SS.`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/legacy/fn_taskActionMeans.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionMeans.m](taskActionGeometry/legacy/fn_taskActionMeans.m).

**Purpose / source contract:**

> FN_TASKACTIONMEANS Equal-weight 2x2 cell means and shared neuron scaling.

**Inputs → outputs (MATLAB signature):**

```matlab
function [C,transform,Y]=fn_taskActionMeans(X,group,normalization,transform)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L4
flat=reshape(X,size(X,1),[]);
% L7
transform.offset=mean(flat,2); transform.scale=std(flat,0,2);
% L9
transform.scale=sqrt(mean(flat.^2,2));
% L15
for g=1:4, C(:,:,g)=mean(Y(:,:,group==g),3); end
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionMeans`**, L1: `function [C,transform,Y]=fn_taskActionMeans(X,group,normalization,transform)` — FN_TASKACTIONMEANS Equal-weight 2x2 cell means and shared neuron scaling.
  - Operations: L4 `flat=reshape(X,size(X,1),[]);`; L7 `transform.offset=mean(flat,2); transform.scale=std(flat,0,2);`; L9 `transform.scale=sqrt(mean(flat.^2,2));`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/legacy/fn_taskActionNoiseMetric.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionNoiseMetric.m](taskActionGeometry/legacy/fn_taskActionNoiseMetric.m).

**Purpose / source contract:**

> FN_TASKACTIONNOISEMETRIC Estimate one noise metric from training trials only.
> Residuals subtract each task/action/time mean. Time samples contribute to
> covariance estimation, but are never treated as independent CV partitions.

**Inputs → outputs (MATLAB signature):**

```matlab
function [W,info]=fn_taskActionNoiseMetric(Y,group,C,opts)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L7
R=reshape(R,n,[]);
% L9
variance=sum(R.^2,2)/max(dof,1);
% L11
if ~isempty(positive), base=mean(positive); end
% L12
ridge=opts.noiseRidge*base;
% L15
W=diag(1./sqrt(variance+ridge));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionNoiseMetric`**, L1: `function [W,info]=fn_taskActionNoiseMetric(Y,group,C,opts)` — FN_TASKACTIONNOISEMETRIC Estimate one noise metric from training trials only. Residuals subtract each task/action/time mean. Time samples contribute to covariance estimation, but are never treated as independent CV partitions.
  - Operations: L7 `R=reshape(R,n,[]);`; L9 `variance=sum(R.^2,2)/max(dof,1);`; L11 `if ~isempty(positive), base=mean(positive); end`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/legacy/fn_taskActionOverlap.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionOverlap.m](taskActionGeometry/legacy/fn_taskActionOverlap.m).

**Purpose / source contract:**

> FN_TASKACTIONOVERLAP Principal angles between independently fitted bases.

**Inputs → outputs (MATLAB signature):**

```matlab
function overlap=fn_taskActionOverlap(U,V)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L3
c=min(1,max(0,svd(U'*V)));
% L6
if ~isempty(c), overlap.meanSquaredCosine=mean(c.^2); end
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionOverlap`**, L1: `function overlap=fn_taskActionOverlap(U,V)` — FN_TASKACTIONOVERLAP Principal angles between independently fitted bases.
  - Operations: L3 `c=min(1,max(0,svd(U'*V)));`; L6 `if ~isempty(c), overlap.meanSquaredCosine=mean(c.^2); end`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/taskActionGeometry/legacy/fn_taskActionPopulationMeans.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionPopulationMeans.m](taskActionGeometry/legacy/fn_taskActionPopulationMeans.m).

**Purpose / source contract:**

> FN_TASKACTIONPOPULATIONMEANS Concatenate neuron means, never unrelated trials.
> stream=[] fits all trials. Otherwise split independently within each animal.

**Inputs → outputs (MATLAB signature):**

```matlab
function [A,B,transform,W,noise,split]=fn_taskActionPopulationMeans(data,opts,stream,withNoise)
```

**Direct named dependencies:** [analysis/taskActionGeometry/legacy/fn_taskActionMeans.m](taskActionGeometry/legacy/fn_taskActionMeans.m); [analysis/taskActionGeometry/legacy/fn_taskActionNoiseMetric.m](taskActionGeometry/legacy/fn_taskActionNoiseMetric.m); [analysis/taskActionGeometry/legacy/fn_taskActionSplit.m](taskActionGeometry/legacy/fn_taskActionSplit.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionPopulationMeans`**, L1: `function [A,B,transform,W,noise,split]=fn_taskActionPopulationMeans(data,opts,stream,withNoise)` — FN_TASKACTIONPOPULATIONMEANS Concatenate neuron means, never unrelated trials. stream=[] fits all trials. Otherwise split independently within each animal.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometry/legacy/fn_taskActionSplit.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/fn_taskActionSplit.m](taskActionGeometry/legacy/fn_taskActionSplit.m).

**Purpose / source contract:**

> FN_TASKACTIONSPLIT Split whole trials/sessions, never individual time samples.

**Inputs → outputs (MATLAB signature):**

```matlab
function [train,test]=fn_taskActionSplit(data,opts,stream)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskActionSplit`**, L1: `function [train,test]=fn_taskActionSplit(data,opts,stream)` — FN_TASKACTIONSPLIT Split whole trials/sessions, never individual time samples.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Record RNG and sampled indices; compare fixed splits before stochastic refits.

### `analysis/taskActionGeometry/legacy/tests/testTaskActionGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/legacy/tests/testTaskActionGeometry.m](taskActionGeometry/legacy/tests/testTaskActionGeometry.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTaskActionGeometry
```

**Direct named dependencies:** [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m](taskActionGeometry/legacy/fn_analyzeTaskActionManifold.m); [analysis/taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m](taskActionGeometry/legacy/fn_analyzeTaskActionSubspaces.m); [analysis/taskActionGeometry/legacy/fn_prepareTaskActionData.m](taskActionGeometry/legacy/fn_prepareTaskActionData.m); [analysis/taskActionGeometry/legacy/fn_taskActionGeometryConfig.m](taskActionGeometry/legacy/fn_taskActionGeometryConfig.m); [analysis/taskActionGeometry/legacy/fn_taskActionMeans.m](taskActionGeometry/legacy/fn_taskActionMeans.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L14
verifyEqual(tc,sum(r.variance.fractionOfConditionMeanVariance),1,'AbsTol',1e-12);
% L15
C=r.conditionMeans; centered=C-mean(reshape(C,size(C,1),[]),2);
% L16
verifyEqual(tc,sum(r.variance.energy),sum(centered.^2,'all'),'RelTol',1e-12);
% L51
verifyGreaterThan(tc,mean(r.cv.factorEnergy(:,1)),0);
% L82
verifyEqual(tc,mean(reshape(Y,8,[]),2),zeros(8,1),'AbsTol',1e-12);
% L83
verifyEqual(tc,std(reshape(Y,8,[]),0,2),ones(8,1),'AbsTol',1e-12);
% L103
verifyGreaterThan(tc,mean(r.cv.factorEnergy(:,2)),0);
% L135
expected=cat(1,cat(3,mean(X{1,1},3),mean(X{2,1},3),mean(X{3,1},3),mean(X{4,1},3)), ...
% L136
cat(3,mean(X{1,2},3),mean(X{2,2},3),mean(X{3,2},3),mean(X{4,2},3)));
% L146
verifyEqual(tc,numel(s.trainRows)+numel(s.testRows),sum(cellfun(@(x)size(x,3),X(:,a))));
```

**File / serialization boundaries:**

- L122: `exportgraphics(r.figures,fullfile(tempdir,'taskActionLinearTest.png'));`
- L123: `exportgraphics(m.figures,fullfile(tempdir,'taskActionManifoldTest.png'));`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTaskActionGeometry`**, L1: `function tests=testTaskActionGeometry`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`teardownOnce`**, L7: `function teardownOnce(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testKnownAxesAndVariance`**, L10: `function testKnownAxesAndVariance(tc)`
  - Operations: L14 `verifyEqual(tc,sum(r.variance.fractionOfConditionMeanVariance),1,'AbsTol',1e-12);`; L15 `C=r.conditionMeans; centered=C-mean(reshape(C,size(C,1),[]),2);`; L16 `verifyEqual(tc,sum(r.variance.energy),sum(centered.^2,'all'),'RelTol',1e-12);`

- **`testStaticRank`**, L24: `function testStaticRank(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testParallelAndOverlappingCodes`**, L30: `function testParallelAndOverlappingCodes(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCrossvalidatedDistances`**, L44: `function testCrossvalidatedDistances(tc)`
  - Operations: L51 `verifyGreaterThan(tc,mean(r.cv.factorEnergy(:,1)),0);`

- **`testNegativeDistancesRetained`**, L53: `function testNegativeDistancesRetained(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testInteraction`**, L59: `function testInteraction(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testFilteringAndDedup`**, L69: `function testFilteringAndDedup(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTrainingNormalization`**, L79: `function testTrainingNormalization(tc)`
  - Operations: L82 `verifyEqual(tc,mean(reshape(Y,8,[]),2),zeros(8,1),'AbsTol',1e-12);`; L83 `verifyEqual(tc,std(reshape(Y,8,[]),0,2),ones(8,1),'AbsTol',1e-12);`

- **`testContextAndMissingCells`**, L87: `function testContextAndMissingCells(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testNoiseMetricOptions`**, L99: `function testNoiseMetricOptions(tc)`
  - Operations: L103 `verifyGreaterThan(tc,mean(r.cv.factorEnergy(:,2)),0);`

- **`testSessionSplitRequiresIndependentSessions`**, L105: `function testSessionSplitRequiresIndependentSessions(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPlotSmoke`**, L116: `function testPlotSmoke(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testRawCellsUnequalTrialsAndNeuronMapping`**, L126: `function testRawCellsUnequalTrialsAndNeuronMapping(tc)`
  - Operations: L135 `expected=cat(1,cat(3,mean(X{1,1},3),mean(X{2,1},3),mean(X{3,1},3),mean(X{4,1},3)), ...`; L136 `cat(3,mean(X{1,2},3),mean(X{2,2},3),mean(X{3,2},3),mean(X{4,2},3)));`; L146 `verifyEqual(tc,numel(s.trainRows)+numel(s.testRows),sum(cellfun(@(x)size(x,3),X(:,a))));`

- **`testRawCellsManifoldAndNoiseBlocks`**, L149: `function testRawCellsManifoldAndNoiseBlocks(tc)`
  - Operations: L161 `verifyGreaterThan(tc,mean(r.cv.factorEnergy(:,1)),0);`

- **`testRawCellsExclusionsAndFilters`**, L163: `function testRawCellsExclusionsAndFilters(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testRawCellsSingleAnimalMatchesCurated`**, L175: `function testRawCellsSingleAnimalMatchesCurated(tc)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L182: `function [c,o]=fixture(noise)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/tests/testCrossvalidatedGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/tests/testCrossvalidatedGeometry.m](taskActionGeometry/tests/testCrossvalidatedGeometry.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testCrossvalidatedGeometry
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_analyzeNeuralGeometry.m](taskActionGeometry/fn_analyzeNeuralGeometry.m); [analysis/taskActionGeometry/fn_decodeNeuralGeometry.m](taskActionGeometry/fn_decodeNeuralGeometry.m); [analysis/taskActionGeometry/fn_fitNeuralGeometry.m](taskActionGeometry/fn_fitNeuralGeometry.m); [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m); [analysis/taskActionGeometry/fn_neuralGeometryTrialSEM.m](taskActionGeometry/fn_neuralGeometryTrialSEM.m); [analysis/taskActionGeometry/fn_plotNeuralGeometry.m](taskActionGeometry/fn_plotNeuralGeometry.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L8
p.makePlot=false;
% L174
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
% L175
p.trialTypes=t.TestData.T.conditionName; p.trajectory='2d'; p.showConditionContribution=true;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L46
pooled=[pooled reshape(X{c,a}(:,:,keep),6,[])]; %#ok<AGROW>
% L48
verifyEqual(t,m.normalization.offset(ix),mean(pooled,2),'AbsTol',1e-12);
% L49
verifyEqual(t,m.normalization.scale(ix),std(pooled,0,2),'AbsTol',1e-12);
% L51
C=[C;(mean(X{1,a}(:,:,mask),3)-m.normalization.offset(ix))./m.normalization.scale(ix)]; %#ok<AGROW>
% L60
v=cat(2,v{:}); repeat=reshape(mean(reshape(v,[],5,2),2),[],2);
% L61
verifyEqual(t,r.variance.pooledTrialMeanFraction,mean(repeat,2),'AbsTol',1e-12);
% L62
verifyEqual(t,cv.varianceSEM.pooledTrialMeanFraction,std(repeat,0,2)/sqrt(2),'AbsTol',1e-12);
% L63
verifyEqual(t,r.meanWeights,mean(cv.rawUnitWeightsBySplit,3),'AbsTol',1e-12);
% L64
verifyEqual(t,sum(r.weights.^2,1),ones(1,size(r.weights,2)),'AbsTol',1e-12);
% L82
means(:,:,k)=mean(x,3); %#ok<AGROW>
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testCrossvalidatedGeometry`**, L1: `function tests=testCrossvalidatedGeometry`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testWholeTrialDisjointFolds`**, L22: `function testWholeTrialDisjointFolds(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTrainingNormalizationAndHeldOutProjection`**, L39: `function testTrainingNormalizationAndHeldOutProjection(t)`
  - Operations: L46 `pooled=[pooled reshape(X{c,a}(:,:,keep),6,[])]; %#ok<AGROW>`; L48 `verifyEqual(t,m.normalization.offset(ix),mean(pooled,2),'AbsTol',1e-12);`; L49 `verifyEqual(t,m.normalization.scale(ix),std(pooled,0,2),'AbsTol',1e-12);`

- **`testRepeatSEMAndMeanDirections`**, L55: `function testRepeatSEMAndMeanDirections(t)`
  - Operations: L60 `v=cat(2,v{:}); repeat=reshape(mean(reshape(v,[],5,2),2),[],2);`; L61 `verifyEqual(t,r.variance.pooledTrialMeanFraction,mean(repeat,2),'AbsTol',1e-12);`; L62 `verifyEqual(t,cv.varianceSEM.pooledTrialMeanFraction,std(repeat,0,2)/sqrt(2),'AbsTol',1e-12);`

- **`testSelectedSeparationCV`**, L73: `function testSelectedSeparationCV(t)`
  - Operations: L82 `means(:,:,k)=mean(x,3); %#ok<AGROW>`; L83 `noise=noise+sum(var(x,1,3),'all')/(4*numel(bins));`; L87 `denom=sum(var(reshape(C,size(C,1),[]),1,2))+noise;`

- **`testFixedChoiceTaskWindowsCV`**, L94: `function testFixedChoiceTaskWindowsCV(t)`
  - Operations: L111 `means(:,:,k)=mean(x,3); %#ok<AGROW>`; L112 `noise=noise+sum(var(x,1,3),'all')/(4*numel(bins));`; L116 `denom=sum(var(reshape(C,size(C,1),[]),1,2))+noise;`

- **`testSingleNeuronSummariesAndTrainingRankings`**, L129: `function testSingleNeuronSummariesAndTrainingRankings(t)`
  - Operations: L139 `w=d.singleWeights(:,f); w=w/norm(w);`; L144 `[~,rank]=sort(mean(d.trainingSingleAccuracy(:,win,f),2),'descend');`; L146 `verifyEqual(t,d.neuronSummary(:,f),mean(d.neuronTime(:,win,f),2),'AbsTol',1e-12);`

- **`testHeldOutPerturbationDoesNotSelectNeuronsOrWindows`**, L154: `function testHeldOutPerturbationDoesNotSelectNeuronsOrWindows(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCVPlotsAndExport`**, L171: `function testCVPlotsAndExport(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testExclusionProvenanceAndDecoderIndependentFolds`**, L184: `function testExclusionProvenanceAndDecoderIndependentFolds(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testNullDecodingNearChance`**, L194: `function testNullDecodingNearChance(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTemporalBaselineDiagnostic`**, L208: `function testTemporalBaselineDiagnostic(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testChoiceExcludesZeroAndPostChoiceAndUsesFixedFrames`**, L223: `function testChoiceExcludesZeroAndPostChoiceAndUsesFixedFrames(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/tests/testNeuralGeometry.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/tests/testNeuralGeometry.m](taskActionGeometry/tests/testNeuralGeometry.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testNeuralGeometry
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_analyzeNeuralGeometry.m](taskActionGeometry/fn_analyzeNeuralGeometry.m); [analysis/taskActionGeometry/fn_neuralGeometryConfig.m](taskActionGeometry/fn_neuralGeometryConfig.m); [analysis/taskActionGeometry/fn_plotNeuralGeometry.m](taskActionGeometry/fn_plotNeuralGeometry.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L174
p.makePlot=true; p.visible=false;
% L222
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
% L223
p.trialTypes=T.conditionName; p.trajectory='both';
% L242
p.prefix='legacy'; [~,files]=fn_plotNeuralGeometry(r,p);
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L13
verifyGreaterThan(t,abs(dot(r.factors(1).weights,[2;1;0;2;1;0]/sqrt(10))),1-1e-10);
% L24
A=reshape(X{k,a},3,[]); mu(:,k)=mean(A,2); noise(:,k)=var(A,1,2);
% L26
dm=(mean(mu(:,3:4),2)-mean(mu(:,1:2),2))/2;
% L27
within=mean(noise,2)+[0;0;1]; % Action is a within-task nuisance.
% L30
expected=D./(v+c.ridge*mean(v)); expected=expected/norm(expected);
% L37
verifyLessThan(t,norm(D-U*(U'*D)),norm(D));
% L38
c.covariance='withinAnimal'; r=fn_analyzeNeuralGeometry(X,T,c,p);
% L43
verifyEqual(t,sum(v.conditionContribution,2),v.allConditionFraction,'AbsTol',1e-10);
% L44
verifyEqual(t,sum(v.conditionContributionByTime,3),v.allConditionFractionByTime,'AbsTol',1e-10);
% L45
verifyEqual(t,sum(v.variableUniqueFraction,2),v.allConditionFraction,'AbsTol',1e-9);
```

**File / serialization boundaries:**

- L238: `save(fullfile(folder.Folder,'result.mat'),'r');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testNeuralGeometry`**, L1: `function tests=testNeuralGeometry`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testPooledAxesAndRawWeights`**, L7: `function testPooledAxesAndRawWeights(t)`
  - Operations: L13 `verifyGreaterThan(t,abs(dot(r.factors(1).weights,[2;1;0;2;1;0]/sqrt(10))),1-1e-10);`

- **`testFisherAndSequentialDeflation`**, L18: `function testFisherAndSequentialDeflation(t)`
  - Operations: L24 `A=reshape(X{k,a},3,[]); mu(:,k)=mean(A,2); noise(:,k)=var(A,1,2);`; L26 `dm=(mean(mu(:,3:4),2)-mean(mu(:,1:2),2))/2;`; L27 `within=mean(noise,2)+[0;0;1]; % Action is a within-task nuisance.`

- **`testVarianceIdentities`**, L41: `function testVarianceIdentities(t)`
  - Operations: L43 `verifyEqual(t,sum(v.conditionContribution,2),v.allConditionFraction,'AbsTol',1e-10);`; L44 `verifyEqual(t,sum(v.conditionContributionByTime,3),v.allConditionFractionByTime,'AbsTol',1e-10);`; L45 `verifyEqual(t,sum(v.variableUniqueFraction,2),v.allConditionFraction,'AbsTol',1e-9);`

- **`testProjectionTrialUncertainty`**, L51: `function testProjectionTrialUncertainty(t)`
  - Operations: L59 `Y=reshape(r.weights(ids,:)'*reshape(X{k,a},numel(ids),[]),K,nt,nTrials);`; L60 `expectedTrialVariance(:,:,k)=expectedTrialVariance(:,:,k)+std(Y,0,3).^2;`; L61 `expectedMeanVariance(:,:,k)=expectedMeanVariance(:,:,k)+(std(Y,0,3)/sqrt(nTrials)).^2;`

- **`testJointRegressionAndConfounding`**, L70: `function testJointRegressionAndConfounding(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testVariableFractionOfPopulation`**, L76: `function testVariableFractionOfPopulation(t)`
  - Operations: L85 `populationTotal=populationTotal+sum(var(X{k,a},1,3),1)/4;`; L92 `verifyEqual(t,v.variableUniquePopulationFraction,[10 0;0 2]/mean(populationTotal),'AbsTol',1e-10);`; L95 `verifyEqual(t,sum(v.variableUniquePopulationFractionByTime,3), ...`

- **`testPooledNormalization`**, L99: `function testPooledNormalization(t)`
  - Operations: L101 `A=cat(3,X{:,1}); flat=reshape(A,3,[]);`; L102 `verifyEqual(t,r.normalization.offset(1:3),mean(flat,2),'AbsTol',1e-10);`; L103 `verifyEqual(t,r.normalization.scale(1:3),std(flat,0,2),'AbsTol',1e-10);`

- **`testPooledTimeVariance`**, L110: `function testPooledTimeVariance(t)`
  - Operations: L118 `flat=reshape(cat(3,X{:}),3,[]);`; L119 `projected=var(r.weights'*flat,1,2); population=sum(var(flat,1,2));`; L123 `means=cellfun(@(a)mean(a,3),X,'UniformOutput',false); flat=cat(2,means{:});`

- **`testSelectedSeparationTimes`**, L131: `function testSelectedSeparationTimes(t)`
  - Operations: L140 `flat=reshape(cat(3,selected{:}),3,[]); population=sum(var(flat,1,2));`; L142 `energy=reshape(mean(r.variance.variableUniqueEnergyByTime(:,bins,:),2),size(r.weights,2),2);`

- **`testFixedChoiceTaskWindows`**, L155: `function testFixedChoiceTaskWindows(t)`
  - Operations: L169 `flat=reshape(cat(3,selected{:}),3,[]); denominator=sum(var(flat,1,2));`; L170 `energy=mean(r.variance.variableUniqueEnergyByTime(:,bins,v),2);`

- **`testMissingAndNonfinite`**, L187: `function testMissingAndNonfinite(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTimePoolingCancelsOppositeSignals`**, L195: `function testTimePoolingCancelsOppositeSignals(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testThreeFactorsAndThreeLevels`**, L201: `function testThreeFactorsAndThreeLevels(t)`
  - Operations: L216 `verifyEqual(t,sum(r.variance.variableUniqueFraction,2),ones(4,1),'AbsTol',1e-10);`

- **`testHiddenPlotsAndNoFiguresInData`**, L219: `function testHiddenPlotsAndNoFiguresInData(t)`
  - Operations: L240 `fields=fieldnames(r.variance); r.variance=rmfield(r.variance, ...`

- **`fixture`**, L245: `function [X,T,c,p]=fixture()`
  - Operations: L254 `noise=randn(stream,3,8,nr); noise=noise-mean(noise,3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometry/tests/testTrialProjectionSEM.m`

**Role:** function. **Source:** [analysis/taskActionGeometry/tests/testTrialProjectionSEM.m](taskActionGeometry/tests/testTrialProjectionSEM.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTrialProjectionSEM
```

**Direct named dependencies:** [analysis/taskActionGeometry/fn_addNeuralGeometryTrialSEM.m](taskActionGeometry/fn_addNeuralGeometryTrialSEM.m); [analysis/taskActionGeometry/fn_neuralGeometryTrialSEM.m](taskActionGeometry/fn_neuralGeometryTrialSEM.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L14
verifyEqual(t,fn_neuralGeometryTrialSEM(r,1,[1 2]),sqrt(5/2)*ones(1,3),'AbsTol',1e-12);
% L16
verifyEqual(t,saved.projection.conditionTrialSEM,cat(3,sqrt(2)*ones(1,3),sqrt(8)*ones(1,3)),'AbsTol',1e-12);
% L20
verifyEqual(t,fn_neuralGeometryTrialSEM(r,1,[1 2]),sqrt(5/2)*ones(1,3),'AbsTol',1e-12);
% L24
verifyEqual(t,fn_neuralGeometryTrialSEM(r,1,[1 2]),sqrt(5)*ones(1,3),'AbsTol',1e-12);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTrialProjectionSEM`**, L1: `function tests=testTrialProjectionSEM`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testFoldCombinationAndRepeatedTrials`**, L7: `function testFoldCombinationAndRepeatedTrials(t)`
  - Operations: L14 `verifyEqual(t,fn_neuralGeometryTrialSEM(r,1,[1 2]),sqrt(5/2)*ones(1,3),'AbsTol',1e-12);`; L16 `verifyEqual(t,saved.projection.conditionTrialSEM,cat(3,sqrt(2)*ones(1,3),sqrt(8)*ones(1,3)),'AbsTol',1e-12);`; L20 `verifyEqual(t,fn_neuralGeometryTrialSEM(r,1,[1 2]),sqrt(5/2)*ones(1,3),'AbsTol',1e-12);`

- **`testDescriptiveTrialSEM`**, L22: `function testDescriptiveTrialSEM(t)`
  - Operations: L24 `verifyEqual(t,fn_neuralGeometryTrialSEM(r,1,[1 2]),sqrt(5)*ones(1,3),'AbsTol',1e-12);`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometryEmbedding/example_neuralEmbedding.m`

**Role:** MATLAB script. **Source:** [analysis/taskActionGeometryEmbedding/example_neuralEmbedding.m](taskActionGeometryEmbedding/example_neuralEmbedding.m).

**Purpose / source contract:**

> Input: intAct is condition x animal; each cell is neuron x time x trial.
> Keep the same tracked neurons in the same order across all conditions.
> These labels assume Int-only rows S1L, S2R, S3L, S4R; edit to match your data.

**Execution sections (source order):**

1. L1: Input: intAct is condition x animal; each cell is neuron x time x trial.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m](taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m); [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L36
cfg.nComponents=2; % Choose 2 or 3: UMAP fits this many dimensions.
% L37
cfg.timeWindow=[-1.0 4.0];           % Whole trial, or e.g. [-0.5 1].
% L38
cfg.frameRate=15; cfg.eventFrame=31;
% L39
cfg.normalization='zscore';    % Already normalized input.
% L40
cfg.nNeighbors=160; cfg.minDist=0.4; cfg.metric='correlation';
% L41
plotCfg.layout='combined'; % Separate learning/time, task, and action panels.
% L42
plotCfg.taskActionTimeWindow=[-1 4]; % Plot-only filter; does not change UMAP fitting.
% L43
plotCfg.connectTime=false;   % Set true to join time bins within each condition.
% L49
cfg.nEpochs = 5000;
% L50
cfg.randomize = true; % Reproducible initialization
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m`

**Role:** function. **Source:** [analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m](taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m).

**Purpose / source contract:**

> FN_ANALYZENEURALEMBEDDING One unsupervised 3D UMAP of condition x time means.
> Input: condition x animal cells of neuron x time x trial activity; a matching
> conditionName + categorical-factor table; independent analysis/plot configs.
> Neurons concatenate across animals. Labels NEVER enter the UMAP fit.
> Requires the Herzenberg MATLAB run_umap package on the path (see README.md).

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures] = fn_analyzeNeuralEmbedding(activity,conditions,cfg,plotCfg)
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m); [analysis/taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m](taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `run_umap`: umap-learn; compare neighborhoods rather than exact coordinate signs.

**Configuration statements (source values, not Python defaults):**

```matlab
% L11
cfg.normalization=validatestring(cfg.normalization,{'none','zscore','rms'});
% L12
cfg.metric=validatestring(cfg.metric,{'correlation','euclidean','cosine'});
% L13
cfg.init=validatestring(cfg.init,{'spectral','random'});
% L14
cfg.missingAnimal=validatestring(cfg.missingAnimal,{'exclude','error'});
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- UMAP builds a neighborhood graph and optimizes low-dimensional fuzzy-set cross entropy. Coordinates are descriptive, not explained-variance axes.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L47
assert(size(X,2)>=2&&all(sum((X-mean(X,2)).^2,2)>0), ...
% L50
assert(all(sum(X.^2,2)>0),'neuralEmbedding:Distance','Cosine distance needs nonzero population vectors.');
% L61
nPoints,size(X,2),sum(audit.included),cfg.metric);
% L66
embedding=run_umap(X,'n_neighbors',nNeighbors,'n_components',cfg.nComponents, ...
% L75
result.pointInfo=table((1:nPoints)',conditionIndex,timeIndex,reshape(frames(timeIndex),[],1), ...
% L76
reshape(time(timeIndex),[],1),'VariableNames',{'pointIndex','conditionIndex','timeIndex','frameIndex','time'});
% L119
time=reshape(cfg.time,1,[]);
% L136
A=double(A(:,frames,:)); counts(c,a)=size(A,3); flat=reshape(A,nn,[]);
% L137
valid=valid&all(isfinite(flat),2); means(:,:,c)=mean(A,3);
% L138
sums=sums+sum(flat,2); squares=squares+sum(flat.^2,2); N=N+size(flat,2);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeNeuralEmbedding`**, L1: `function [result,figures] = fn_analyzeNeuralEmbedding(activity,conditions,cfg,plotCfg)` — FN_ANALYZENEURALEMBEDDING One unsupervised 3D UMAP of condition x time means. Input: condition x animal cells of neuron x time x trial activity; a matching conditionName + categorical-factor table; independent analysis/plot configs. Neurons concatenate across animals. Labels NEVER enter the UMAP fit.
  - Operations: L47 `assert(size(X,2)>=2&&all(sum((X-mean(X,2)).^2,2)>0), ...`; L50 `assert(all(sum(X.^2,2)>0),'neuralEmbedding:Distance','Cosine distance needs nonzero population vectors.');`; L61 `nPoints,size(X,2),sum(audit.included),cfg.metric);`

- **`fillOptions`**, L89: `function cfg=fillOptions(cfg,defaults)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`prepareMeans`**, L99: `function [X,neurons,audit,normInfo,time,frames,counts]=prepareMeans(activity,cfg)`
  - Operations: L119 `time=reshape(cfg.time,1,[]);`; L136 `A=double(A(:,frames,:)); counts(c,a)=size(A,3); flat=reshape(A,nn,[]);`; L137 `valid=valid&all(isfinite(flat),2); means(:,:,c)=mean(A,3);`

- **`diagnostics`**, L167: `function d=diagnostics(X,Y,cfg)`
  - Operations: L180 `intrusion=setdiff(l,h); penalty=penalty+sum(ranks(intrusion)-k);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m`

**Role:** function. **Source:** [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m).

**Purpose / source contract:**

> FN_NEURALEMBEDDINGCONFIG Trial-averaged, pooled-neuron UMAP options.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg] = fn_neuralEmbeddingConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.nNeighbors=100;           % Paper setting; capped at nPoints-1.
% L4
cfg.nComponents=3;           % Fit three UMAP coordinates; 2 retains the optional 2D view.
% L5
cfg.minDist=0.1;
% L6
cfg.spread=1;
% L7
cfg.metric='correlation';     % 'correlation', 'euclidean', or 'cosine'.
% L8
cfg.nEpochs=500;
% L9
cfg.randomize=false;          % run_umap resets to its default RNG seed.
% L10
cfg.init='spectral';           % 'random' avoids spectral initialization on disconnected graphs.
% L11
cfg.backendMethod='MEX';      % run_umap optimizer; 'MATLAB' is a slower option.
% L12
cfg.normalization='none';     % 'none', 'zscore', 'rms'; raw pooled samples before averaging.
% L13
cfg.time=[];
% L14
cfg.frameRate=15;
% L15
cfg.eventFrame=31;
% L16
cfg.timeWindow=[];
% L17
cfg.variables=strings(0,1);   % []: all columns except conditionName; labels only.
% L18
cfg.animalLabels=strings(0,1);
% L19
cfg.missingAnimal='exclude';  % Exclude whole animal if any condition is empty.
% L20
cfg.dropNonfiniteNeurons=true;
% L21
cfg.diagnosticNeighbors=10;  % Local fidelity; capped below nPoints/2.
% L22
cfg.maxDiagnosticPoints=2000; % Exact diagnostics use quadratic memory; [] disables limit.
% L23
cfg.verbose=true;
% L25
plotCfg.makePlot=true;
% L26
plotCfg.visible=true;
% L27
plotCfg.savePath='';            % Save PNG + editable FIG files when nonempty.
% L28
plotCfg.prefix='neuralEmbedding';
% L29
plotCfg.layout='combined';   % Three panels: learning/time, task, action; 'labels': legacy panels.
% L30
plotCfg.learningLabels=strings(0,1); % []: unique conditions.learning labels, in first-appearance order.
% L31
plotCfg.learningColors=[]; % Optional one RGB row per learning phase, in the same order.
% L32
plotCfg.taskActionTimeWindow=[-1 1]; % Seconds; display filter for task/action only. [] shows all.
% L33
plotCfg.colorBy=strings(0,1); % Only for 'labels': [] uses conditionName and cfg.variables.
% L34
plotCfg.showTime=true;        % Only for 'labels': append the time panel.
% L35
plotCfg.connectTime=false;    % Optional lines within each condition, in time order.
% L36
plotCfg.pointSize=6;
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_neuralEmbeddingConfig`**, L1: `function [cfg,plotCfg] = fn_neuralEmbeddingConfig()` — FN_NEURALEMBEDDINGCONFIG Trial-averaged, pooled-neuron UMAP options.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m`

**Role:** function. **Source:** [analysis/taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m](taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m).

**Purpose / source contract:**

> FN_PLOTNEURALEMBEDDING Learning/time, task, action views of ONE saved embedding.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files] = fn_plotNeuralEmbedding(r,p)
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L14
p.layout=validatestring(p.layout,{'combined','labels'});
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L118
names=reshape(displayLabels,size(phases));
```

**File / serialization boundaries:**

- L71: `exportgraphics(fig,file,'Resolution',150); files.umap=file;`
- L72: `savefig(fig,[file(1:end-4) '.fig']);`
- L187: `exportgraphics(fig,file,'Resolution',150); files.umap=file;`
- L188: `savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotNeuralEmbedding`**, L1: `function [figures,files] = fn_plotNeuralEmbedding(r,p)` — FN_PLOTNEURALEMBEDDING Learning/time, task, action views of ONE saved embedding.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotCombined`**, L77: `function [figures,files]=plotCombined(r,p)`
  - Operations: L118 `names=reshape(displayLabels,size(phases));`

- **`timeShade`**, L193: `function rgb=timeShade(base,fraction)` — Keep hue recognizable: start at 65% base, end at 55% white + 45% base.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`connectConditions`**, L199: `function connectConditions(ax,r,keep,color,lineStyle)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`scatterEmbedding`**, L209: `function h=scatterEmbedding(ax,Y,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotEmbedding`**, L217: `function h=plotEmbedding(ax,Y,varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`labelAxes`**, L225: `function labelAxes(ax,nDimensions)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`linkViews`**, L232: `function linkViews(fig,axs,nDimensions)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/taskActionGeometryEmbedding/tests/testNeuralEmbedding.m`

**Role:** function. **Source:** [analysis/taskActionGeometryEmbedding/tests/testNeuralEmbedding.m](taskActionGeometryEmbedding/tests/testNeuralEmbedding.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testNeuralEmbedding
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m](taskActionGeometryEmbedding/fn_analyzeNeuralEmbedding.m); [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m); [analysis/taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m](taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L30
p.makePlot=true; p.visible=false; p.savePath=folder.Folder; p.connectTime=true;
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
verifyEqual(t,r.populationVectors(rows,:),[mean(X{k,1},3);mean(X{k,2},3)]','AbsTol',1e-12);
% L41
A=cat(3,X{:,1}); A=A(2:3,2:6,:); A=reshape(A,2,[]);
% L42
verifyEqual(t,r.normalization.offset,mean(A,2),'AbsTol',1e-12);
% L43
verifyEqual(t,r.normalization.scale,std(A,0,2),'AbsTol',1e-12);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testNeuralEmbedding`**, L1: `function tests=testNeuralEmbedding`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testActualUmapAndPointMapping`**, L8: `function testActualUmapAndPointMapping(t)`
  - Operations: L18 `verifyEqual(t,r.populationVectors(rows,:),[mean(X{k,1},3);mean(X{k,2},3)]','AbsTol',1e-12);`

- **`testMissingNonfiniteNormalizationAndWindow`**, L36: `function testMissingNonfiniteNormalizationAndWindow(t)`
  - Operations: L41 `A=cat(3,X{:,1}); A=A(2:3,2:6,:); A=reshape(A,2,[]);`; L42 `verifyEqual(t,r.normalization.offset,mean(A,2),'AbsTol',1e-12);`; L43 `verifyEqual(t,r.normalization.scale,std(A,0,2),'AbsTol',1e-12);`

- **`testActualTwoDimensionalFit`**, L47: `function testActualTwoDimensionalFit(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testInvalidDistanceAndLabels`**, L53: `function testInvalidDistanceAndLabels(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L59: `function [X,T,c,p]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskActionGeometryEmbedding/tests/testNeuralEmbeddingPlots.m`

**Role:** function. **Source:** [analysis/taskActionGeometryEmbedding/tests/testNeuralEmbeddingPlots.m](taskActionGeometryEmbedding/tests/testNeuralEmbeddingPlots.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testNeuralEmbeddingPlots
```

**Direct named dependencies:** [analysis/taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m](taskActionGeometryEmbedding/fn_neuralEmbeddingConfig.m); [analysis/taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m](taskActionGeometryEmbedding/fn_plotNeuralEmbedding.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L11
p.savePath=folder.Folder; before=findall(groot,'Type','figure');
% L91
p.layout='labels'; p.colorBy=["task","action"];
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testNeuralEmbeddingPlots`**, L1: `function tests=testNeuralEmbeddingPlots`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCombinedCoordinatesColorsAndExports`**, L9: `function testCombinedCoordinatesColorsAndExports(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testTwoDimensionalPlotAndCustomWindow`**, L55: `function testTwoDimensionalPlotAndCustomWindow(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testEmptyDisplayWindow`**, L70: `function testEmptyDisplayWindow(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSinglePhaseAndConstantTime`**, L78: `function testSinglePhaseAndConstantTime(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testMissingOrInvalidLearning`**, L86: `function testMissingOrInvalidLearning(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testCustomPhaseNamesDefaultToConditionLabels`**, L94: `function testCustomPhaseNamesDefaultToConditionLabels(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L104: `function [r,p]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskSpecific/fn_findTaskSelectiveNeuron.m`

**Role:** function. **Source:** [analysis/taskSpecific/fn_findTaskSelectiveNeuron.m](taskSpecific/fn_findTaskSelectiveNeuron.m).

**Purpose / source contract:**

> Compute task-selectivity metrics for all neurons (full-length vectors).
> Returns BOTH SI-based and d′-based discrimination metrics.
> Optional per-trial detrending via moving-average subtraction.
> 
> Name-Value:
>   'periodIdx'      : scalar or vector of periods (default 7)
>   'neuronMask'     : logical [N×1] (default: all true)
>   'alignVar'       : 'dffStim' (default) or 'dffChoice'
>   'timeWindow'     : frame indices to sum (default: all)
>   'baselineWindow' : optional frame indices to subtract (default: [])
>   'trialTypePairs' : { [1 4], [5 8] }  % (Task1 L,R) , (Task2 L,R)
>   'cap'            : cap for d′ (default 3)
>   'minTrials'      : minimum trials per side to compute metrics (default 3)
>   'aggAcrossTrials': 'mean' (default) or 'sum'  % affects T1/T2 and SI
>   'detrendWin'     : moving-average window (frames) to subtract per trial (default [])
> 
> Notes:
>   - Detrending is applied per trial along time BEFORE stim/baseline windows.

**Inputs → outputs (MATLAB signature):**

```matlab
function [obj, metrics, details] = fn_findTaskSelectiveNeuron(obj, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L25
addParameter(p,'periodIdx',7);
% L26
addParameter(p,'neuronMask',[]);
% L27
addParameter(p,'alignVar','dffStim');
% L28
addParameter(p,'timeWindow',[]);
% L29
addParameter(p,'baselineWindow',[]);
% L30
addParameter(p,'trialTypePairs',{[1 4],[5 8]});
% L31
addParameter(p,'cap',3);
% L32
addParameter(p,'minTrials',3);
% L33
addParameter(p,'aggAcrossTrials','mean');   % 'mean' or 'sum'
% L34
addParameter(p,'detrendWin',[]);            % NEW
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L146
blk = blk - movmean(blk, detrendWin, 2, 'omitnan');   % preserves class
% L159
if ndims(X)==2, X = reshape(X, size(X,1), size(X,2), 1); end
% L168
if ndims(Xb)==2, Xb = reshape(Xb, size(Xb,1), size(Xb,2), 1); end
% L177
n = sum(~isnan(M), 2);
% L180
m = nanmean(M, 2);
% L189
nL = sum(~isnan(L),2);  nR = sum(~isnan(R),2);
% L190
muL = nanmean(L,2);  muR = nanmean(R,2);
% L191
sdL = nanstd(L,0,2); sdR = nanstd(R,0,2);
% L192
pooled = sqrt(0.5*(sdL.^2 + sdR.^2)) + eps;
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_findTaskSelectiveNeuron`**, L1: `function [obj, metrics, details] = fn_findTaskSelectiveNeuron(obj, varargin)` — Compute task-selectivity metrics for all neurons (full-length vectors). Returns BOTH SI-based and d′-based discrimination metrics. Optional per-trial detrending via moving-average subtraction.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`collectFrameSums`**, L138: `function M = collectFrameSums(T, periods, trialIdx, twin, basewin, detrendWin)`
  - Operations: L146 `blk = blk - movmean(blk, detrendWin, 2, 'omitnan');   % preserves class`; L159 `if ndims(X)==2, X = reshape(X, size(X,1), size(X,2), 1); end`; L168 `if ndims(Xb)==2, Xb = reshape(Xb, size(Xb,1), size(Xb,2), 1); end`

- **`aggTrials`**, L176: `function [m, n] = aggTrials(M, mode)`
  - Operations: L177 `n = sum(~isnan(M), 2);`; L180 `m = nanmean(M, 2);`

- **`dprimeLR`**, L188: `function d = dprimeLR(L, R, capVal, minTrl)`
  - Operations: L189 `nL = sum(~isnan(L),2);  nR = sum(~isnan(R),2);`; L190 `muL = nanmean(L,2);  muR = nanmean(R,2);`; L191 `sdL = nanstd(L,0,2); sdR = nanstd(R,0,2);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskStimGeometry/example_prepareNeuralDataTaskStim.m`

**Role:** MATLAB script. **Source:** [analysis/taskStimGeometry/example_prepareNeuralDataTaskStim.m](taskStimGeometry/example_prepareNeuralDataTaskStim.m).

**Purpose / source contract:**

> 

**Execution sections (source order):**

1. L6: Load animal Data
2. L13: load data accoridng to cfg
3. L37: Select the four conditions for task/stimulus geometry.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_T2E_Int_TrialSelectionConfig.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L15
cfg.neuralField = 'dffStimChoice';
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L9: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskStimGeometry/example_taskStimGeometry.m`

**Role:** MATLAB script. **Source:** [analysis/taskStimGeometry/example_taskStimGeometry.m](taskStimGeometry/example_taskStimGeometry.m).

**Purpose / source contract:**

> Run after your example_prepareNeuralDataTaskStim.m has created intAct.
> intNames identifies the rows actually chosen by the loading example.
> Rows are S1, S2, S3, S4 (early or Int); columns remain animals.
> Input must be dffStim with identical tracked neuron rows within each animal.
> Keep all animal columns, including empty entries. The analysis automatically
> excludes animals missing any condition; do not manually shorten animals/labels.

**Execution sections (source order):**

1. L1: Run after your example_prepareNeuralDataTaskStim.m has created intAct.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/taskStimGeometry/fn_analyzeTaskStimGeometry.m](taskStimGeometry/fn_analyzeTaskStimGeometry.m); [analysis/taskStimGeometry/fn_taskStimGeometryConfig.m](taskStimGeometry/fn_taskStimGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L27
analysisCfg.covariance='withinAnimal'; % Or 'diagonal'.
% L46
thresholds=taskStim.thresholds;     % One boundary per axis; high scores = positiveClass.
```

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskStimGeometry/fn_analyzeTaskStimGeometry.m`

**Role:** function. **Source:** [analysis/taskStimGeometry/fn_analyzeTaskStimGeometry.m](taskStimGeometry/fn_analyzeTaskStimGeometry.m).

**Purpose / source contract:**

> FN_ANALYZETASKSTIMGEOMETRY Binary LDA on one reduced response per neuron/trial.
> activity: condition x animal cells, neuron x time x trial, stimulus aligned.
> conditions: conditionName, stimulus (plot color), and three or six binary columns.
> Empty comparison labels exclude that condition from THAT axis fit only.
> Keep ALL animal columns and labels: animals with any empty activity cell
> are skipped automatically (default missingAnimal='exclude').
> trialInfo: optional matching tables; required for reward timing. Original
> cell trial indices and supplied metadata are retained in pseudo-trial maps.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures]=fn_analyzeTaskStimGeometry(activity,conditions,cfg,plotCfg,trialInfo)
```

**Direct named dependencies:** [analysis/taskStimGeometry/fn_plotTaskStimGeometry.m](taskStimGeometry/fn_plotTaskStimGeometry.m); [analysis/taskStimGeometry/fn_projectTaskStimTrials.m](taskStimGeometry/fn_projectTaskStimTrials.m); [analysis/taskStimGeometry/fn_taskStimGeometryConfig.m](taskStimGeometry/fn_taskStimGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L20
cfg.period=validatestring(cfg.period,{'stimulus','reward'});
% L21
cfg.normalization=validatestring(cfg.normalization,{'none','zscore'});
% L22
cfg.covariance=validatestring(cfg.covariance,{'withinAnimal','diagonal'});
% L23
cfg.missingAnimal=validatestring(cfg.missingAnimal,{'exclude','error'});
% L35
cfg.comparisons=string(cfg.comparisons(:));
% L57
cfg.animalLabels=string(cfg.animalLabels(:));
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L22
cfg.covariance=validatestring(cfg.covariance,{'withinAnimal','diagonal'});
% L73
Z=X{c,a}; M(ix,c)=mean(Z,2); Z=Z-mean(Z,2);
% L74
if strcmp(cfg.covariance,'diagonal'), blocks{c,a}=sum(Z.^2,2)/(size(Z,2)-1);
% L78
W=nan(n,nf); thresholds=nan(1,nf); fits=struct([]);
% L82
mu(:,l)=mean(M(:,g==l),2); alpha(g==l)=1/(2*sum(g==l));
% L89
c=selected(j); D(:,j)=sqrt(alpha(c))*(M(:,c)-mu(:,g(c)));
% L99
base=mean(diagonal+sum(D.^2,2)); if base<=0, base=1; end
% L100
lambda=cfg.ridge*base; delta=mu(:,2)-mu(:,1);
% L110
valid=norm(delta)>1e-12*max(1,norm(mu,'fro'))&&norm(w)>0;
% L112
W(:,f)=w/norm(w); thresholds(f)=W(:,f)'*mean(mu,2);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_analyzeTaskStimGeometry`**, L1: `function [result,figures]=fn_analyzeTaskStimGeometry(activity,conditions,cfg,plotCfg,trialInfo)` — FN_ANALYZETASKSTIMGEOMETRY Binary LDA on one reduced response per neuron/trial. activity: condition x animal cells, neuron x time x trial, stimulus aligned. conditions: conditionName, stimulus (plot color), and three or six binary columns. Empty comparison labels exclude that condition from THAT axis fit only.
  - Operations: L22 `cfg.covariance=validatestring(cfg.covariance,{'withinAnimal','diagonal'});`; L73 `Z=X{c,a}; M(ix,c)=mean(Z,2); Z=Z-mean(Z,2);`; L74 `if strcmp(cfg.covariance,'diagonal'), blocks{c,a}=sum(Z.^2,2)/(size(Z,2)-1);`

- **`reduce`**, L138: `function [X,maps,neurons,audit,info,counts]=reduce(activity,trialInfo,cfg,conditionNames)`
  - Operations: L185 `if valid(j), Z(:,j)=mean(double(A(:,frames,j)),2); end`; L187 `X{c,a}=Z(:,valid); counts(c,a)=sum(valid);`; L194 `allX=cat(2,X{:,a}); keep=all(isfinite(allX),2); dropped(a)=sum(~keep);`

- **`options`**, L219: `function cfg=options(cfg,defaults)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskStimGeometry/fn_plotTaskStimGeometry.m`

**Role:** function. **Source:** [analysis/taskStimGeometry/fn_plotTaskStimGeometry.m](taskStimGeometry/fn_plotTaskStimGeometry.m).

**Purpose / source contract:**

> FN_PLOTTASKSTIMGEOMETRY Pairwise LDA scores, one row per comparison triplet.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figures,files]=fn_plotTaskStimGeometry(r,p)
```

**Direct named dependencies:** [analysis/taskStimGeometry/fn_projectTaskStimTrials.m](taskStimGeometry/fn_projectTaskStimTrials.m); [analysis/taskStimGeometry/fn_taskStimGeometryConfig.m](taskStimGeometry/fn_taskStimGeometryConfig.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L80
r.cfg.period,height(r.neurons),sum(r.animalAudit.included)), ...
```

**File / serialization boundaries:**

- L85: `exportgraphics(fig,file,'Resolution',150); files.projections=file;`
- L86: `fig.Visible='on'; savefig(fig,[file(1:end-4) '.fig']);`
- L123: `exportgraphics(fig,file,'Resolution',150);`
- L124: `fig.Visible='on'; savefig(fig,[file(1:end-4) '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTaskStimGeometry`**, L1: `function [figures,files]=fn_plotTaskStimGeometry(r,p)` — FN_PLOTTASKSTIMGEOMETRY Pairwise LDA scores, one row per comparison triplet.
  - Operations: L80 `r.cfg.period,height(r.neurons),sum(r.animalAudit.included)), ...`

- **`plotSimilarity`**, L94: `function [handle,file]=plotSimilarity(r,p,visible,prefix)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`axisLabel`**, L130: `function label=axisLabel(r,k)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/taskStimGeometry/fn_projectTaskStimTrials.m`

**Role:** function. **Source:** [analysis/taskStimGeometry/fn_projectTaskStimTrials.m](taskStimGeometry/fn_projectTaskStimTrials.m).

**Purpose / source contract:**

> FN_PROJECTTASKSTIMTRIALS Trial provenance and pooled population projections.

**Inputs → outputs (MATLAB signature):**

```matlab
function P=fn_projectTaskStimTrials(X,maps,W,thresholds,indices,cfg,nc,na)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Sampling/splitting: retain the sampling unit, stratification, replacement policy, random seed and training/test separation.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_projectTaskStimTrials`**, L1: `function P=fn_projectTaskStimTrials(X,maps,W,thresholds,indices,cfg,nc,na)` — FN_PROJECTTASKSTIMTRIALS Trial provenance and pooled population projections.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/taskStimGeometry/fn_taskStimGeometryConfig.m`

**Role:** function. **Source:** [analysis/taskStimGeometry/fn_taskStimGeometryConfig.m](taskStimGeometry/fn_taskStimGeometryConfig.m).

**Purpose / source contract:**

> FN_TASKSTIMGEOMETRYCONFIG Six binary LDA comparisons of reduced AC responses.

**Inputs → outputs (MATLAB signature):**

```matlab
function [cfg,plotCfg]=fn_taskStimGeometryConfig()
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L3
cfg.period='stimulus';              % 'stimulus' or 'reward'; input is dffStim in both cases.
% L4
cfg.neuralField='dffStim';
% L5
cfg.eventFrame=31;
% L6
cfg.stimulusOffsets=1:3;
% L7
cfg.rewardOffsets=3:4;               % After choice threshold, not measured reward delivery.
% L8
cfg.stimulusFrameField='stimulusFrame';
% L9
cfg.choiceFrameField='responseFrame';
% L10
cfg.comparisons=["stimT1","stimT2","task","stimS1S3","stimS2S4","action"];
% L12
cfg.normalization='none';           % 'zscore': pool reduced trials across input conditions.
% L13
cfg.covariance='withinAnimal';      % Full within-animal noise, or 'diagonal'.
% L14
cfg.ridge=1e-3;                     % Relative to mean within-class variance.
% L15
cfg.minTrials=2;
% L16
cfg.missingAnimal='exclude';        % Or 'error'; require all conditions in each retained animal.
% L17
cfg.animalLabels=strings(0,1);
% L18
cfg.nPseudoTrials=[];               % []: all valid trials; max count per condition, cycling shorter animals.
% L20
cfg.seed=1;
% L21
plotCfg.makePlot=true;
% L22
plotCfg.visible=true;
% L23
plotCfg.savePath='';            % Save PNG + editable FIG files when nonempty.
% L24
plotCfg.prefix='taskStimGeometry';
% L25
plotCfg.pointSize=16;
% L26
plotCfg.axisColors=[0 0.447 0.741; 0.85 0.325 0.098; 0.494 0.184 0.556; ...
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L13
cfg.covariance='withinAnimal';      % Full within-animal noise, or 'diagonal'.
% L14
cfg.ridge=1e-3;                     % Relative to mean within-class variance.
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_taskStimGeometryConfig`**, L1: `function [cfg,plotCfg]=fn_taskStimGeometryConfig()` — FN_TASKSTIMGEOMETRYCONFIG Six binary LDA comparisons of reduced AC responses.
  - Operations: L13 `cfg.covariance='withinAnimal';      % Full within-animal noise, or 'diagonal'.`; L14 `cfg.ridge=1e-3;                     % Relative to mean within-class variance.`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/taskStimGeometry/tests/testTaskStimGeometry.m`

**Role:** function. **Source:** [analysis/taskStimGeometry/tests/testTaskStimGeometry.m](taskStimGeometry/tests/testTaskStimGeometry.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testTaskStimGeometry
```

**Direct named dependencies:** [analysis/taskStimGeometry/fn_analyzeTaskStimGeometry.m](taskStimGeometry/fn_analyzeTaskStimGeometry.m); [analysis/taskStimGeometry/fn_plotTaskStimGeometry.m](taskStimGeometry/fn_plotTaskStimGeometry.m); [analysis/taskStimGeometry/fn_taskStimGeometryConfig.m](taskStimGeometry/fn_taskStimGeometryConfig.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L178
p.makePlot=true; p.visible=false; p.savePath=folder.Folder;
% L179
p.axisColors=p.axisColors(1:3,:); % Existing three-color configs extend automatically.
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L12
c.covariance=char(mode); [r,f]=fn_analyzeTaskStimGeometry(A,C,c,p,T);
% L14
verifyEqual(t,sum(r.weights.^2,1),ones(1,3),'AbsTol',1e-12);
% L18
mu=zeros(7,2); covariance=zeros(7); means=r.conditionMeans;
% L19
for l=1:2, mu(:,l)=mean(means(:,labels==levels(l)),2); end
% L24
local=cov(Z'); if mode=="diagonal", local=diag(diag(local)); end
% L28
covariance=covariance+(B+d*d')/(2*sum(labels==levels(l)));
% L30
lambda=c.ridge*mean(diag(covariance));
% L31
w=(covariance+lambda*eye(7))\(mu(:,2)-mu(:,1)); w=w/norm(w);
% L33
verifyEqual(t,r.thresholds(k),w'*mean(mu,2),'AbsTol',1e-10);
% L41
Z=reshape(mean(A{q,a}(:,5:7,ids),2),size(A{q,a},1),[]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testTaskStimGeometry`**, L1: `function tests=testTaskStimGeometry`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDirectLdaAndPseudoTrialProvenance`**, L9: `function testDirectLdaAndPseudoTrialProvenance(t)`
  - Operations: L12 `c.covariance=char(mode); [r,f]=fn_analyzeTaskStimGeometry(A,C,c,p,T);`; L14 `verifyEqual(t,sum(r.weights.^2,1),ones(1,3),'AbsTol',1e-12);`; L18 `mu=zeros(7,2); covariance=zeros(7); means=r.conditionMeans;`

- **`testRewardTimingAndNormalization`**, L50: `function testRewardTimingAndNormalization(t)`
  - Operations: L62 `Z(:,j)=mean(A{q,a}(:,center+(3:4),tr),2);`; L67 `verifyEqual(t,r.normalization.offset(ix),mean(allReduced,2),'AbsTol',1e-12);`; L68 `verifyEqual(t,r.normalization.scale(ix),std(allReduced,0,2),'AbsTol',1e-12);`

- **`testMissingAnimalsAndNeuronMask`**, L82: `function testMissingAnimalsAndNeuronMask(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testFlexibleLabelsAndPlot`**, L92: `function testFlexibleLabelsAndPlot(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testEmptyAnimalSkippedBeforeMetadataAndKeepsLabels`**, L114: `function testEmptyAnimalSkippedBeforeMetadataAndKeepsLabels(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testExampleUsesSelectedConditionNames`**, L134: `function testExampleUsesSelectedConditionNames(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testSixAxesAndSecondRow`**, L160: `function testSixAxesAndSecondRow(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L186: `function [A,C,c,p,T]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/TCA_truncateStimChoice/example_prepareNeuralDataTCA_PPC.m`

**Role:** MATLAB script. **Source:** [analysis/TCA_truncateStimChoice/example_prepareNeuralDataTCA_PPC.m](TCA_truncateStimChoice/example_prepareNeuralDataTCA_PPC.m).

**Purpose / source contract:**

> 

**Execution sections (source order):**

1. L8: load AC animal
2. L13: Load animal Data
3. L20: load data accoridng to cfg
4. L41: Per-neuron RMS pooled across all trial types, learning phases, times and trials.
5. L63: run TCA

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/trialCuration/config/fn_TCA_TrialSelectionConfig.m](../organizer/trialCuration/config/fn_TCA_TrialSelectionConfig.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [organizer/trialCuration/fn_prepareNeuralData.m](../organizer/trialCuration/fn_prepareNeuralData.m); [organizer/trialCuration/fn_prepareTrialData.m](../organizer/trialCuration/fn_prepareTrialData.m); [analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m](TCA/TCA_optimization/fn_runTCA_nonneg.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L45
neuronRMS = sqrt(mean(X.^2,[2 3],'omitnan'));
% L54
tempActAvg = cellfun(@(x)(nanmean(x(:,timeWindow,:),3)),tempAct,'UniformOutput',false);
% L62
outDffMat = reshape(outDffMat,size(outDffMat,1),size(outDffMat,2),4,2,2);
```

**File / serialization boundaries:**

- L16: `load([aniPath filesep animals{i} '_animal.mat'],'ani');`
- L64: `save('B:\analysis\TCA2026_concat\outDffMat_allAni_AC.mat',"outDffMat",'nNeuron','animals');`
- L67: `save('B:\analysis\TCA2026_concat\TCA-nonneg_allAni_AC.mat','M','TzProj','VEpct');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/TCA_truncateStimChoice/fn_plotTCAComponents.m`

**Role:** function. **Source:** [analysis/TCA_truncateStimChoice/fn_plotTCAComponents.m](TCA_truncateStimChoice/fn_plotTCAComponents.m).

**Purpose / source contract:**

> FN_PLOTTCACOMPONENTS Matched-region rows and within-region component groups.
> Inputs contain M (cell array of ktensors/structs) and optional VEpct.
> L1-normalize factor columns and absorb their scale into lambda.

**Inputs → outputs (MATLAB signature):**

```matlab
function [result,figures]=fn_plotTCAComponents(ppc,ac,opts)
```

**Direct named dependencies:** [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L87
group.individualFactors{mode-1}=Y; group.meanFactors{mode-1}=mean(Y,2);
% L95
plot(ax,1:size(Y,1),mean(Y,2),'o','LineStyle','none','Color',R.color,'LineWidth',2, ...
% L127
ax=nexttile(layout); imagesc(ax,corr(R.factors{1}),[-1 1]); colorbar(ax); styleAxes(ax);
% L145
colors(ismember(order,selected),:)=repmat(R.color,sum(ismember(order,selected)),1);
% L170
plot(ax,x,mean(Y(idx,:),2),'Color',colors,'LineWidth',2);
% L234
lambda=double(m.lambda(:)); rank=numel(lambda);
% L241
scale=sum(u,1); lambda=lambda.*scale'; scale(scale==0)=1; U{mode}=u./scale;
% L243
checkIDs(selected,rank); selected=reshape(selected,1,[]);
% L247
groups{k}=reshape(groups{k},1,[]);
% L249
weight=lambda; if sum(weight)>0, weight=weight/sum(weight); end
```

**File / serialization boundaries:**

- L135: `if ~isempty(opts.savePath), save(fullfile(opts.savePath,'tca_component_summary.mat'),'result'); end`
- L220: `exportgraphics(fig,[stem '.png'],'Resolution',180);`
- L222: `set(fig,'Visible','on'); savefig(fig,[stem '.fig']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTCAComponents`**, L1: `function [result,figures]=fn_plotTCAComponents(ppc,ac,opts)` — FN_PLOTTCACOMPONENTS Matched-region rows and within-region component groups. Inputs contain M (cell array of ktensors/structs) and optional VEpct. L1-normalize factor columns and absorb their scale into lambda.
  - Operations: L87 `group.individualFactors{mode-1}=Y; group.meanFactors{mode-1}=mean(Y,2);`; L95 `plot(ax,1:size(Y,1),mean(Y,2),'o','LineStyle','none','Color',R.color,'LineWidth',2, ...`; L127 `ax=nexttile(layout); imagesc(ax,corr(R.factors{1}),[-1 1]); colorbar(ax); styleAxes(ax);`

- **`newFigure`**, L136: `function [f,L]=newFigure(rows,name)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`drawWeights`**, L141: `function drawWeights(ax,R,selected)`
  - Operations: L145 `colors(ismember(order,selected),:)=repmat(R.color,sum(ismember(order,selected)),1);`

- **`temporalPanel`**, L150: `function temporalPanel(parent,tile,Y,colors,grouped)` — The composite joins stim +2 to choice -3; never connect this gap.
  - Operations: L170 `plot(ax,x,mean(Y(idx,:),2),'Color',colors,'LineWidth',2);`

- **`factorAxes`**, L193: `function factorAxes(ax,mode,preferred)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`styleAxes`**, L213: `function styleAxes(ax)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`finish`**, L216: `function finish(fig,key)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`canonical`**, L229: `function R=canonical(data,index,name,selected,groups)`
  - Operations: L234 `lambda=double(m.lambda(:)); rank=numel(lambda);`; L241 `scale=sum(u,1); lambda=lambda.*scale'; scale(scale==0)=1; U{mode}=u./scale;`; L243 `checkIDs(selected,rank); selected=reshape(selected,1,[]);`

- **`checkIDs`**, L254: `function checkIDs(ids,rank)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA_truncateStimChoice/plotTCA_components.m`

**Role:** MATLAB script. **Source:** [analysis/TCA_truncateStimChoice/plotTCA_components.m](TCA_truncateStimChoice/plotTCA_components.m).

**Purpose / source contract:**

> Five modes: neuron x time x learning phase x action x task.
> Model numbers are CELL INDICES in M. Match component lists by position.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/TCA_truncateStimChoice/fn_plotTCAComponents.m](TCA_truncateStimChoice/fn_plotTCAComponents.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L29: `ppcTCA=load(ppcFile,'M','VEpct'); acTCA=[];`
- L31: `acTCA=load(acFile,'M','VEpct');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/TCA_truncateStimChoice/tests/testPlotTCAComponents.m`

**Role:** function. **Source:** [analysis/TCA_truncateStimChoice/tests/testPlotTCAComponents.m](TCA_truncateStimChoice/tests/testPlotTCAComponents.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function tests=testPlotTCAComponents
```

**Direct named dependencies:** [analysis/TCA_truncateStimChoice/fn_plotTCAComponents.m](TCA_truncateStimChoice/fn_plotTCAComponents.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L16
verifyEqual(t,G.meanFactors{1},mean(R.factors{2}(:,[1 2]),2),'AbsTol',1e-12);
% L23
for mode=1:5, verifyEqual(t,sum(R.factors{mode},1),ones(1,numel(R.lambda)),'AbsTol',1e-12); end
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`testPlotTCAComponents`**, L1: `function tests=testPlotTCAComponents`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`setupOnce`**, L4: `function setupOnce(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`testDifferentModelsAndPreferenceAlignment`**, L9: `function testDifferentModelsAndPreferenceAlignment(t)`
  - Operations: L16 `verifyEqual(t,G.meanFactors{1},mean(R.factors{2}(:,[1 2]),2),'AbsTol',1e-12);`; L23 `for mode=1:5, verifyEqual(t,sum(R.factors{mode},1),ones(1,numel(R.lambda)),'AbsTol',1e-12); end`

- **`testScalingInvarianceAndValidation`**, L43: `function testScalingInvarianceAndValidation(t)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fixture`**, L53: `function [ppc,ac,o]=fixture()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Record RNG and sampled indices; compare fixed splits before stochastic refits.

### `analysis/TCA/fn_combineOutDffMatAnimals.m`

**Role:** function. **Source:** [analysis/TCA/fn_combineOutDffMatAnimals.m](TCA/fn_combineOutDffMatAnimals.m).

**Purpose / source contract:**

> fn_combineOutDffMatAnimals Concatenate per-animal outDffMat files.
> 
>   [outDffMat,nNeuron,saveFile,outDffMatZ] = ...
>       fn_combineOutDffMatAnimals(animalLabels,dataDir)
> 
> Example:
>   animalLabels = {'zz153_PPC','zz159_PPC','zz172_PPC2'};
>   dataDir = 'B:\analysis\sfn2025Plot\choiceAligned';
>   fn_combineOutDffMatAnimals(animalLabels,dataDir);
> 
> Each input file is expected to be:
>   outDffMat_<animalName>_spkNorm_choice.mat
> 
> and should contain a 4-D variable named outDffMat. The function
> concatenates all animals along dimension 1 and saves outDffMat, nNeuron,
> animalLabels, and outDffMatZ in the same directory.

**Inputs → outputs (MATLAB signature):**

```matlab
function [outDffMat,nNeuron,saveFile,outDffMatZ] = fn_combineOutDffMatAnimals(animalLabels,dataDir,varargin)
```

**Direct named dependencies:** [helper_function/fn_zscoreByChunkAllDim.m](../helper_function/fn_zscoreByChunkAllDim.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L24
addParameter(p,'actName','spkNorm',@(x) ischar(x) || isstring(x));
% L25
addParameter(p,'alignName','choice',@(x) ischar(x) || isstring(x));
% L26
addParameter(p,'saveName','',@(x) ischar(x) || isstring(x));
% L27
addParameter(p,'saveZscore',true,@islogical);
% L28
addParameter(p,'zscoreDim',2,@(x) isnumeric(x) && isscalar(x));
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L46: `loaded = load(filePath,'outDffMat');`
- L90: `save(saveFile,'outDffMat','outDffMatZ','nNeuron','animalLabels','-v7.3');`
- L92: `save(saveFile,'outDffMat','nNeuron','animalLabels','-v7.3');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_combineOutDffMatAnimals`**, L1: `function [outDffMat,nNeuron,saveFile,outDffMatZ] = fn_combineOutDffMatAnimals(animalLabels,dataDir,varargin)` — fn_combineOutDffMatAnimals Concatenate per-animal outDffMat files.   [outDffMat,nNeuron,saveFile,outDffMatZ] = ...       fn_combineOutDffMatAnimals(animalLabels,dataDir)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalizeLabels`**, L98: `function labels = normalizeLabels(labels)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`findAnimalFile`**, L110: `function filePath = findAnimalFile(dataDir,animalName,actName,alignName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/TCA/fn_extractBestTCByAnimal.m`

**Role:** function. **Source:** [analysis/TCA/fn_extractBestTCByAnimal.m](TCA/fn_extractBestTCByAnimal.m).

**Purpose / source contract:**

> FN_EXTRACTBESTTCBYANIMAL Assign neurons to their strongest TCA component.
>   [NEURONTABLE,ANIMALTABLES] = FN_EXTRACTBESTTCBYANIMAL(M,NMODEL,NNEURON)
>   identifies the maximum neural loading in M.U{1} for every neuron and
>   separates the resulting table using the concatenated animal counts in
>   NNEURON. M can be a cell array of models or one fitted ktensor.

**Inputs → outputs (MATLAB signature):**

```matlab
function [neuronTable,animalTables] = fn_extractBestTCByAnimal(M,nModel,nNeuron)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
if sum(nNeuron) ~= size(neuralLoading,1)
% L21
sum(nNeuron),size(neuralLoading,1));
% L27
animalIndex = zeros(sum(nNeuron),1);
% L28
animalNeuron = zeros(sum(nNeuron),1);
% L35
neuronTable = table((1:sum(nNeuron))',animalIndex,animalNeuron, ...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_extractBestTCByAnimal`**, L1: `function [neuronTable,animalTables] = fn_extractBestTCByAnimal(M,nModel,nNeuron)` — FN_EXTRACTBESTTCBYANIMAL Assign neurons to their strongest TCA component.   [NEURONTABLE,ANIMALTABLES] = FN_EXTRACTBESTTCBYANIMAL(M,NMODEL,NNEURON)   identifies the maximum neural loading in M.U{1} for every neuron and   separates the resulting table using the concatenated animal counts in
  - Operations: L18 `if sum(nNeuron) ~= size(neuralLoading,1)`; L21 `sum(nNeuron),size(neuralLoading,1));`; L27 `animalIndex = zeros(sum(nNeuron),1);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/TCA/fn_plotTCAFactorsByTemporalPeak.m`

**Role:** function. **Source:** [analysis/TCA/fn_plotTCAFactorsByTemporalPeak.m](TCA/fn_plotTCAFactorsByTemporalPeak.m).

**Purpose / source contract:**

> fn_plotTCAFactorsByTemporalPeak Plot TCA factors ordered by temporal peak.
> 
>   componentOrder = fn_plotTCAFactorsByTemporalPeak(model)
>   [componentOrder, peakFrame] = fn_plotTCAFactorsByTemporalPeak(model, ...)
> 
> The temporal factor is model.U{2} by default. Components are sorted from
> earliest to latest temporal peak, then every factor matrix is plotted with
> rows in that same component order.

**Inputs → outputs (MATLAB signature):**

```matlab
function [componentOrder, peakFrame] = fn_plotTCAFactorsByTemporalPeak(model, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L12
p.addParameter('factorLabels', {}, @(x) iscell(x) || isstring(x));
% L13
p.addParameter('temporalMode', 2, @(x) isnumeric(x) && isscalar(x));
% L14
p.addParameter('eventFrame', [], @(x) isempty(x) || (isnumeric(x) && isscalar(x)));
% L15
p.addParameter('figureName', 'TCA factors sorted by temporal peak', @(x) ischar(x) || isstring(x));
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L56
factorClim = prctile(factorToPlot(:), [5 95]);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTCAFactorsByTemporalPeak`**, L1: `function [componentOrder, peakFrame] = fn_plotTCAFactorsByTemporalPeak(model, varargin)` — fn_plotTCAFactorsByTemporalPeak Plot TCA factors ordered by temporal peak.   componentOrder = fn_plotTCAFactorsByTemporalPeak(model)   [componentOrder, peakFrame] = fn_plotTCAFactorsByTemporalPeak(model, ...)
  - Operations: L56 `factorClim = prctile(factorToPlot(:), [5 95]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/fn_plotTCNeuralSelectivityProfile.m`

**Role:** function. **Source:** [analysis/TCA/fn_plotTCNeuralSelectivityProfile.m](TCA/fn_plotTCNeuralSelectivityProfile.m).

**Purpose / source contract:**

> FN_PLOTTCNEURALSELECTIVITYPROFILE Plot single-vs-mixed TC neural selectivity.
> 
> For each neuron, this function sorts its neural-factor weights across TCs
> from largest to smallest, then plots the average sorted profile with SEM.
> A sharp drop from rank 1 to rank 2 suggests more single-TC selectivity;
> a flatter profile suggests mixed selectivity across multiple TCs.
> 
> Usage:
>   stats = fn_plotTCNeuralSelectivityProfile(M{nModel});
>   stats = fn_plotTCNeuralSelectivityProfile(M);              % uses last non-empty M entry
>   stats = fn_plotTCNeuralSelectivityProfile(M, 'nModel', 14);
>   stats = fn_plotTCNeuralSelectivityProfile(M{10}, M{14});
>   stats = fn_plotTCNeuralSelectivityProfile(M1, M2, 'modelLabels', {'model 1','model 2'});
>   stats = fn_plotTCNeuralSelectivityProfile(M{14}, 'normalizeNeuron', true);
>   stats = fn_plotTCNeuralSelectivityProfile(M{14}, 'includeLambda', true);
> 
> Input can be:
>   1) a ktensor-like model with U{1} or u{1}

**Inputs → outputs (MATLAB signature):**

```matlab
function stats = fn_plotTCNeuralSelectivityProfile(modelOrWeights, varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L34
p.addParameter('nModel', [], @(x) isempty(x) || (isscalar(x) && x >= 1));
% L35
p.addParameter('nModelCompare', [], @(x) isempty(x) || (isscalar(x) && x >= 1));
% L36
p.addParameter('compareModel', [], @(x) true);
% L37
p.addParameter('modelLabels', {}, @(x) iscell(x) || isstring(x));
% L38
p.addParameter('useAbs', true, @(x) islogical(x) || isnumeric(x));
% L39
p.addParameter('normalizeNeuron', true, @(x) islogical(x) || isnumeric(x));
% L40
p.addParameter('normalization', 'sum', @(x) ischar(x) || isstring(x));
% L41
p.addParameter('includeLambda', false, @(x) islogical(x) || isnumeric(x));
% L42
p.addParameter('plotIndividual', false, @(x) islogical(x) || isnumeric(x));
% L43
p.addParameter('lineColor', [0.15 0.15 0.15], @(x) isnumeric(x) && numel(x) == 3);
% L44
p.addParameter('lineColors', [0.12 0.35 0.75; 0.80 0.25 0.20], @(x) isnumeric(x) && size(x, 2) == 3);
% L45
p.addParameter('figureName', 'TC neural selectivity profile', @(x) ischar(x) || isstring(x));
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L162
denom = sum(sortedWeight, 2, 'omitnan');
% L168
denom = sqrt(sum(sortedWeight.^2, 2, 'omitnan'));
% L183
meanSortedWeight = mean(sortedWeightToPlot, 1, 'omitnan');
% L184
stdSortedWeight = std(sortedWeightToPlot, 0, 1, 'omitnan');
% L185
nPerRank = sum(isfinite(sortedWeightToPlot), 1);
% L186
semSortedWeight = stdSortedWeight ./ sqrt(nPerRank);
% L189
singleTCIndex = sortedWeightToPlot(:, 1) ./ sum(sortedWeightToPlot, 2, 'omitnan');
% L207
profile.meanSingleTCIndex = mean(singleTCIndex, 'omitnan');
% L208
profile.semSingleTCIndex = std(singleTCIndex, 0, 'omitnan') ./ sqrt(sum(isfinite(singleTCIndex)));
% L210
profile.meanTop2Ratio = mean(top2Ratio, 'omitnan');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTCNeuralSelectivityProfile`**, L1: `function stats = fn_plotTCNeuralSelectivityProfile(modelOrWeights, varargin)` — FN_PLOTTCNEURALSELECTIVITYPROFILE Plot single-vs-mixed TC neural selectivity. For each neuron, this function sorts its neural-factor weights across TCs from largest to smallest, then plots the average sorted profile with SEM.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isParameterName`**, L134: `function tf = isParameterName(x)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`buildProfile`**, L138: `function profile = buildProfile(modelOrWeights, nModel, includeLambda, useAbs, normalizeNeuron, normalization)`
  - Operations: L162 `denom = sum(sortedWeight, 2, 'omitnan');`; L168 `denom = sqrt(sum(sortedWeight.^2, 2, 'omitnan'));`; L183 `meanSortedWeight = mean(sortedWeightToPlot, 1, 'omitnan');`

- **`getNeuralWeightMatrix`**, L216: `function [neuralWeight, sourceLabel] = getNeuralWeightMatrix(modelOrWeights, nModel, includeLambda)`
  - Operations: L258 `lambda = reshape(double(lambda), 1, []);`

- **`getFactorCell`**, L273: `function [factorCell, factorName] = getFactorCell(model)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getOptionalModelValue`**, L306: `function [hasValue, value] = getOptionalModelValue(model, fieldName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/fn_plotTCOutDffMatTopNeurons.m`

**Role:** function. **Source:** [analysis/TCA/fn_plotTCOutDffMatTopNeurons.m](TCA/fn_plotTCOutDffMatTopNeurons.m).

**Purpose / source contract:**

> fn_plotTCOutDffMatTopNeurons Plot top-neuron activity for TCA components.
> 
>   [figHandles, topNeuronInfo] = fn_plotTCOutDffMatTopNeurons(outDffMat, M, nModel)
> 
> Inputs:
>   outDffMat - neuron x time x stage x trialType matrix.
>   M         - cell array of ktensor models, or one ktensor-like model.
>   nModel    - model/rank index if M is a cell array. Use [] if M is one model.
> 
> Name-value options:
>   'components'    - components to plot. Default: all components.
>   'topN'          - rank(s) among neurons assigned to this TC, sorted by
>                     this TC's neural weight. Default: 1:20.
>                     Example: 2 plots only the second strongest assigned
>                     neuron; 1:2 plots the mean +/- SEM of the top two
>                     assigned neurons.
>   'exclusiveOnly' - legacy switch. true uses best-component assigned
>                     neurons, which is the intended/default behavior.

**Inputs → outputs (MATLAB signature):**

```matlab
function [figHandles, topNeuronInfo] = fn_plotTCOutDffMatTopNeurons(outDffMat, M, nModel, varargin)
```

**Direct named dependencies:** [helper_function/multitaskColors.m](../helper_function/multitaskColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L29
addParameter(p,'components',[]);
% L30
addParameter(p,'topN',1:20);
% L31
addParameter(p,'exclusiveOnly',true);
% L32
addParameter(p,'smoothWin',3);
% L33
addParameter(p,'eventFrame',10);
% L34
addParameter(p,'frameRate',15);
% L35
addParameter(p,'xLim',[-0.5 1.4]);
% L36
addParameter(p,'yLim',[]);
% L37
addParameter(p,'stageLabels',{'E','M','L','Int'});
% L38
addParameter(p,'trialLabels',{'T1L','T1R','T2L','T2R'});
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L121
topNeuronActivity = smoothdata(topNeuronActivity,2,'movmean',p.Results.smoothWin);
% L181
mean(topNeuronWeight,'omitnan')), ...
% L238
trialMat = reshape(trialMat,1,[]);
% L249
m = mean(mat,1,'omitnan');
% L250
n = sum(isfinite(mat),1);
% L251
se = std(mat,0,1,'omitnan') ./ sqrt(max(n,1));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTCOutDffMatTopNeurons`**, L1: `function [figHandles, topNeuronInfo] = fn_plotTCOutDffMatTopNeurons(outDffMat, M, nModel, varargin)` — fn_plotTCOutDffMatTopNeurons Plot top-neuron activity for TCA components.   [figHandles, topNeuronInfo] = fn_plotTCOutDffMatTopNeurons(outDffMat, M, nModel)
  - Operations: L121 `topNeuronActivity = smoothdata(topNeuronActivity,2,'movmean',p.Results.smoothWin);`; L181 `mean(topNeuronWeight,'omitnan')), ...`

- **`getModel`**, L187: `function model = getModel(M,nModel)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`defaultTrialColors`**, L208: `function trialColors = defaultTrialColors(nTrialType)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotTrialIfAvailable`**, L229: `function plotTrialIfAvailable(timeAxis,stageActivity,trialIdx,trialColors,trialLabels)`
  - Operations: L238 `trialMat = reshape(trialMat,1,[]);`

- **`meanSemRows`**, L248: `function [m,se] = meanSemRows(mat)`
  - Operations: L249 `m = mean(mat,1,'omitnan');`; L250 `n = sum(isfinite(mat),1);`; L251 `se = std(mat,0,1,'omitnan') ./ sqrt(max(n,1));`

- **`shadedLine`**, L255: `function shadedLine(x,m,se,lineColor,lineLabel)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selectionLabel`**, L273: `function label = selectionLabel(selectionMode)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`rankSelectionLabel`**, L285: `function label = rankSelectionLabel(rankIdx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/fn_plotTCRewardOutcome.m`

**Role:** function. **Source:** [analysis/TCA/fn_plotTCRewardOutcome.m](TCA/fn_plotTCRewardOutcome.m).

**Purpose / source contract:**

> FN_PLOTTcrewardOutcome Plot reward outcome activity for one TCA component.
>   [FIG,NEURONTABLE,ANIMALTABLES,PLOTDATA] = FN_PLOTTcrewardOutcome(...)
>   assigns every neuron to the component with its largest neural loading,
>   records that component and weight, separates neurons using NNEURON, and
>   plots neurons assigned to COMPONENTTOPLOT from zz153_PPC and zz172_PPC1.
> 
>   Required inputs
>     M               cell array of fitted TCA models, or one ktensor model
>     nModel          model index when M is a cell array; use [] otherwise
>     nNeuron         neuron counts for each concatenated animal
>     componentToPlot component whose exclusively assigned neurons to plot
> 
>   Name-value inputs
>     'DataPath'      folder containing the trialType_frame20 files
>     'AnimalNames'   default {'zz153_PPC','zz172_PPC1'}
>     'AnimalIndices' positions of those animals in nNeuron; default [1 3]
>     'NeuronMap'     cell array mapping each animal's TCA-local rows back
>                     to rows in its trial file. A direct map is inferred

**Inputs → outputs (MATLAB signature):**

```matlab
function [fig,neuronTable,animalTables,plotData] =  fn_plotTCRewardOutcome(M,nModel,nNeuron,componentToPlot,varargin)
```

**Direct named dependencies:** [analysis/TCA/fn_extractBestTCByAnimal.m](TCA/fn_extractBestTCByAnimal.m); [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L34
addParameter(p,'DataPath',fullfile(thisDir,'sfn2025Plot'),@(x) ischar(x)||isstring(x));
% L35
addParameter(p,'AnimalNames',{'zz172_PPC1'},@iscell);
% L36
addParameter(p,'AnimalIndices',[4],@(x) isnumeric(x)&&isvector(x));
% L37
addParameter(p,'NeuronMap',{},@iscell);
% L38
addParameter(p,'TopN',Inf,@(x) isnumeric(x)&&isscalar(x)&&x>0);
% L39
addParameter(p,'FrameRate',15,@(x) isnumeric(x)&&isscalar(x)&&x>0);
% L40
addParameter(p,'SmoothFrames',3,@(x) isnumeric(x)&&isscalar(x)&&x>=1);
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L153
rewardMat = smoothdata(rewarded{task,stage},2,'movmean',p.Results.SmoothFrames);
% L154
unrewardMat = smoothdata(unrewarded{task,stage},2,'movmean',p.Results.SmoothFrames);
% L191
nSelected = sum(cellfun(@height,selected));
% L226
neuronMean = mean(trialData,3,'omitnan');
```

**File / serialization boundaries:**

- L97: `loaded = load(trialFile,'trialTypeInfo');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotTCRewardOutcome`**, L1: `function [fig,neuronTable,animalTables,plotData] =  fn_plotTCRewardOutcome(M,nModel,nNeuron,componentToPlot,varargin)` — FN_PLOTTcrewardOutcome Plot reward outcome activity for one TCA component.   [FIG,NEURONTABLE,ANIMALTABLES,PLOTDATA] = FN_PLOTTcrewardOutcome(...)   assigns every neuron to the component with its largest neural loading,   records that component and weight, separates neurons using NNEURON, and
  - Operations: L153 `rewardMat = smoothdata(rewarded{task,stage},2,'movmean',p.Results.SmoothFrames);`; L154 `unrewardMat = smoothdata(unrewarded{task,stage},2,'movmean',p.Results.SmoothFrames);`; L191 `nSelected = sum(cellfun(@height,selected));`

- **`resolveNeuronMap`**, L200: `function trialMap = resolveNeuronMap(providedMap,nTcaNeuron,nTrialFileNeuron,animalName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`averageStimuliAndTrials`**, L219: `function neuronMean = averageStimuliAndTrials(periodData,trialTypes,neuronIdx)`
  - Operations: L226 `neuronMean = mean(trialData,3,'omitnan');`

- **`findTimeLength`**, L229: `function nTime = findTimeLength(rewarded,unrewarded)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/fn_reorderOutDffMatByToneIdentity.m`

**Role:** function. **Source:** [analysis/TCA/fn_reorderOutDffMatByToneIdentity.m](TCA/fn_reorderOutDffMatByToneIdentity.m).

**Purpose / source contract:**

> FN_REORDEROUTDFFMATBYTONEIDENTITY Reorder stimulus/tone axis per animal.
> 
>   outDffMat is neuron x time x stage x tone.
>   toneLabels is nAnimal x nTone, where each row describes the current
>   tone order for that animal in dim 4 of outDffMat.
>   nNeuron is a vector with the neuron count for each animal.
> 
>   Example:
>       commonToneLabels = {'D','U','5.7','11.3'};
>       [outDffMatNorm, toneReorderIdx] = fn_reorderOutDffMatByToneIdentity( ...
>           outDffMatNorm, toneLabels, nNeuron, commonToneLabels);

**Inputs → outputs (MATLAB signature):**

```matlab
function [outDffMatReordered, reorderIdx, commonToneLabels] = fn_reorderOutDffMatByToneIdentity(outDffMat, toneLabels, nNeuron, commonToneLabels)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L24
commonToneLabels = reshape(commonToneLabels, 1, []);
% L38
if sum(nNeuron) ~= size(outDffMat, 1)
% L39
error('sum(nNeuron)=%d does not match size(outDffMat,1)=%d.', sum(nNeuron), size(outDffMat, 1));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_reorderOutDffMatByToneIdentity`**, L1: `function [outDffMatReordered, reorderIdx, commonToneLabels] = fn_reorderOutDffMatByToneIdentity(outDffMat, toneLabels, nNeuron, commonToneLabels)` — FN_REORDEROUTDFFMATBYTONEIDENTITY Reorder stimulus/tone axis per animal.   outDffMat is neuron x time x stage x tone.   toneLabels is nAnimal x nTone, where each row describes the current
  - Operations: L24 `commonToneLabels = reshape(commonToneLabels, 1, []);`; L38 `if sum(nNeuron) ~= size(outDffMat, 1)`; L39 `error('sum(nNeuron)=%d does not match size(outDffMat,1)=%d.', sum(nNeuron), size(outDffMat, 1));`

- **`localLabelToString`**, L70: `function labels = localLabelToString(labels)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/TCA/fn_tcaModelSelection.m`

**Role:** function. **Source:** [analysis/TCA/fn_tcaModelSelection.m](TCA/fn_tcaModelSelection.m).

**Purpose / source contract:**

> FN_TCAMODELSELECTION TCA rank-selection diagnostics across repeat fits.
> 
>   [diagnostics,Mmat] = fn_tcaModelSelection(M)
>   [diagnostics,Mmat] = fn_tcaModelSelection(M,'VEpct',VEpct)
> 
>   M may be either:
>       1) the normalized format: nRep x nModel cell, where M{rep,rank}
>          is a fitted ktensor model.
>       2) the older saved format: 1 x nRep or nRep x 1 cell, where each
>          M{rep} is a 1 x nModel cell of ktensor models.
> 
>   The function computes tensortools-style stability diagnostics by
>   comparing models with the same rank across repeated random fits.
>   Similarity is the optimal component matching score after averaging
>   normalized factor-column correlations across all modes.

**Inputs → outputs (MATLAB signature):**

```matlab
function [diagnostics,Mmat] = fn_tcaModelSelection(M,varargin)
```

**Direct named dependencies:** [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L59
pairwiseSimilarityMean(rankIdx) = nanmean(pairwiseScores);
% L73
diagnostics.meanSimilarityToBest = nanmean(similarityToBest,1);
% L253
pairScore = mean(componentScore,3);
% L255
sim = mean(matchedScore);
% L260
colNorm = sqrt(sum(A.^2,1));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_tcaModelSelection`**, L1: `function [diagnostics,Mmat] = fn_tcaModelSelection(M,varargin)` — FN_TCAMODELSELECTION TCA rank-selection diagnostics across repeat fits.   [diagnostics,Mmat] = fn_tcaModelSelection(M)   [diagnostics,Mmat] = fn_tcaModelSelection(M,'VEpct',VEpct)
  - Operations: L59 `pairwiseSimilarityMean(rankIdx) = nanmean(pairwiseScores);`; L73 `diagnostics.meanSimilarityToBest = nanmean(similarityToBest,1);`

- **`parseInputs`**, L86: `function opts = parseInputs(varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalizeModelCell`**, L123: `function [Mmat,inputFormat] = normalizeModelCell(M)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isTcaModel`**, L153: `function tf = isTcaModel(model)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`inferRankList`**, L167: `function rankList = inferRankList(Mmat)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`normalizeVEpct`**, L182: `function VEpctMat = normalizeVEpct(VEpct,nRep,nModel)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`tcaModelSimilarity`**, L228: `function sim = tcaModelSimilarity(M1,M2)`
  - Operations: L253 `pairScore = mean(componentScore,3);`; L255 `sim = mean(matchedScore);`

- **`normalizeColumns`**, L259: `function A = normalizeColumns(A)`
  - Operations: L260 `colNorm = sqrt(sum(A.^2,1));`

- **`bestComponentAssignment`**, L266: `function [assignment,matchedScore] = bestComponentAssignment(scoreMat)` — Uses matchpairs when available. Otherwise falls back to greedy matching.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotDiagnostics`**, L297: `function plotDiagnostics(diagnostics)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/makeExampleNeuronFigureThesisPermission.m`

**Role:** MATLAB script. **Source:** [analysis/TCA/makeExampleNeuronFigureThesisPermission.m](TCA/makeExampleNeuronFigureThesisPermission.m).

**Purpose / source contract:**

> stim figure
> late in trial figure
> choice figure task selective
> choice figure task inselective
> choice figure
> 
> functions

**Execution sections (source order):**

1. L25: stim figure
2. L48: late in trial figure
3. L70: choice figure task selective
4. L93: choice figure task inselective
5. L117: choice figure
6. L216: functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [analysis/oldAnalysis/visualization/functions/plotPSTH.m](oldAnalysis/visualization/functions/plotPSTH.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L11
nanFlag = isnan(nanmean(nanmean(nanmean(outDffMat,2),3),4));
% L34
tempRT = nanmean(plotRT);
% L40
fn_plotMeanErrorbar(timeAxis,nanmean(plotPSTH(plotIdx(tempPlotNeuron),:,:),3),matlabColors(1), matlabColors(1,0.2),...
% L42
fn_plotMeanErrorbar(timeAxis,nanmean(plotPSTHL(plotIdx(tempPlotNeuron),:,:),3),matlabColors(2), matlabColors(2,0.2),...
% L57
tempRT = nanmean(plotRT);
% L63
fn_plotMeanErrorbar(timeAxis,nanmean(plotPSTH(plotIdx(tempPlotNeuron),:,:),3),matlabColors(1), matlabColors(1,0.2),...
% L65
fn_plotMeanErrorbar(timeAxis,nanmean(plotPSTHL(plotIdx(tempPlotNeuron),:,:),3),matlabColors(2), matlabColors(2,0.2),...
% L85
fn_plotMeanErrorbar(timeAxis,nanmean(plotPSTH(plotIdx(tempPlotNeuron),:,:),3),matlabColors(1), matlabColors(1,0.2),...
% L87
fn_plotMeanErrorbar(timeAxis,nanmean(plotPSTH1(plotIdx(tempPlotNeuron),:,:),3),matlabColors(2), matlabColors(2,0.2),...
% L89
xline(nanmean(plotRT),'--'); xline(0); xlim([-0.66 1.26])
```

**File / serialization boundaries:**

- L1: `load('TCA-nonneg_zz153_159PPC_spkNorm_cluster1.mat');`
- L2: `load('outDffMat_PPC_zz153_spkNorm.mat','outDffMat','clusterLabel');`
- L6: `load('outDffMat_PPC_zz159_spkNorm.mat','outDffMat','clusterLabel');`
- L29: `dataPPC = load([datapath aniPPC filesep aniPPC '_trialTypeInfo_spkNorm.mat' ]);`
- L52: `dataPPC = load([datapath aniPPC filesep aniPPC '_trialTypeInfo_spkNorm.mat' ]);`
- L74: `dataPPC = load([datapath aniPPC filesep aniPPC '_trialTypeInfo_spkNorm.mat' ]);`
- L97: `dataPPC = load([datapath aniPPC filesep aniPPC '_trialTypeInfo_spkNorm.mat' ]);`
- L121: `dataPPC = load([datapath aniPPC filesep aniPPC '_trialTypeInfo_spkNorm.mat' ]);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`projectIdxBack`**, L219: `function idx_x = projectIdxBack(idx_y, nanFlag)` — Projects a processed index vector back to its original size, reinserting NaNs. This function is used when data has been cleaned by removing NaNs, processed, and the results (e.g., cluster indices) need to be mapped back to the
  - Operations: L249 `num_valid_points = sum(~nanFlag);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/TCA_master_2026.m`

**Role:** MATLAB script. **Source:** [analysis/TCA/TCA_master_2026.m](TCA/TCA_master_2026.m).

**Purpose / source contract:**

> PART 1 -- Load data and create animal object
> Load the saved animal object in the onedrive. This object pools neural and behavioral data
>     (preprocessed data) together into one object.

**Execution sections (source order):**

1. L1: PART 1 -- Load data and create animal object
2. L8: PART 2.3 -- Recreate the behavioral learning curve
3. L15: PART 3 -- Look at neural response by aligning to each trial
4. L22: a different version for zz159
5. L25: get data for zz170 and zz172, no clustering
6. L50: for zz153 and 159, run clustering for simplicity
7. L58: save data for zz153 and zz159
8. L83: PART 4 -- Examples of analysis that I have done
9. L88: PART 4.1 -- Examples clustering analysis
10. L115: PART 4.2 -- Look at clustering in specific period during learing
11. L125: Now find single neurons in specific clusters and check their activity over learning
12. L129: PART 5 -- Prepare TCA analysis
13. L186: PART 5.1 new -- Run TCA analysis
14. L202: PART 5.2 -- Load TCA analysis results
15. L216: PART 5.3 -- plot the TCA components
16. L250: PART 5.4 -- visualize each TC component and interpret
17. L327: PART 5.4B -- reorder the stimulus-averaged tensor by stimulus identity
18. L386: PART 5.4C -- visualize the 3-D stimulus-period TCA
19. L556: part 5.5 -- make single neuron plots
20. L572: try to find task specific neuron
21. L592: try to plot all 7 stages
22. L616: Plot PSTH sorted by response latency to peak activity
23. L655: Plot one example neuron with trial SEM
24. L993: check stimulus
25. L1040: PCA in each animal's neural space across trial types and learning stages
26. L1142: PCA after combining the neural spaces from all animals
27. L1201: PART 5.7 -- average activity of the top neurons in one TCA component

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m](../../ziyiFunction/plot/mean_sem/fn_plotMeanErrorbar.m); [analysis/oldAnalysis/visualization/fn_plotNeuronByPeriod.m](oldAnalysis/visualization/fn_plotNeuronByPeriod.m); [analysis/oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m](oldAnalysis/visualization/fn_plotOutDffNeuronByStage.m); [analysis/oldAnalysis/clustering/fn_runClustering.m](oldAnalysis/clustering/fn_runClustering.m); [analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m](TCA/TCA_optimization/fn_runTCA_nonneg.m); [helper_function/multitaskColors.m](../helper_function/multitaskColors.m); [analysis/oldAnalysis/visualization/functions/plotPSTH.m](oldAnalysis/visualization/functions/plotPSTH.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- SVD/PCA: factorize X = U S Vᵀ; centering, scaling and retained dimensions are determined by the statements below.
- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L40
outDff = cellfun(@(x)(nanmean(x,3)), outDff,'UniformOutput',false);
% L64
outDff = cellfun(@(x)(nanmean(x,3)), outDff,'UniformOutput',false);
% L155
outDff = cellfun(@(x)(nanmean(x,3)), outDff,'UniformOutput',false);
% L224
subplot(1,2,2); imagesc(corr(M{nModel}.U{1})); colorbar;
% L239
imagesc(temp); colorbar; clim([prctile(temp(:),5) prctile(temp(:),95)])
% L259
RTtemp = 0.6; %RTtemp = nanmean(matchedRT(:));
% L266
if sum(nNeuron) ~= length(neuralWeight)
% L267
error('sum(nNeuron) (%d) does not match neural factor length (%d).',sum(nNeuron),length(neuralWeight));
% L274
animalMeanWeight(animalIdx) = mean(neuralWeight(tempIdx),'omitnan');
% L359
if sum(nNeuron) ~= size(outDffMatOriginal,1)
```

**File / serialization boundaries:**

- L34: `save('B:\analysis\sfn2025Plot\outDffMat_zz153_PPC_spkNorm_choice_trial.mat','outDff');`
- L48: `save('B:\analysis\sfn2025Plot\outDffMat_zz153_PPC_spkNorm_choice.mat',"outDffMat");`
- L72: `save('outDffMat_zz159_PPC_spkNorm_stim.mat',"outDffMat");`
- L82: `save('B:\analysis\sfn2025Plot\TCAfit\TCA-nonneg_zz177_PPC_spkNorm_stim.mat','M','TzProj','VEpct');`
- L145: `ani = load(filename,[mouse{i}]);`
- L191: `load([datapath filesep strjoin(mouse,'_') '_dataTCA_choice.mat'], ...`
- L199: `save([datapath filesep strjoin(mouse,'_') '_fitTCA_choice_EllaTest.mat'], ...`
- L205: `load([datapath filesep 'TCA-nonneg_zz153_159_172_PPC_spkNorm_stim.mat']);`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`taskVarianceNormalizedDifference`**, L1314: `function [task1Mean,task2Mean,varianceNormalizedDifference] =  taskVarianceNormalizedDifference(stageTrialTypes,task1TrialTypeIdx,task2TrialTypeIdx,timeWindow)` — d-prime: difference of task means divided by pooled trial SD. The pooled SD is the square root of pooled variance, keeping the metric dimensionless.
  - Operations: L1323 `task1Mean = nanmean(task1TrialActivity,2);`; L1324 `task2Mean = nanmean(task2TrialActivity,2);`; L1325 `task1Variance = nanvar(task1TrialActivity,0,2);`

- **`collectTaskWindowActivity`**, L1336: `function trialActivity = collectTaskWindowActivity(stageTrialTypes,trialTypeIdx,timeWindow)`
  - Operations: L1347 `typeTrialActivity = nanmean(trialBlock(:,selectedWindow,:),2);`; L1348 `typeTrialActivity = reshape(typeTrialActivity,size(trialBlock,1),size(trialBlock,3));`

- **`scoreTaskSelectivity`**, L1357: `function [score,selectivity,activityStrength,activityThreshold] =  scoreTaskSelectivity(task1Activity,task2Activity,selectivity,minActivityPercentile,scalePercentile)` — Signed d-prime is positive for T1 and negative for T2 preference.
  - Operations: L1370 `activityThreshold = prctile(activityStrength(activeNeuron),minActivityPercentile);`; L1371 `activityScale = prctile(activityStrength(activeNeuron),scalePercentile);`

- **`scoreTaskInvariance`**, L1378: `function [score,activityStrength,activityThreshold] =  scoreTaskInvariance(task1Activity,task2Activity,selectivity,minActivityPercentile,maxInvariantDPrime)` — First require similar T1/T2 activity (small |d-prime|), then rank the surviving neurons by their mean activity across both tasks.
  - Operations: L1383 `activityStrength = mean([task1Activity task2Activity],2);`; L1391 `activityThreshold = prctile(activityStrength(activeNeuron),minActivityPercentile);`

- **`taskMetricText`**, L1397: `function metricText = taskMetricText(score,selectivity,task1Activity,task2Activity,activityStrength,activityThreshold)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`taskInvariantMetricText`**, L1409: `function metricText = taskInvariantMetricText(score,selectivity,task1Activity,task2Activity,activityStrength,activityThreshold,maxInvariantDPrime)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`collectNeuronTrials`**, L1416: `function trialMat = collectNeuronTrials(stageTrialTypes,trialTypeIdx,neuronIdx)`
  - Operations: L1428 `neuronTrials = reshape(trialBlock(neuronIdx,:,:), ...`

- **`collectTrialTypeTrials`**, L1434: `function trialMat = collectTrialTypeTrials(stageTrialTypes,trialTypeIdx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotSingleNeuronWithSem`**, L1448: `function plotSingleNeuronWithSem(timeAxis,trialMat,lineColor,lineLabel)`
  - Operations: L1449 `trialMat = smoothdata(trialMat,1,'movmean',1);`; L1450 `meanTrace = nanmean(trialMat,2);`; L1451 `nTrial = sum(isfinite(trialMat),2);`

- **`plotMeanTraceWithSem`**, L1456: `function plotMeanTraceWithSem(timeAxis,meanTrace,semTrace,lineColor,lineLabel)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotWheelSpeedTicks`**, L1467: `function plotWheelSpeedTicks(timeAxis,wheelMat,lineColor,yCenter)`
  - Operations: L1473 `speedTrace = nanmean(speedTrace,2);`; L1474 `speedTrace = smoothdata(speedTrace,1,'movmean',2);`; L1480 `speedNorm = speedTrace ./ prctile(speedTrace(validFrame),95);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m`

**Role:** function. **Source:** [analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m](TCA/TCA_optimization/fn_runTCA_nonneg.m).

**Purpose / source contract:**

> mean-center the data

**Inputs → outputs (MATLAB signature):**

```matlab
function [M,VEpct,TzProj] = fn_runTCA_nonneg(TCAmatrix)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `cp_apr`: a nonnegative Poisson/KL CP solver; TensorLy least-squares CP is not an equivalent objective.
- `tensor`: tensor storage plus explicit CP model representation.
- `ktensor`: CP factor matrices and component-weight dataclass.

**Analysis / mathematics:**

- Nonnegative CP/APR: X̂ = Σᵣ λᵣ aᵣ ⊗ bᵣ ⊗ …; Poisson/KL optimization, not unconstrained least-squares CP.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L6
nanFlag = isnan(nanmean(nanmean(nanmean(X,2),3),4));
% L28
[M,k0,info] = cp_apr(Xobs,R,'maxiters',400);
% L32
SSEw = sum( ((X - Xhat) ).^2, 'all' );   % weighted residual sum of squares
% L33
SSTw = sum( (X).^2, 'all' );            % total (weighted) sum of squares
% L36
Fit  = 1 - norm((X - Xhat), 'fro') / norm(X, 'fro');   % "Tensor Toolbox" fit
% L40
lambda = M.lambda;
% L60
total_variance = norm(Xobs)^2;
% L68
variance_explained = zeros(R, 1);
% L81
variance_explained(r) = norm(P_r)^2 / total_variance;
% L94
fprintf('Sum of individual component variances: %.4f%%\n', sum(variance_explained) * 100);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_runTCA_nonneg`**, L1: `function [M,VEpct,TzProj] = fn_runTCA_nonneg(TCAmatrix)` — mean-center the data
  - Operations: L6 `nanFlag = isnan(nanmean(nanmean(nanmean(X,2),3),4));`

- **`runTCA`**, L18: `function [M,k0,info,VEpct,TzProj] = runTCA(X,R)` — loop through R = 6; Construct tensor Wtt  = tensor(W);           % or sptensor if very sparse
  - Operations: L28 `[M,k0,info] = cp_apr(Xobs,R,'maxiters',400);`; L32 `SSEw = sum( ((X - Xhat) ).^2, 'all' );   % weighted residual sum of squares`; L33 `SSTw = sum( (X).^2, 'all' );            % total (weighted) sum of squares`

- **`TCAvar`**, L52: `function TCAvar(Xobs,M)` — --- Assume you have already run cp_apr --- R = 5; % Number of components Xobs = tensor(rand(10,20,30)); % Your data tensor [M, k0, info] = cp_apr(Xobs, R);
  - Operations: L60 `total_variance = norm(Xobs)^2;`; L68 `variance_explained = zeros(R, 1);`; L81 `variance_explained(r) = norm(P_r)^2 / total_variance;`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `analysis/TCA/TCA_optimization/fn_runTCA_RT_match.m`

**Role:** MATLAB script. **Source:** [analysis/TCA/TCA_optimization/fn_runTCA_RT_match.m](TCA/TCA_optimization/fn_runTCA_RT_match.m).

**Purpose / source contract:**

> 
> plot the TCA components
> 

**Execution sections (source order):**

1. L25: plot the TCA components

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m](TCA/TCA_optimization/fn_runTCA_nonneg.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L9
outDff = cellfun(@(x)(nanmean(x,3)), outDff,'UniformOutput',false);
% L39
subplot(1,2,2); imagesc(corr(M{nModel}.U{1})); colorbar;
% L47
imagesc(temp); colorbar; clim([prctile(temp(:),5) prctile(temp(:),95)])
% L88
RTtemp = 0.6; %RTtemp = nanmean(matchedRT(:));
```

**File / serialization boundaries:**

- L4: `dataPPC = load([datapath aniPPC filesep aniPPC '_trialTypeInfo_spkNorm.mat' ]);`
- L5: `load([datapath aniPPC filesep aniPPC '_trialTypeInfo.mat'], 'clusterLabel');`
- L19: `save('outDffMat_PPC_zz159_spkNorm_choice.mat',"outDffMat");`
- L24: `save('TCA-nonneg_zz153_zz159_PPC_spkNorm_choice.mat');`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `analysis/TCA/trialSelection/fn_selectTrialTCA_perAni.m`

**Role:** function. **Source:** [analysis/TCA/trialSelection/fn_selectTrialTCA_perAni.m](TCA/trialSelection/fn_selectTrialTCA_perAni.m).

**Purpose / source contract:**

> 1. Trial selection: load ONLY the saved trialInfo tables.

**Inputs → outputs (MATLAB signature):**

```matlab
function [TCmeanNorm,TCnorm,trials,trialTypeInfoT1,trialTypeInfoT2] = fn_selectTrialTCA_perAni(animalArea)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [organizer/trialCuration/fn_evaluateTrialTrackingBalanced.m](../organizer/trialCuration/fn_evaluateTrialTrackingBalanced.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L74
pooled = reshape(pooled, size(pooled,1), []);
% L77
scale = sqrt(mean(pooled.^2, 2, 'omitnan'));
% L96
TCmeanNorm{c}{g} = nanmean(x(:,:,idx),3);
% L126
pooled = reshape(pooled, size(pooled,1), []);
% L129
scale = sqrt(mean(pooled.^2, 2, 'omitnan'));
% L137
TCmeanNorm = cellfun(@(x) mean(x, 3, 'omitnan'), ...
```

**File / serialization boundaries:**

- L106: `save(['B:\analysis\TCA2026_RTmatch\' animalArea '_TCA_T1EM.mat'],'animalArea','files','neuronInfo','neuralTrialInfo','learningPeriods',...`
- L140: `save(['B:\analysis\TCA2026_RTmatch\' animalArea '_TCA.mat'],'animalArea','files','neuronInfo','neuralTrialInfo','learningPeriods',...`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_selectTrialTCA_perAni`**, L1: `function [TCmeanNorm,TCnorm,trials,trialTypeInfoT1,trialTypeInfoT2] = fn_selectTrialTCA_perAni(animalArea)` — 1. Trial selection: load ONLY the saved trialInfo tables.
  - Operations: L74 `pooled = reshape(pooled, size(pooled,1), []);`; L77 `scale = sqrt(mean(pooled.^2, 2, 'omitnan'));`; L96 `TCmeanNorm{c}{g} = nanmean(x(:,:,idx),3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/TCA/trialSelection/TCA_trialSelection_param.m`

**Role:** MATLAB script. **Source:** [analysis/TCA/trialSelection/TCA_trialSelection_param.m](TCA/trialSelection/TCA_trialSelection_param.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `analysis/TCA/trialSelection/TCA_trialSelection.m`

**Role:** MATLAB script. **Source:** [analysis/TCA/trialSelection/TCA_trialSelection.m](TCA/trialSelection/TCA_trialSelection.m).

**Purpose / source contract:**

> 

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [analysis/TCA/TCA_optimization/fn_runTCA_nonneg.m](TCA/TCA_optimization/fn_runTCA_nonneg.m); [analysis/TCA/trialSelection/fn_selectTrialTCA_perAni.m](TCA/trialSelection/fn_selectTrialTCA_perAni.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L25
axisLabel = reshape(axisLabel,4,2,2);
% L26
outDffCell = reshape(outDffCell,16,1);
% L29
outDffMat = reshape(outDffMat,size(outDffMat,1),size(outDffMat,2),4,2,2);
```

**File / serialization boundaries:**

- L20: `load(['B:\analysis\TCA2026_RTmatch\' animalAreas{i} '_TCA_choice.mat'],'TCmeanNorm');`
- L38: `load(['B:\analysis\TCA2026_RTmatch\' animalAreas{i} '_TCA_T1EM.mat'],'TCmeanNorm');`
- L49: `save('B:\analysis\TCA2026_RTmatch\TCAfit_stim_AC_T1EM_M8.mat','outDffMat',...`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `analysis/trackingEval/evaluate_ani_tracking.m`

**Role:** MATLAB script. **Source:** [analysis/trackingEval/evaluate_ani_tracking.m](trackingEval/evaluate_ani_tracking.m).

**Purpose / source contract:**

> directly

**Execution sections (source order):**

1. L1: directly 
2. L6: RUN tracking
3. L9: PLOT results
4. L12: plot offset map
5. L22: Thesis plot 1 -- plot the offset of tracked cell vs. non-tracked cells
6. L81: Plot 2 -- plot learning curve plot the session selected with behavior
7. L84: Plot 2 
8. L110: Plot 2 -- plot individual cells with behavio
9. L139: ALL FUNCTIONS

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [organizer/object_organzier/Animal.m](../organizer/object_organzier/Animal.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L16
imagesc(ops.offsetMap(:,:,plotIdx(i)) - nanmean(ops.offsetMap(:)));
% L19
a = squeeze(nanmean(nanmean(abs(ops.offsetMap - nanmean(ops.offsetMap(:))),1),2));
% L20
figure; plot(a); title(['mean offset is ' num2str(nanmean(a)) ' um'])
% L122
xlim([nanmean(temp(:,2))-20 nanmean(temp(:,2))+20])
% L123
ylim([nanmean(temp(:,1))-20 nanmean(temp(:,1))+20])
% L144
avgOffset = squeeze(nanmean(nanmean(abs(offsetMap- ops.refStackSelLoc(4)),1),2));
% L149
sessionCount1(k) = sum(ishereSession1{k});
% L154
offsetMap_flat = reshape(offsetMap,size(offsetMap,1)*size(offsetMap,2),[]);
% L155
offsetMapCorr = corr(offsetMap_flat,'rows','complete');
% L158
offsetDist = sum(tempDist,1);
```

**File / serialization boundaries:**

- L4: `load([datapath filesep 'ops.mat']);`
- L5: `load([datapath filesep 'stackROI_final_tracked.mat']);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`selTracking`**, L140: `function [sessionCount1,sessionCount2,ishereSession1,sessionSel1] = selTracking(ops, ishere)`
  - Operations: L144 `avgOffset = squeeze(nanmean(nanmean(abs(offsetMap- ops.refStackSelLoc(4)),1),2));`; L149 `sessionCount1(k) = sum(ishereSession1{k});`; L154 `offsetMap_flat = reshape(offsetMap,size(offsetMap,1)*size(offsetMap,2),[]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

## Rebuild acceptance checklist

1. Freeze input MAT/HDF5 metadata and representative trial arrays; preserve original IDs.
2. Port dependency contracts before numerical consumers. Resolve the unresolved-name table in the original MATLAB environment.
3. Compare inclusion masks, exact trial order, session ranking, tracked-neuron masks and event indices before comparing final curves.
4. Compare reduced responses and deterministic fits with identical splits; then compare stochastic summaries over seeds.
5. Reproduce NaN/empty/singleton behavior, ddof, reshape order and covariance assumptions.
6. Verify plot labels against saved numeric fields and error-bar replication units.
7. Run the relevant MATLAB tests listed above to generate reference expectations; translate assertions to pytest. Documentation generation did not run scientific analyses.

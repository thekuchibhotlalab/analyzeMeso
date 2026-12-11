# Preprocess: working pipelines, numerical operations, and Python rebuild dependencies

Source snapshot reviewed: 2026-12-10. This folder converts acquisition images and registration/tracking products into stable ROI identities and time courses. It also contains interactive tools and older workflows outside archive directories. Those are inventoried separately by path, not assumed to form one runnable batch pipeline. Related contracts are in the [organizer](../organizer/PYTHON_REBUILD_REFERENCE.md) and [analysis](../analysis/PYTHON_REBUILD_REFERENCE.md) guides.

## Data contracts and coordinate conventions

- Imaging arrays are typically row × column × frame; z-stacks may add repeat and depth dimensions. Suite2p binary readers require exact dimensions, dtype and frame order from ops metadata.
- ROI coordinate conventions are especially important: a polygon represented as row/column in one MATLAB routine may be x/y in a Python polygon API. `roiTracking/python/extract_TC.py` explicitly passes stored ROI coordinates to matplotlib Path as x/y while movie/mask arrays are y/x. Do not change this convention based only on a variable name.
- Registration transforms have a direction and reference frame. Distinguish initial rigid shifts, Elastix/Suite2p transforms, depth offsets and subsequent local ROI adaptation. Applying the same transform twice changes extracted activity.
- `ishere` / `ishereFinal` encode availability over sessions/depths × neurons. They are essential for later common-neuron selection. Keep excluded ROIs and exclusion reasons, not merely the surviving fluorescence matrix.
- Trace extraction produces continuous fluorescence; trial alignment, task labels, dF/F choices and decoding belong to later stages. Preserve acquisition frame rate rather than assuming all historical files use the same rate.

## Pipeline 1: parse acquisition images and reference stacks

1. Choose the appropriate `readParseData/fn_parseROI*` variant for acquisition layout: ordinary ROI arrangement, two-channel input, concatenated areas, or mean-image parsing. Do not execute every variant on the same recording.
2. Use `fn_getFOV` / `processWF/fn_splitFOV` where reconstruction of separately scanned fields is needed; verify layout, spacing and axis permutation against a reference image.
3. Read/write TIFF or HDF5 through `fn_readTiff`, `fn_readh5`, `fn_saveh5` and `fn_saveTiff`; preserve raw intensity if it is needed quantitatively. `fn_saveTiff` rescales to the uint16 range, so it is not an intensity-preserving generic serializer.
4. Build session mean images with `fn_getSessionMeanImgTif` / `fn_getMeanImgBin`, and process depth references with `fn_processZStack` or the stack-specific functions below.
5. Inspect reconstructed AC/PPC fields. Several scripts have hard-coded acquisition dimensions, FOV boundaries, depth counts and paths; move those into explicit validated configuration for Python.

Mathematically, an ROI trace is F_r(t)=Σ_{p∈ROI_r}I_p(t)/|ROI_r|. A session mean image averages over selected frames; a depth mean averages repeats at each z plane. Neither operation is motion correction by itself. Movie/image export helpers may rescale or clip intensities for display, which must not leak into quantitative extraction.

## Pipeline 2: ROI tracking across imaging sessions

The numbered `roiTracking/main` stages encode a partly interactive workflow. Their prerequisite files matter more than the numeric prefix: several stages share a number and external registration occurs between them.

1. **Create ops and initial mean-image alignment:** `step1_createOps(datapath,refIdx,refImg,...)` loads/enhances session means, optionally applies initial rigid alignment, selects a reference by mean-image correlation when needed, creates output folders and saves `ops.mat` plus initial transforms and registration inputs. `skipInitialTransform` preserves unshifted means and records zero shifts.
2. **External image registration:** produce the Elastix/Suite2p alignment outputs expected by the evaluation functions. This repository is not a self-contained replacement for the external registration setup. `example_suite2pElastixAlignment` documents one driver; inspect local paths and parameter files before use.
3. **Check/register the reference and sessions:** `step2_checkElastixSuite2pAlign` checks the external alignment and constructs/uses aligned session images. `step3_alignRefStack` prepares the depth reference. `step3_registerOffset` requires `ops.mat`, `alignedOps.mat`, and reference-stack products, registers each reference depth against the session image and writes per-session offset maps. `step3_checkOffsetMap` is a required inspection/aggregation checkpoint where its source uses those per-session products.
4. **Reconstruct images for ROI annotation:** `step4_saveMeanImg4ROI` prepares the images/reference-stack reconstructions used by manual ROI selection. `checkStep4ReconstructAlignment` checks reconstruction consistency.
5. **Manual identity/depth annotation:** `step5_manualTracking` loads or initializes `stackROI.mat`, supports existing annotations, and opens the tracking GUI. `labelLowSNR` supplies signal-quality exclusions. This is an experimenter checkpoint; a future Python pipeline needs an explicit GUI or a validated annotation importer, not an automatic silent substitute.
6. **Adapt reference ROIs to each session:** `step6_adaptROI` loads ops, alignedOps and stackROI. It combines depth selection, local in-plane offsets, low-SNR flags and field-of-view validity. It saves `stackROI_final_tracked.mat` with `roiFinal`, `ishereFinal`, offsets, depths and exclusion diagnostics.
7. **QC:** run the relevant `step7_evaluateTracking`, `step8_evaluateElastixSuite2p`, `checkStep6`, `fn_plotSingleNeuron` and offset/ROI summary tools. Verify pixel-level overlays before accepting neuron identity across days.
8. **Extract traces:** use the Python extraction module described below on the correct registered movie and final ROI coordinates, then consolidate traces through analysis/step0_createAnimals and parse trials in organizer.

### Registration mathematics and boundaries

Rigid alignment estimates translations and applies them with `circshift` in `fn_fastAlign`; this wraps pixels at edges. A zero-padded or interpolated Python translation is not numerically identical. Center mode propagates alignment outward from the middle frame; reference mode aligns each image against a fixed reference. Failures in some center-mode calls fall back to zero shift and should be logged explicitly in a port.

`fn_fastAlignTwoImgPatchwarp` calls the external PatchWarp implementation with Euclidean then affine settings. Stack-matching and `fn_registerImg2Stack` compare local image patches against reference depths, yielding depth/offset maps. Overlapping patch estimates and smoothing affect the map; preserve block size, step size, correlation objective and aggregation. `fn_estimateOffsetPatch` and the stack helpers are not interchangeable merely because both output an offset map.

ROI adaptation must preserve shift sign, row/column convention, depth indexing and the order in which transformations are composed. Test a known polygon and translation analytically, then compare saved masks and mean-image overlays to MATLAB. Retain FOV rejection counts and low-SNR decisions in the migrated metadata.

## Pipeline 3: stack matching alternative

`roiTracking/roiTrackingStack/fn_step1_processRefStack` → `fn_step2_processMatchImg` → `fn_step3_matchImgStack`, with `step2_process_all_tifs` / `step3_process_all_tifs` as batch drivers. `sessionMatchingGUI`, `matchDepthTest` and temporary offset-map inspection scripts provide manual evaluation. These operate on reference/matching stack products rather than replacing all `roiTracking/main` steps. Inspect each driver's section variables, filenames and save destinations before batching.

## Pipeline 4: Python ROI fluorescence extraction

`roiTracking/python/extract_TC.py` already implements part of the desired Python environment. Keep this implementation as a parity reference rather than translating it again.

1. `MovieTransformationProcessor` resolves session directories, reads ops dimensions and loads ROI cells.
2. `transform_movie` reads `suite2p/plane0/data_suite2p.bin`, converts ROI polygons into masks, memory-maps frames and extracts per-frame means. Despite the method name/docstring, inspect the active implementation: it reads the prepared movie; do not assume it performs a new geometric warp in the extraction loop.
3. `_extract_traces` computes one mean per ROI; empty masks return NaN. Trace output `allTraces` is frames × ROIs, which downstream organizers may transpose to neuron × frame.
4. Save `data_F.mat`; existing results are skipped unless overwrite is enabled. First-session diagnostic masks, image sums and mean images are saved for coordinate checks.
5. `debug_first_session_roi_masks.py` compares coordinate conventions and reconstruction. `extract_TC_old.py` remains outside an archive directory and is listed as an alternative, not the default pipeline. Compare their actual extraction and path behavior before replacing the current version.

Dependencies include NumPy, SciPy MAT I/O, Numba, matplotlib polygon handling and Python memory mapping. These are already-Python dependencies, not ziyiFunction translations. Optional ops/MAT structures and MATLAB object-cell conversion still need schema validation.

## Pipeline 5: continuous trace cleanup and deconvolution

1. Verify continuous trace identity and session boundaries. `fn_correctForMotionFrames` removes a long-window motion baseline and computes |dx−baseline_x|+|dy−baseline_y|. The active removal threshold is Inf in this snapshot; do not document it as actively rejecting finite-motion frames.
2. Apply the explicitly configured fluorescence/baseline operation upstream or in organizer. A generic dF/F equation is (F−F₀)/F₀, but F₀ estimation, post-dF/F baseline subtraction and time windows must come from the called implementation. Several helper names are unresolved in the checked-out repos and require locating the original dependency.
3. `preprocess/fn_deconvolveMeso` loops over neurons and calls local `deconvolveNeuron`, which wraps external `deconvolveCa`. Any neuron containing NaNs is returned as NaN by the wrapper.
4. Active local defaults are fr=15, decay_time=.12, model_ar='ar1', method='constrained'; older header prose says otherwise. The non-constrained branch references `spkmin` while its assignment is commented out. Treat this branch as a known implementation issue requiring a decision/test before a Python port, not as a validated alternative.
5. `createImagingSessionDeconv`, `checkDeconvolution` and `step7_evaluateSpkDeconv` orchestrate/inspect saved results. Separate the denoised calcium c, event estimate s and fitted parameters p.

Model: y_t=c_t+b+ε_t; c_t=Σ_jγ_jc_{t−j}+s_t, s_t≥0. The optimizer's constrained noise fit and sparsity settings must be preserved; spike estimates are model-derived events, not direct electrophysiological spikes. Calcium deconvolution is a different operation from trial averaging or TCA.

## Pipeline 6: wide-field tone response and visualization

`processWF/exampleGetToneWF` selects an acquisition-specific `fn_getToneActWF`, `_sbx` or `_SU` implementation. Read/split the fields, align stimulus epochs, compute the response maps and inspect the figures. Preserve tone order, baseline windows, repeat grouping and frame-rate settings. `@TIFFStack` and its private TIFF readers/MEX reduction code are bundled infrastructure: a tifffile/Zarr-based lazy reader can replace their role, but test tags, endian handling, slicing and reduction dimensions against reference stacks.

`fn_saveMP4` subtracts the minimum, scales by a high percentile and clips for display; `fn_saveTiff` rescales to uint16. These exports are visualization products and should not be fed back as original quantitative fluorescence.

## Python implementation sequence

1. File/schema adapters and exact image/coordinate tests.
2. Mean/FOV reconstruction and rigid/nonrigid transform fixtures.
3. ROI annotation import, depth matching and per-session adaptation.
4. Existing Python extraction validation and session trace consolidation.
5. Baseline/deconvolution parity with explicit external dependencies.
6. Automated QC figures and tracking metadata consumed by organizer.

The ledger below lists all functions, including GUI callbacks and local numerical helpers. Source excerpts retain hard-coded constants as evidence; they are not recommended universal settings. The ziyiFunction checklist separates numerical/indexing helpers from plotting/export utilities that can usually be replaced with native Python APIs.


## Source inventory and coverage

This catalogue covers 82 non-archive source files. Any directory whose name contains `archive` (case-insensitive, including `archive_oldAnalysis` and `trialSelection_archive`) is excluded. `oldAnalysis`, `legacy`, and `_old` files outside archive directories remain listed and are labelled by their paths. Tests and scripts are included to expose fixtures and execution dependencies; they are not all analysis entry points.

The per-file ledger is derived from source declarations, leading contracts and selected executable statements. Mathematical family explanations above are reviewed descriptions; statement excerpts below are evidence, not complete algorithms. Named dependency edges are static candidates, not proof of runtime resolution. MATLAB can shadow functions on the path or dispatch methods dynamically.

| File | Role | Declared functions/methods |
|---|---|---:|
| [preprocess/alignment/fn_correctForMotionFrames.m](alignment/fn_correctForMotionFrames.m) | function | 1 |
| [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) | function | 1 |
| [preprocess/alignment/fn_fastAlignStack.m](alignment/fn_fastAlignStack.m) | function | 1 |
| [preprocess/alignment/fn_fastRegStack.m](alignment/fn_fastRegStack.m) | function | 1 |
| [preprocess/alignment/fn_playMeanImg.m](alignment/fn_playMeanImg.m) | function | 1 |
| [preprocess/alignment/plotAlignmentValidation.m](alignment/plotAlignmentValidation.m) | MATLAB script | 2 |
| [preprocess/alignment/runAlignmentValidation.m](alignment/runAlignmentValidation.m) | MATLAB script | 0 |
| [preprocess/fn_estimateOffsetPatch.m](fn_estimateOffsetPatch.m) | function | 1 |
| [preprocess/fn_fastAlignTwoImgPatchwarp.m](fn_fastAlignTwoImgPatchwarp.m) | function | 1 |
| [preprocess/fn_saveMP4.m](fn_saveMP4.m) | function | 1 |
| [preprocess/fn_saveTiff.m](fn_saveTiff.m) | function | 1 |
| [preprocess/helper/fn_plotImgROI.m](helper/fn_plotImgROI.m) | function | 1 |
| [preprocess/helper/fn_readTiff.m](helper/fn_readTiff.m) | function | 1 |
| [preprocess/meanImg/fn_getFOV.m](meanImg/fn_getFOV.m) | function | 1 |
| [preprocess/meanImg/fn_getSessionMeanImgTif.m](meanImg/fn_getSessionMeanImgTif.m) | function | 1 |
| [preprocess/meanImg/fn_processZStack.m](meanImg/fn_processZStack.m) | function | 1 |
| [preprocess/parseROI_zz159temp.m](parseROI_zz159temp.m) | MATLAB script | 2 |
| [preprocess/plot_ROI_offset_validation_thesis.m](plot_ROI_offset_validation_thesis.m) | MATLAB script | 0 |
| [preprocess/preprocess/correct_2ch_recording.m](preprocess/correct_2ch_recording.m) | function | 2 |
| [preprocess/preprocess/fn_alignSessionPatchWarp.m](preprocess/fn_alignSessionPatchWarp.m) | MATLAB script | 2 |
| [preprocess/preprocess/fn_alignSessionPatchWarpROI.m](preprocess/fn_alignSessionPatchWarpROI.m) | MATLAB script | 0 |
| [preprocess/preprocess/fn_applyPadding.m](preprocess/fn_applyPadding.m) | function | 1 |
| [preprocess/preprocess/fn_bin2mp4.m](preprocess/fn_bin2mp4.m) | MATLAB script | 0 |
| [preprocess/preprocess/fn_deconvolveMeso.m](preprocess/fn_deconvolveMeso.m) | function | 2 |
| [preprocess/processWF/@TIFFStack/private/mapped_tensor_repsum.c](processWF/@TIFFStack/private/mapped_tensor_repsum.c) | C/MEX implementation | 0 |
| [preprocess/processWF/@TIFFStack/private/tiffread31_header.m](processWF/@TIFFStack/private/tiffread31_header.m) | function | 4 |
| [preprocess/processWF/@TIFFStack/private/tiffread31_readimage.m](processWF/@TIFFStack/private/tiffread31_readimage.m) | function | 8 |
| [preprocess/processWF/@TIFFStack/private/tiffread31_readtags.m](processWF/@TIFFStack/private/tiffread31_readtags.m) | function | 5 |
| [preprocess/processWF/@TIFFStack/private/TS_UnitTest.m](processWF/@TIFFStack/private/TS_UnitTest.m) | function | 11 |
| [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m) | class | 67 |
| [preprocess/processWF/exampleGetToneWF.m](processWF/exampleGetToneWF.m) | MATLAB script | 0 |
| [preprocess/processWF/fn_getToneActWF_sbx.m](processWF/fn_getToneActWF_sbx.m) | function | 2 |
| [preprocess/processWF/fn_getToneActWF_SU.m](processWF/fn_getToneActWF_SU.m) | function | 1 |
| [preprocess/processWF/fn_getToneActWF.m](processWF/fn_getToneActWF.m) | function | 1 |
| [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m) | function | 1 |
| [preprocess/readParseData/fn_getMeanImgBin.m](readParseData/fn_getMeanImgBin.m) | function | 2 |
| [preprocess/readParseData/fn_parseROI_2chan.m](readParseData/fn_parseROI_2chan.m) | function | 3 |
| [preprocess/readParseData/fn_parseROI_catArea.m](readParseData/fn_parseROI_catArea.m) | function | 3 |
| [preprocess/readParseData/fn_parseROI_meanImg.m](readParseData/fn_parseROI_meanImg.m) | function | 3 |
| [preprocess/readParseData/fn_parseROI.m](readParseData/fn_parseROI.m) | function | 1 |
| [preprocess/readParseData/fn_readh5.m](readParseData/fn_readh5.m) | function | 1 |
| [preprocess/readParseData/fn_saveh5.m](readParseData/fn_saveh5.m) | function | 2 |
| [preprocess/roiTracking/alignStep1_evaluateOffset.m](roiTracking/alignStep1_evaluateOffset.m) | MATLAB script | 14 |
| [preprocess/roiTracking/check_extractTC.m](roiTracking/check_extractTC.m) | MATLAB script | 2 |
| [preprocess/roiTracking/example/example_suite2pElastixAlignment.m](roiTracking/example/example_suite2pElastixAlignment.m) | MATLAB script | 0 |
| [preprocess/roiTracking/fn_plotSingleNeuron.m](roiTracking/fn_plotSingleNeuron.m) | function | 8 |
| [preprocess/roiTracking/fn_readBinSuite2p.m](roiTracking/fn_readBinSuite2p.m) | function | 1 |
| [preprocess/roiTracking/helper/fn_gaussianCorr.m](roiTracking/helper/fn_gaussianCorr.m) | function | 1 |
| [preprocess/roiTracking/helper/fn_readNPY.m](roiTracking/helper/fn_readNPY.m) | function | 6 |
| [preprocess/roiTracking/helper/fn_registerImg2Stack.m](roiTracking/helper/fn_registerImg2Stack.m) | function | 3 |
| [preprocess/roiTracking/helper/fn_splitSuite2pSessionImg.m](roiTracking/helper/fn_splitSuite2pSessionImg.m) | function | 2 |
| [preprocess/roiTracking/helper/fn_tempCheckBaselineSize.m](roiTracking/helper/fn_tempCheckBaselineSize.m) | function | 1 |
| [preprocess/roiTracking/main/checkDeconvolution.m](roiTracking/main/checkDeconvolution.m) | MATLAB script | 0 |
| [preprocess/roiTracking/main/checkStep2.m](roiTracking/main/checkStep2.m) | MATLAB script | 0 |
| [preprocess/roiTracking/main/checkStep4ReconstructAlignment.m](roiTracking/main/checkStep4ReconstructAlignment.m) | function | 3 |
| [preprocess/roiTracking/main/checkStep6.m](roiTracking/main/checkStep6.m) | function | 1 |
| [preprocess/roiTracking/main/createImagingSessionDeconv.m](roiTracking/main/createImagingSessionDeconv.m) | function | 2 |
| [preprocess/roiTracking/main/distibuteCoord.m](roiTracking/main/distibuteCoord.m) | MATLAB script | 0 |
| [preprocess/roiTracking/main/labelLowSNR.m](roiTracking/main/labelLowSNR.m) | MATLAB script | 1 |
| [preprocess/roiTracking/main/step1_createOps.m](roiTracking/main/step1_createOps.m) | function | 5 |
| [preprocess/roiTracking/main/step2_checkElastixSuite2pAlign.m](roiTracking/main/step2_checkElastixSuite2pAlign.m) | function | 2 |
| [preprocess/roiTracking/main/step3_alignRefStack.m](roiTracking/main/step3_alignRefStack.m) | function | 2 |
| [preprocess/roiTracking/main/step3_checkOffsetMap.m](roiTracking/main/step3_checkOffsetMap.m) | function | 1 |
| [preprocess/roiTracking/main/step3_registerOffset.m](roiTracking/main/step3_registerOffset.m) | function | 2 |
| [preprocess/roiTracking/main/step4_saveMeanImg4ROI.m](roiTracking/main/step4_saveMeanImg4ROI.m) | function | 6 |
| [preprocess/roiTracking/main/step5_manualTracking.m](roiTracking/main/step5_manualTracking.m) | function | 19 |
| [preprocess/roiTracking/main/step6_adaptROI.m](roiTracking/main/step6_adaptROI.m) | function | 17 |
| [preprocess/roiTracking/main/step7_evaluateSpkDeconv.m](roiTracking/main/step7_evaluateSpkDeconv.m) | function | 1 |
| [preprocess/roiTracking/main/step7_evaluateTracking.m](roiTracking/main/step7_evaluateTracking.m) | MATLAB script | 3 |
| [preprocess/roiTracking/main/step8_evaluateElastixSuite2p.m](roiTracking/main/step8_evaluateElastixSuite2p.m) | function | 2 |
| [preprocess/roiTracking/python/debug_first_session_roi_masks.py](roiTracking/python/debug_first_session_roi_masks.py) | Python module | 9 |
| [preprocess/roiTracking/python/extract_TC_old.py](roiTracking/python/extract_TC_old.py) | Python module | 8 |
| [preprocess/roiTracking/python/extract_TC.py](roiTracking/python/extract_TC.py) | Python module | 15 |
| [preprocess/roiTracking/roiTrackingStack/fn_step1_processRefStack.m](roiTracking/roiTrackingStack/fn_step1_processRefStack.m) | function | 2 |
| [preprocess/roiTracking/roiTrackingStack/fn_step2_processMatchImg.m](roiTracking/roiTrackingStack/fn_step2_processMatchImg.m) | function | 1 |
| [preprocess/roiTracking/roiTrackingStack/fn_step3_matchImgStack.m](roiTracking/roiTrackingStack/fn_step3_matchImgStack.m) | function | 1 |
| [preprocess/roiTracking/roiTrackingStack/matchDepthTest.m](roiTracking/roiTrackingStack/matchDepthTest.m) | MATLAB script | 7 |
| [preprocess/roiTracking/roiTrackingStack/sessionMatchingGUI.m](roiTracking/roiTrackingStack/sessionMatchingGUI.m) | function | 5 |
| [preprocess/roiTracking/roiTrackingStack/step2_process_all_tifs.m](roiTracking/roiTrackingStack/step2_process_all_tifs.m) | function | 1 |
| [preprocess/roiTracking/roiTrackingStack/step3_process_all_tifs.m](roiTracking/roiTrackingStack/step3_process_all_tifs.m) | function | 1 |
| [preprocess/roiTracking/roiTrackingStack/temp_loadMatPlotOffsetMap.m](roiTracking/roiTrackingStack/temp_loadMatPlotOffsetMap.m) | MATLAB script | 1 |
| [preprocess/testloadMeanImgSaveH5_103124.m](testloadMeanImgSaveH5_103124.m) | MATLAB script | 2 |

## ziyiFunction translation checklist

Direct = referenced from a source file in this folder. Transitive = reached through another indexed source file, including helpers elsewhere in analyzeMeso. Examples/tests/legacy scripts also contribute dependencies; the shortest chain identifies why each helper is listed. This is a conservative static inventory, not a claim that every function runs in every configuration. Plotting helpers usually need behavioral replacement, not literal translation.

| ziyiFunction source | Reachability | Shortest dependency chain | Translation role |
|---|---|---|---|
| [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) | Direct | `fn_playMeanImg` → `fn_cell2mat` | Data structure, indexing or I/O parity |
| [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m) | Direct | `alignStep1_evaluateOffset` → `fn_dirFilefun` | Data structure, indexing or I/O parity |
| [ziyiFunction/directory/fn_dirfun.m](../../ziyiFunction/directory/fn_dirfun.m) | Direct | `step1_createOps` → `fn_dirfun` | Data structure, indexing or I/O parity |
| [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) | Direct | `plot_ROI_offset_validation_thesis` → `subplot_tight` | Visualization/export equivalent |
| [ziyiFunction/math/fn_findLongestAsymptote.m](../../ziyiFunction/math/fn_findLongestAsymptote.m) | Direct | `runAlignmentValidation` → `fn_findLongestAsymptote` | Numerical/statistical or file-format implementation |
| [ziyiFunction/natsortfiles/natsort.m](../../ziyiFunction/natsortfiles/natsort.m) | Transitive | `alignStep1_evaluateOffset` → `fn_dirFilefun` → `natsortfiles` → `natsort` | Data structure, indexing or I/O parity |
| [ziyiFunction/natsortfiles/natsortfiles.m](../../ziyiFunction/natsortfiles/natsortfiles.m) | Transitive | `alignStep1_evaluateOffset` → `fn_dirFilefun` → `natsortfiles` | Data structure, indexing or I/O parity |
| [ziyiFunction/plot/color/fn_colorAlpha.m](../../ziyiFunction/plot/color/fn_colorAlpha.m) | Transitive | `plotAlignmentValidation` → `matlabColors` → `fn_colorAlpha` | Visualization/export equivalent |
| [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) | Direct | `plotAlignmentValidation` → `matlabColors` | Visualization/export equivalent |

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

### `../ziyiFunction/directory/fn_dirFilefun.m`

**Role:** function. **Source:** [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m).

**Purpose / source contract:**

> Applies a specified function to all files in a directory, capturing one or more outputs.
> If the function fails for a file, it returns an empty cell for that file.
> For single-output functions, the output is stored directly in a 1D cell array.
> 
> Inputs:
>   directoryPath - Path to the directory containing the files
>   funcHandle - Function handle to apply to each file. The function should
>                take a file path as input and return one or more outputs.
>   fileExt - File extension filter (e.g., '*.tif') to specify files to be processed.
> 
> Output:
>   outputCells - Cell array containing the output for each file. If there is a single output,
>                 each cell contains the direct output. If there are multiple outputs, each cell
>                 contains a cell array of outputs for that file.
> 
> Example usage:
>   results = fn_dirfun('/path/to/directory', @(file) myFunction(file), '*.tif');

**Inputs → outputs (MATLAB signature):**

```matlab
function outputCells = fn_dirFilefun(directoryPath, funcHandle, fileExt)
```

**Direct named dependencies:** [ziyiFunction/natsortfiles/natsortfiles.m](../../ziyiFunction/natsortfiles/natsortfiles.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_dirFilefun`**, L1: `function outputCells = fn_dirFilefun(directoryPath, funcHandle, fileExt)` — Applies a specified function to all files in a directory, capturing one or more outputs. If the function fails for a file, it returns an empty cell for that file. For single-output functions, the output is stored directly in a 1D cell array.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/directory/fn_dirfun.m`

**Role:** function. **Source:** [ziyiFunction/directory/fn_dirfun.m](../../ziyiFunction/directory/fn_dirfun.m).

**Purpose / source contract:**

> Applies a specified function to all folders in a directory, capturing one or more outputs.
> If the function fails for a folder, it returns an empty cell for that folder.
> For single-output functions, the output is stored directly in a 1D cell array.
> 
> Inputs:
>   directoryPath - Path to the directory containing the folders
>   funcHandle - Function handle to apply to each folder. The function should
>                take a folder path as input and return one or more outputs.
> 
> Output:
>   outputCells - Cell array containing the output for each folder. If there is a single output,
>                 each cell contains the direct output. If there are multiple outputs, each cell
>                 contains a cell array of outputs for that folder.
> 
> Example usage:
>   results = applyFunctionToAllFoldersAdaptiveOutput('/path/to/directory', @(folder) myFunction(folder));

**Inputs → outputs (MATLAB signature):**

```matlab
function outputCells = fn_dirfun(directoryPath, funcHandle,dirExt)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_dirfun`**, L1: `function outputCells = fn_dirfun(directoryPath, funcHandle,dirExt)` — Applies a specified function to all folders in a directory, capturing one or more outputs. If the function fails for a folder, it returns an empty cell for that folder. For single-output functions, the output is stored directly in a 1D cell array.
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

### `../ziyiFunction/math/fn_findLongestAsymptote.m`

**Role:** function. **Source:** [ziyiFunction/math/fn_findLongestAsymptote.m](../../ziyiFunction/math/fn_findLongestAsymptote.m).

**Purpose / source contract:**

> FINDLONGESTASYMPTOTE Find the longest continuous set of indices
> that are within the margin of the maximum value of the array.
> 
> Inputs:
>   y - Array of data points
>   margin - Margin of error for the asymptote
> 
> Output:
>   longestSegmentIndices - Indices of the longest continuous segment

**Inputs → outputs (MATLAB signature):**

```matlab
function [longestSegmentIndices,sideVal] = fn_findLongestAsymptote(y, margin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_findLongestAsymptote`**, L1: `function [longestSegmentIndices,sideVal] = fn_findLongestAsymptote(y, margin)` — FINDLONGESTASYMPTOTE Find the longest continuous set of indices that are within the margin of the maximum value of the array. Inputs:
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `../ziyiFunction/natsortfiles/natsort.m`

**Role:** function. **Source:** [ziyiFunction/natsortfiles/natsort.m](../../ziyiFunction/natsortfiles/natsort.m).

**Purpose / source contract:**

> Natural-order / alphanumeric sort the elements of a text array.
> 
> (c) 2012-2024 Stephen Cobeldick
> 
> Sorts text by character code and by number value. By default matches
> integer substrings and performs a case-insensitive ascending sort.
> Options to select the number format, sort order, case sensitivity, etc.
> 
> Example:
> >> A = ["x2", "x10", "x1"];
> >> natsort(A)
> ans =   "x1"  "x2"  "x10"
> 
> Syntax:
>  B = natsort(A)
>  B = natsort(A,rgx)
>  B = natsort(A,rgx,<options>)
> [B,ndx,dbg] = natsort(A,...)

**Inputs → outputs (MATLAB signature):**

```matlab
function [B,ndx,dbg] = natsort(A,rgx,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L277
idn = permute(bsxfun(@le,1:mxs,lnn),[2,1]); % TRANSPOSE lost class bug (R2013b)
% L278
ids = permute(bsxfun(@le,1:mxs,lns),[2,1]); % TRANSPOSE lost class bug (R2013b)
% L312
for ii = reshape(find(idn),1,[])
% L357
ndx = reshape(ndx,size(A));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`natsort`**, L1: `function [B,ndx,dbg] = natsort(A,rgx,varargin)` — Natural-order / alphanumeric sort the elements of a text array. (c) 2012-2024 Stephen Cobeldick
  - Operations: L277 `idn = permute(bsxfun(@le,1:mxs,lnn),[2,1]); % TRANSPOSE lost class bug (R2013b)`; L278 `ids = permute(bsxfun(@le,1:mxs,lns),[2,1]); % TRANSPOSE lost class bug (R2013b)`; L312 `for ii = reshape(find(idn),1,[])`

- **`nsGroups`**, L363: `function grp = nsGroups(vec)` — Groups in a cell array of char vectors, equivalent to [~,~,grp]=unique(vec);
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nsChkRgx`**, L370: `function nsChkRgx(rgx,chk)` — Perform some basic sanity-checks on the supplied regular expression.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nsAssert`**, L386: `function nsAssert(txt,idx,eid,opt)` — Throw an error if an option is overspecified.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`ns1s2c`**, L395: `function arr = ns1s2c(arr)` — If scalar string then extract the character vector, otherwise data is unchanged.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `../ziyiFunction/natsortfiles/natsortfiles.m`

**Role:** function. **Source:** [ziyiFunction/natsortfiles/natsortfiles.m](../../ziyiFunction/natsortfiles/natsortfiles.m).

**Purpose / source contract:**

> Natural-order / alphanumeric sort of filenames or foldernames.
> 
> (c) 2014-2024 Stephen Cobeldick
> 
> Sorts text by character code and by number value. File/folder names, file
> extensions, and path directories (if supplied) are sorted separately to
> ensure that shorter names sort before longer names. For names without
> file extensions (i.e. foldernames, or filenames without extensions) use
> the 'noext' option. Use the 'xpath' option to ignore the filepath. Use
> the 'rmdot' option to remove the folder names "." and ".." from the array.
> 
> Example:
> P = 'C:\SomeDir\SubDir';
> S = dir(fullfile(P,'*.txt'));
> S = natsortfiles(S);
> for k = 1:numel(S)
>     F = fullfile(S(k).folder,S(k).name)
> end

**Inputs → outputs (MATLAB signature):**

```matlab
function [B,ndx,dbg] = natsortfiles(A,rgx,varargin)
```

**Direct named dependencies:** [ziyiFunction/natsortfiles/natsort.m](../../ziyiFunction/natsortfiles/natsort.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L218
mat = reshape(fnm,1,[]);
% L227
mat(permute(bsxfun(@eq,vec,nmn),[2,1])) =  fnm(:);  % TRANSPOSE bug loses type (R2013b)
% L228
mat(permute(bsxfun(@lt,vec,nmn),[2,1])) = [spl{:}]; % TRANSPOSE bug loses type (R2013b)
% L268
ndx = reshape(ndx,xsz);
% L272
ndx = reshape(ndx,size(A));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`natsortfiles`**, L1: `function [B,ndx,dbg] = natsortfiles(A,rgx,varargin)` — Natural-order / alphanumeric sort of filenames or foldernames. (c) 2014-2024 Stephen Cobeldick
  - Operations: L218 `mat = reshape(fnm,1,[]);`; L227 `mat(permute(bsxfun(@eq,vec,nmn),[2,1])) =  fnm(:);  % TRANSPOSE bug loses type (R2013b)`; L228 `mat(permute(bsxfun(@lt,vec,nmn),[2,1])) = [spl{:}]; % TRANSPOSE bug loses type (R2013b)`

- **`nsfChkRgx`**, L278: `function nsfChkRgx(rgx,chk)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nsfAssert`**, L286: `function nsfAssert(txt,idx,eid,opt)` — Throw an error if an option is overspecified.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nsf1s2c`**, L295: `function arr = nsf1s2c(arr)` — If scalar string then extract the character vector, otherwise data is unchanged.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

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

## Unresolved custom dependencies

The following `fn_*` calls are not resolved to non-archive source files in either checkout. They may be missing, provided by another toolbox/repository, or dynamically bound. Do not implement them from the name alone. Validate with MATLAB `which NAME -all` in the original environment.

| Name | Referenced by |
|---|---|
| `fn_align` | [preprocess/fn_estimateOffsetPatch.m](fn_estimateOffsetPatch.m) |
| `fn_matchPlane2Stack` | [preprocess/alignment/runAlignmentValidation.m](alignment/runAlignmentValidation.m) |
| `fn_runRegStackDepth` | [preprocess/alignment/runAlignmentValidation.m](alignment/runAlignmentValidation.m) |

## Per-file reference

### `preprocess/alignment/fn_correctForMotionFrames.m`

**Role:** function. **Source:** [preprocess/alignment/fn_correctForMotionFrames.m](alignment/fn_correctForMotionFrames.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [Fnew, removalMetric] = fn_correctForMotionFrames(F,moveX,moveY,nFramesSum)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L7
moveXBaseline(tempFrame) = smoothdata(tempX,'movmean',3000);
% L8
moveYBaseline(tempFrame) = smoothdata(tempY,'movmean',3000);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_correctForMotionFrames`**, L1: `function [Fnew, removalMetric] = fn_correctForMotionFrames(F,moveX,moveY,nFramesSum)`
  - Operations: L7 `moveXBaseline(tempFrame) = smoothdata(tempX,'movmean',3000);`; L8 `moveYBaseline(tempFrame) = smoothdata(tempY,'movmean',3000);`

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/alignment/fn_fastAlign.m`

**Role:** function. **Source:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [mat_aligned, transform_coord] = fn_fastAlign(mat,method,refImg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L8
for j=1:size(mat,3); mat_aligned(:,:,j) = circshift(mat(:,:,j),transform_coord(j,:)); end
% L20
mat_aligned(:,:,i) = circshift(mat_aligned(:,:,i),t(1,:));
% L30
mat_aligned(:,:,i) = circshift(mat_aligned(:,:,i),t(1,:));
% L39
mat_aligned(:,:,i) = circshift(mat_aligned(:,:,i),t(1,:));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_fastAlign`**, L1: `function [mat_aligned, transform_coord] = fn_fastAlign(mat,method,refImg)`
  - Operations: L8 `for j=1:size(mat,3); mat_aligned(:,:,j) = circshift(mat(:,:,j),transform_coord(j,:)); end`; L20 `mat_aligned(:,:,i) = circshift(mat_aligned(:,:,i),t(1,:));`; L30 `mat_aligned(:,:,i) = circshift(mat_aligned(:,:,i),t(1,:));`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/alignment/fn_fastAlignStack.m`

**Role:** function. **Source:** [preprocess/alignment/fn_fastAlignStack.m](alignment/fn_fastAlignStack.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function zstack_aligned = fn_fastAlignStack(zstack)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L5
for j=1:size(zstack,3); zstack_aligned(:,:,j,i) = circshift(zstack(:,:,j,i),transform_coord1(j,:)); end
% L7
zstack_aligned = squeeze(mean(zstack_aligned,3));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_fastAlignStack`**, L1: `function zstack_aligned = fn_fastAlignStack(zstack)`
  - Operations: L5 `for j=1:size(zstack,3); zstack_aligned(:,:,j,i) = circshift(zstack(:,:,j,i),transform_coord1(j,:)); end`; L7 `zstack_aligned = squeeze(mean(zstack_aligned,3));`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/alignment/fn_fastRegStack.m`

**Role:** function. **Source:** [preprocess/alignment/fn_fastRegStack.m](alignment/fn_fastRegStack.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function avgCorrcoeff = fn_fastRegStack(zstackCurr, zstackRef, depthDifference, reverseFlag)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L26
concatenated2D = reshape(concatenated2D, size(concatenated2D,1)*size(concatenated2D,2), 2);
% L27
corrMatrix = corr(concatenated2D, 'Rows', 'pairwise');
% L51
concatenated2D = reshape(concatenated2D, size(concatenated2D,1)*size(concatenated2D,2), 2);
% L52
corrMatrix = corr(concatenated2D, 'Rows', 'pairwise');
% L58
avgCorrcoeff = nanmean(corrcoeffs);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_fastRegStack`**, L1: `function avgCorrcoeff = fn_fastRegStack(zstackCurr, zstackRef, depthDifference, reverseFlag)`
  - Operations: L26 `concatenated2D = reshape(concatenated2D, size(concatenated2D,1)*size(concatenated2D,2), 2);`; L27 `corrMatrix = corr(concatenated2D, 'Rows', 'pairwise');`; L51 `concatenated2D = reshape(concatenated2D, size(concatenated2D,1)*size(concatenated2D,2), 2);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/alignment/fn_playMeanImg.m`

**Role:** function. **Source:** [preprocess/alignment/fn_playMeanImg.m](alignment/fn_playMeanImg.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function meanImg = fn_playMeanImg(imgpath,varargin)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `patchwarp_across_sessions`: validated PatchWarp port or equivalent registration fit with reference fixtures.

**Configuration statements (source values, not Python defaults):**

```matlab
% L6
p.KeepUnmatched = true;
% L7
p.addParameter('saveflag', false);
% L8
p.addParameter('alignMethod', 'rigid');
```

**Analysis / mathematics:**

- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L16
meanImg{i} = temp.meanImg./ prctile(temp.meanImg(:),99.5);
```

**File / serialization boundaries:**

- L15: `temp = load([imgpath filesep filename(i).name]);`
- L60: `save([imgpath filesep 'meanImgAligned_' p.Results.alignMethod '.mat'],'meanImg');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_playMeanImg`**, L1: `function meanImg = fn_playMeanImg(imgpath,varargin)`
  - Operations: L16 `meanImg{i} = temp.meanImg./ prctile(temp.meanImg(:),99.5);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/alignment/plotAlignmentValidation.m`

**Role:** MATLAB script. **Source:** [preprocess/alignment/plotAlignmentValidation.m](alignment/plotAlignmentValidation.m).

**Purpose / source contract:**

> load data

**Execution sections (source order):**

1. L1: load data
2. L6: take out the outlier days
3. L19: plot the two animals for PPC
4. L39: all functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L53: `alignData = load([loadPath filesep fname]); alignData = alignData.allMatchStr;`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`plotArea`**, L40: `function [alignData,daySplit] = plotArea(mouseArea)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotIndiv`**, L63: `function plotIndiv(alignData, daySplit,absFlag,scatterColor)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/alignment/runAlignmentValidation.m`

**Role:** MATLAB script. **Source:** [preprocess/alignment/runAlignmentValidation.m](alignment/runAlignmentValidation.m).

**Purpose / source contract:**

> 
> check the alignment of refImg in suite2p
> check the alignment
> 

**Execution sections (source order):**

1. L152: check the alignment of refImg in suite2p
2. L155: check the alignment

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/alignment/fn_fastAlignStack.m](alignment/fn_fastAlignStack.m); [ziyiFunction/math/fn_findLongestAsymptote.m](../../ziyiFunction/math/fn_findLongestAsymptote.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `patchwarp_across_sessions`: validated PatchWarp port or equivalent registration fit with reference fixtures.

**Analysis / mathematics:**

- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L14
zstackRef = reshape(zstackRef,[size(zstackRef,1) size(zstackRef,2) nFramesPerDepth nDepth]);
% L28
zstack = reshape(zstack,[size(zstack,1) size(zstack,2) nFramesPerDepth nDepth]);
% L53
[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrCoeff,'movmean',4),0.006);
% L63
[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrCoeffCurrPatch,'movmean',4),0.006);
% L77
[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrCoeff2,'movmean',4),0.006);
% L82
[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrCoeffPatch,'movmean',4),0.006);
```

**File / serialization boundaries:**

- L49: `load(loadMeanImgName);`
- L112: `save([meanImgPath filesep 'planeMatchPatch.mat'],'allMatchStr')`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/fn_estimateOffsetPatch.m`

**Role:** function. **Source:** [preprocess/fn_estimateOffsetPatch.m](fn_estimateOffsetPatch.m).

**Purpose / source contract:**

> Registers a moving image to a fixed image using block-wise offsets.
> Inputs:
>   fixedImage - Fixed reference image
>   movingImage - Moving image to align
>   Pix - Block size (assumes square blocks, Pix x Pix)
>   fn_align - Handle to function that calculates the z-offset between patches
> Output:
>   offsetMap - Smoothed offset map for the whole image

**Inputs → outputs (MATLAB signature):**

```matlab
function offsetMap = fn_estimateOffsetPatch(refStack, movingImage, Pix)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L49
offsetMap(:,:,1) = imgaussfilt(offsetMap(:,:,1), Pix/2);  % Smoothing on Y-offsets
% L50
offsetMap(:,:,2) = imgaussfilt(offsetMap(:,:,2), Pix/2);  % Smoothing on X-offsets
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_estimateOffsetPatch`**, L1: `function offsetMap = fn_estimateOffsetPatch(refStack, movingImage, Pix)` — Registers a moving image to a fixed image using block-wise offsets. Inputs:   fixedImage - Fixed reference image   movingImage - Moving image to align
  - Operations: L49 `offsetMap(:,:,1) = imgaussfilt(offsetMap(:,:,1), Pix/2);  % Smoothing on Y-offsets`; L50 `offsetMap(:,:,2) = imgaussfilt(offsetMap(:,:,2), Pix/2);  % Smoothing on X-offsets`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/fn_fastAlignTwoImgPatchwarp.m`

**Role:** function. **Source:** [preprocess/fn_fastAlignTwoImgPatchwarp.m](fn_fastAlignTwoImgPatchwarp.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function out = fn_fastAlignTwoImgPatchwarp(refImg, targImg)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `patchwarp_across_sessions`: validated PatchWarp port or equivalent registration fit with reference fixtures.

**Analysis / mathematics:**

- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_fastAlignTwoImgPatchwarp`**, L1: `function out = fn_fastAlignTwoImgPatchwarp(refImg, targImg)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/fn_saveMP4.m`

**Role:** function. **Source:** [preprocess/fn_saveMP4.m](fn_saveMP4.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_saveMP4(A,filename,framerate)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `VideoWriter`: OpenCV/imageio/FFmpeg.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L3
A = double(reshape(A,size(A,1),size(A,2),1,[]));
% L4
A  = A - min(A(:)); A = A/prctile(A(:),99.99); A(A>=1) = 1;
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_saveMP4`**, L1: `function fn_saveMP4(A,filename,framerate)`
  - Operations: L3 `A = double(reshape(A,size(A,1),size(A,2),1,[]));`; L4 `A  = A - min(A(:)); A = A/prctile(A(:),99.99); A(A>=1) = 1;`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/fn_saveTiff.m`

**Role:** function. **Source:** [preprocess/fn_saveTiff.m](fn_saveTiff.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_saveTiff(img,tiffName, tiffPath)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_saveTiff`**, L1: `function fn_saveTiff(img,tiffName, tiffPath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/helper/fn_plotImgROI.m`

**Role:** function. **Source:** [preprocess/helper/fn_plotImgROI.m](helper/fn_plotImgROI.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_plotImgROI(img,roiCoordCell,ishere)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotImgROI`**, L1: `function fn_plotImgROI(img,roiCoordCell,ishere)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/helper/fn_readTiff.m`

**Role:** function. **Source:** [preprocess/helper/fn_readTiff.m](helper/fn_readTiff.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function img = fn_readTiff(filename,frame)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_readTiff`**, L1: `function img = fn_readTiff(filename,frame)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/meanImg/fn_getFOV.m`

**Role:** function. **Source:** [preprocess/meanImg/fn_getFOV.m](meanImg/fn_getFOV.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function imgFOV = fn_getFOV(tiffPath,fileName,frame,roiSize,roiPos,nROI)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L4
img = permute(img,[2 1 3]);xpix = size(img,1); ypix = size(img,2); nFrame = size(img,3);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getFOV`**, L1: `function imgFOV = fn_getFOV(tiffPath,fileName,frame,roiSize,roiPos,nROI)`
  - Operations: L4 `img = permute(img,[2 1 3]);xpix = size(img,1); ypix = size(img,2); nFrame = size(img,3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/meanImg/fn_getSessionMeanImgTif.m`

**Role:** function. **Source:** [preprocess/meanImg/fn_getSessionMeanImgTif.m](meanImg/fn_getSessionMeanImgTif.m).

**Purpose / source contract:**

> load the recording

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_getSessionMeanImgTif(tiffPath,fileName, savePath)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L26
for j=1:size(recording_AC,3); recording_AC_aligned(:,:,j) = circshift(recording_AC(:,:,j),transform_coordAC(j,:)); end
% L28
for j=1:size(recording_PPC,3); recording_PPC_aligned(:,:,j) = circshift(recording_PPC(:,:,j),transform_coordPPC(j,:)); end
% L31
meanAC = mean(recording_AC_aligned,3);
% L32
meanPPC = mean(recording_PPC_aligned,3);
```

**File / serialization boundaries:**

- L36: `save([savePath filesep fileName(1:end-10) '_AC.mat'],'meanAC','transform_coordAC')`
- L37: `save([savePath filesep fileName(1:end-10) '_PPC.mat'],'meanPPC','transform_coordPPC')`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getSessionMeanImgTif`**, L1: `function fn_getSessionMeanImgTif(tiffPath,fileName, savePath)` — load the recording
  - Operations: L26 `for j=1:size(recording_AC,3); recording_AC_aligned(:,:,j) = circshift(recording_AC(:,:,j),transform_coordAC(j,:)); end`; L28 `for j=1:size(recording_PPC,3); recording_PPC_aligned(:,:,j) = circshift(recording_PPC(:,:,j),transform_coordPPC(j,:)); end`; L31 `meanAC = mean(recording_AC_aligned,3);`

**Python parity checks:** Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/meanImg/fn_processZStack.m`

**Role:** function. **Source:** [preprocess/meanImg/fn_processZStack.m](meanImg/fn_processZStack.m).

**Purpose / source contract:**

> load the stack
> tiffPath = 'C:\Users\zzhu34\Documents\tempdata\zstackTest_sage';
> fileName = 'zz142_stack_102923_00001.tif';

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_processZStack(tiffPath,fileName, savePath)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L15
figure; subplot(2,1,1); imagesc(mean(recording_AC,3)); colormap gray; caxis([1 2000]); colorbar;
% L16
subplot(2,1,2); imagesc(mean(recording_PPC,3)); colormap gray; caxis([1 2000]); colorbar;
% L20
recording_AC = reshape(recording_AC,[size(recording_AC,1) size(recording_AC,2) nFramesPerDepth nDepth]);
% L21
recording_PPC = reshape(recording_PPC,[size(recording_PPC,1) size(recording_PPC,2) nFramesPerDepth nDepth]);
% L24
recording_AC = reshape(recording_AC,[size(recording_AC,1) size(recording_AC,2) nFramesPerDepth 20]);
% L25
recording_PPC = reshape(recording_PPC,[size(recording_PPC,1) size(recording_PPC,2) nFramesPerDepth 20]);
% L32
for j=1:size(recording_AC,3); recording_AC_aligned(:,:,j,i) = circshift(recording_AC(:,:,j,i),transform_coordAC(j,:)); end
% L36
for j=1:size(recording_PPC,3); recording_PPC_aligned(:,:,j,i) = circshift(recording_PPC(:,:,j,i),transform_coordPPC(j,:)); end
% L39
recording_AC_aligned = squeeze(mean(recording_AC_aligned,3));
% L40
recording_PPC_aligned = squeeze(mean(recording_PPC_aligned,3));
```

**File / serialization boundaries:**

- L43: `save([savePath filesep fileName(1:end-10) '_AC.mat'],'recording_AC_aligned','transform_coordAC')`
- L44: `save([savePath filesep fileName(1:end-10) '_PPC.mat'],'recording_PPC_aligned','transform_coordPPC')`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_processZStack`**, L1: `function fn_processZStack(tiffPath,fileName, savePath)` — load the stack tiffPath = 'C:\Users\zzhu34\Documents\tempdata\zstackTest_sage'; fileName = 'zz142_stack_102923_00001.tif';
  - Operations: L15 `figure; subplot(2,1,1); imagesc(mean(recording_AC,3)); colormap gray; caxis([1 2000]); colorbar;`; L16 `subplot(2,1,2); imagesc(mean(recording_PPC,3)); colormap gray; caxis([1 2000]); colorbar;`; L20 `recording_AC = reshape(recording_AC,[size(recording_AC,1) size(recording_AC,2) nFramesPerDepth nDepth]);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/parseROI_zz159temp.m`

**Role:** MATLAB script. **Source:** [preprocess/parseROI_zz159temp.m](parseROI_zz159temp.m).

**Purpose / source contract:**

> functions

**Execution sections (source order):**

1. L27: functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L59
meanImg = nanmean(meanImg,3);
```

**File / serialization boundaries:**

- L60: `save(saveImgname,'meanImg');`
- L71: `h5write(saveFilename,'/data',tempStack,[1 1 1],[temph5Size size(tempStack,3)]);`
- L73: `h5write(saveFilename,'/data',tempStack,[1 1 totalFrame+1],[temph5Size size(tempStack,3)]);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`saveh5`**, L29: `function saveh5(mousePath,tiffPath,filename,roiOrder,roiSize,stitchSize)`
  - Operations: L59 `meanImg = nanmean(meanImg,3);`

- **`parseFrame`**, L84: `function frameParse = parseFrame(frameIdx,frameBin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/plot_ROI_offset_validation_thesis.m`

**Role:** MATLAB script. **Source:** [preprocess/plot_ROI_offset_validation_thesis.m](plot_ROI_offset_validation_thesis.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L19
tempX = nanmean(roiFinal{i+10,cellIndex}(:,2));tempY = nanmean(roiFinal{i+10,cellIndex}(:,1));
```

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/preprocess/correct_2ch_recording.m`

**Role:** function. **Source:** [preprocess/preprocess/correct_2ch_recording.m](preprocess/correct_2ch_recording.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function correct_2ch_recording(corretionPath)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `h5read`: h5py with explicit dimension mapping.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L34
meanImg = nanmean(meanImg,3);
```

**File / serialization boundaries:**

- L11: `data_old = h5read(h5name,'/data', [ 1 1 1], [676 512 Inf], [1 1 1]);`
- L23: `h5write(saveFilename,'/data',tempStack,[1 1 1],[temph5Size size(tempStack,3)]);`
- L25: `h5write(saveFilename,'/data',tempStack,[1 1 totalFrame+1],[temph5Size size(tempStack,3)]);`
- L35: `save([saveFilename(1:end-3) '.mat'],'meanImg');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`correct_2ch_recording`**, L1: `function correct_2ch_recording(corretionPath)`
  - Operations: L34 `meanImg = nanmean(meanImg,3);`

- **`parseFrame`**, L44: `function frameParse = parseFrame(frameIdx,frameBin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/preprocess/fn_alignSessionPatchWarp.m`

**Role:** MATLAB script. **Source:** [preprocess/preprocess/fn_alignSessionPatchWarp.m](preprocess/fn_alignSessionPatchWarp.m).

**Purpose / source contract:**

> datapath = 'D:\zz153\green_AC';
> filename = dir([datapath filesep '*.mat']);
> meanImgCell = {};
> for i = 1:length(filename)
>     load([datapath filesep filename(i).name])
>     meanImgCell{i} = meanImg;
> end
> 
> meanImgCell = fn_cell2mat(meanImgCell,3);
> [meanImgCell, transform_coord] = fn_fastAlign(meanImgCell);

**Execution sections (source order):**

1. L12: now apply patch warp 
2. L26: visualize

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `patchwarp_across_sessions`: validated PatchWarp port or equivalent registration fit with reference fixtures.

**Analysis / mathematics:**

- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L47
patchwarpImg = cellfun(@(x)(x./prctile(x(:),99.9)),patchwarpImg,'UniformOutput',false);
% L49
origImg = cellfun(@(x)(x./prctile(x(:),99.9)),origImg,'UniformOutput',false);
% L60
implay(cat(3,patchwarp_results.image1_all,patchwarp_results.image2_warp2)/prctile(meanImgCell(:),99.9));
% L82
implay(cat(3,patchwarp_results.image1_all(:,:,1),patchwarp_results.image2_warp2(:,:,1)./prctile(reshape(patchwarp_results.image1_all(:,:,1),1,[]),95)));
% L83
implay(cat(3,patchwarp_results.image1_all(:,:,1),patchwarp_results.image2_all(:,:,1)./prctile(reshape(patchwarp_results.image1_all(:,:,1),1,[]),95)));
```

**File / serialization boundaries:**

- L43: `save([datapath filesep 'patchWarp_aligned.mat'],'patchwarpImg','origImg')`
- L64: `load('C:\Users\zzhu34\Documents\tempdata\zz153_AC\session87_patchwarpTest\suite2p\plane0\Fall.mat','ops');`
- L69: `load('C:\Users\zzhu34\Documents\tempdata\zz153_AC\session1_patchwarpTest\suite2p\plane0\Fall.mat','ops');`
- L96: `load(path1,'ops');`
- L102: `load(path2,'ops');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`applyPadding`**, L87: `function newImg = applyPadding(img,desizedSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadData`**, L94: `function patchwarp_results = loadData(dateStr1,dateStr2,loadPath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/preprocess/fn_alignSessionPatchWarpROI.m`

**Role:** MATLAB script. **Source:** [preprocess/preprocess/fn_alignSessionPatchWarpROI.m](preprocess/fn_alignSessionPatchWarpROI.m).

**Purpose / source contract:**

> 
> 
> then, apply transformation of ROI masks
> other things to try:

**Execution sections (source order):**

1. L53: then, apply transformation of ROI masks
2. L82: other things to try:

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/preprocess/fn_applyPadding.m](preprocess/fn_applyPadding.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `patchwarp_across_sessions`: validated PatchWarp port or equivalent registration fit with reference fixtures.

**Analysis / mathematics:**

- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L25
roisMask{k} = poly2mask(double(tempCoord(:,1)),double(tempCoord(:,2)),size(Img1,1),size(Img1,2));
% L44
tempImg1 = Img2(:,:,1);tempImg1 = tempImg1./prctile(tempImg1(:),99.8);
% L45
tempImg2 = Img1(:,:,1);tempImg2 = tempImg2./prctile(tempImg2(:),99.8);
% L61
subplot(1,3,1);temp = Img1(:,:,1); imagesc(temp/prctile(temp(:),99.8));colormap gray;caxis([0 1])
% L67
subplot(1,3,2);temp = Img2(:,:,1); imagesc(temp/prctile(temp(:),99.8));colormap gray;caxis([0 1])
% L75
imagesc(temp/prctile(temp(:),99.8));colormap gray;caxis([0 1])
```

**File / serialization boundaries:**

- L9: `load(['G:\rockfish\ziyi\zz159_PPC\batch4\20240629\suite2p\plane0\Fall.mat'],'ops','iscell','stat');`
- L31: `load(['G:\rockfish\ziyi\zz159_PPC\batch8\20240727\suite2p\plane0\Fall.mat'],'ops','iscell','stat');`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/preprocess/fn_applyPadding.m`

**Role:** function. **Source:** [preprocess/preprocess/fn_applyPadding.m](preprocess/fn_applyPadding.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function newImg = fn_applyPadding(img,desizedSize)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_applyPadding`**, L1: `function newImg = fn_applyPadding(img,desizedSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/preprocess/fn_bin2mp4.m`

**Role:** MATLAB script. **Source:** [preprocess/preprocess/fn_bin2mp4.m](preprocess/fn_bin2mp4.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `VideoWriter`: OpenCV/imageio/FFmpeg.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L6
A = double(reshape(A,lx,ly,1,[]));
% L7
A  = A - min(A(:)); A = A/prctile(A(:),99.999); A(A>=1) = 1;
```

**File / serialization boundaries:**

- L3: `fileID = fopen('C:\Users\zzhu34\Documents\tempdata\zz159_patchwarp_test\suite2p\plane0\data.bin','r'); % open binary file`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/preprocess/fn_deconvolveMeso.m`

**Role:** function. **Source:** [preprocess/preprocess/fn_deconvolveMeso.m](preprocess/fn_deconvolveMeso.m).

**Purpose / source contract:**

> [s,c,p] = deconvolveDff(sessionDff,varargin)
> Input Arguments --
> sessionDff: cell array (multi-session) or matrix (single-session).
>   Each session shaped in nNeuronXframes.
> 
> Varargin --
> 'pars': optinoal decay parameter of each neuron, shape of [nNeuron,1] for
> dacay or [nNeuron,2] for both rise and decay. If given, shared between
> all sessions.
> 'fr': frame rate. default = 15.63.
> 'decay_time': decay time (sec) is only used to set sparness parameter.
>   default = 0.7
> 'method': algorithm. 'foopsi'(default), 'constrained', 'threshold'
> 'model_ar': order of the model. 'ar1', 'ar2'(default), 'exp2' or 'kernel'
> 'lam_pr': prob of spk in each frame, sparseness parameter. default = 0.9
> 'spk_SNR': minimum signal strength (in std unit) to detect a spike. default = 0
>   reasonable choice are from 0.1 - 1 (std)
> 

**Inputs → outputs (MATLAB signature):**

```matlab
function [s,c,p] = fn_deconvolveMeso(sessionDff,varargin)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `deconvolveCa`: validated OASIS/FOOPSI implementation with matching AR/noise settings.

**Configuration statements (source values, not Python defaults):**

```matlab
% L24
p.KeepUnmatched = true;
% L25
p.addParameter('pars', [])
% L60
p.KeepUnmatched = true;
% L61
p.addParameter('fr', 15)
% L62
p.addParameter('decay_time', 0.12)
% L63
p.addParameter('model_ar', 'ar1')
% L64
p.addParameter('method', 'constrained')
% L65
p.addParameter('lam_pr', 0.9)
% L66
p.addParameter('spk_SNR', 0)
```

**Analysis / mathematics:**

- Calcium deconvolution: yₜ = cₜ + b + εₜ, cₜ = Σⱼγⱼcₜ₋ⱼ + sₜ, with nonnegative events and method-specific sparsity/noise constraints.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L77
[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'optimize_pars',true,...
% L80
[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'pars',pars,...
% L85
[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'optimize_pars',true,...
% L88
[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'pars',pars,...
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_deconvolveMeso`**, L1: `function [s,c,p] = fn_deconvolveMeso(sessionDff,varargin)` — [s,c,p] = deconvolveDff(sessionDff,varargin) Input Arguments -- sessionDff: cell array (multi-session) or matrix (single-session).   Each session shaped in nNeuronXframes.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`deconvolveNeuron`**, L58: `function [c_deconv,s_deconv,ops] = deconvolveNeuron(neuronDff,pars,varargin)`
  - Operations: L77 `[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'optimize_pars',true,...`; L80 `[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'pars',pars,...`; L85 `[c_deconv,s_deconv,ops] = deconvolveCa(neuronDff,model_ar,'method',method,'optimize_pars',true,...`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/processWF/@TIFFStack/private/mapped_tensor_repsum.c`

**Role:** C/MEX implementation. **Source:** [preprocess/processWF/@TIFFStack/private/mapped_tensor_repsum.c](processWF/@TIFFStack/private/mapped_tensor_repsum.c).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/processWF/@TIFFStack/private/tiffread31_header.m`

**Role:** function. **Source:** [preprocess/processWF/@TIFFStack/private/tiffread31_header.m](processWF/@TIFFStack/private/tiffread31_header.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [TIF, HEADER, INFO] = tiffread31_header(file_name)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L34: `TIF.file = fopen(file_name,'r','l');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`tiffread31_header`**, L1: `function [TIF, HEADER, INFO] = tiffread31_header(file_name)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`file_seek`**, L330: `function file_seek(fpos)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`consolidate_strips`**, L337: `function consolidate_strips(BytesPerPlane)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readIFDentry`**, L367: `function [entry_tag, entry_val, entry_cnt] = readIFDentry(strTagSizeClass, nInlineBytes)` — - Read the IFD entry descriptor
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/processWF/@TIFFStack/private/tiffread31_readimage.m`

**Role:** function. **Source:** [preprocess/processWF/@TIFFStack/private/tiffread31_readimage.m](processWF/@TIFFStack/private/tiffread31_readimage.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [data, stack] = tiffread31_readimage(TIF, HEADER, vnFrames)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L152
pixels{c} = reshape(bytes((1+n_pix*(c-1)):(n_pix*c)), FRAME.width, FRAME.height)';
% L157
pixels{c} = reshape(bytes(c:spp:c+spp*n_pix-spp), FRAME.width, FRAME.height)';
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`tiffread31_readimage`**, L1: `function [data, stack] = tiffread31_readimage(TIF, HEADER, vnFrames)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`file_seek`**, L138: `function file_seek(fpos)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`read_pixels`**, L146: `function pixels = read_pixels(offsets, FRAME)`
  - Operations: L152 `pixels{c} = reshape(bytes((1+n_pix*(c-1)):(n_pix*c)), FRAME.width, FRAME.height)';`; L157 `pixels{c} = reshape(bytes(c:spp:c+spp*n_pix-spp), FRAME.width, FRAME.height)';`

- **`read_plane`**, L163: `function bytes = read_plane(offset, plane_nb, bytes_nb, FRAME)` — return an empty array if the sample format has zero bits
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`read_next_strip`**, L203: `function strip = read_next_strip(offset, plane_nb, FRAME)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`splitMetamorph`**, L228: `function [MMstack, MMwavelength, MMprivate2] = splitMetamorph(imgCnt)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseMetamorphInfoLine`**, L261: `function mmi = parseMetamorphInfoLine(line, mmi)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseMetamorphInfo`**, L316: `function res = parseMetamorphInfo(lines, cnt)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/processWF/@TIFFStack/private/tiffread31_readtags.m`

**Role:** function. **Source:** [preprocess/processWF/@TIFFStack/private/tiffread31_readtags.m](processWF/@TIFFStack/private/tiffread31_readtags.m).

**Purpose / source contract:**

> set defaults values:

**Inputs → outputs (MATLAB signature):**

```matlab
function [sTags] = tiffread31_readtags(TIF, HEADER, vnFrame)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`tiffread31_readtags`**, L1: `function [sTags] = tiffread31_readtags(TIF, HEADER, vnFrame)` — set defaults values:
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`file_seek`**, L298: `function file_seek(fpos)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`consolidate_strips`**, L305: `function consolidate_strips(BytesPerPlane)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readIFDentry`**, L336: `function [entry_tag, entry_val, entry_cnt] = readIFDentry(strTagSizeClass, nInlineBytes)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readLSMinfo`**, L379: `function R = readLSMinfo()` — Read part of the LSM info table version 2 this provides only very partial information, since the offset indicate that additional data is stored in the file
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/processWF/@TIFFStack/private/TS_UnitTest.m`

**Role:** function. **Source:** [preprocess/processWF/@TIFFStack/private/TS_UnitTest.m](processWF/@TIFFStack/private/TS_UnitTest.m).

**Purpose / source contract:**

> - Make sure TIFFStack is on the path

**Inputs → outputs (MATLAB signature):**

```matlab
function TS_UnitTest(strFilename)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L81
tfFrame = permute(imread(strFilename, 'Index', nFrame, 'Info', sInfo), [1 2 4 3]);
% L100
tsStack = permute(tsStack, [3 1 2 4]);
% L101
tfStack = permute(tfStack, [3 1 2 4]);
% L118
tfFrame = permute(imread(strFilename, 'Index', nFrame, 'Info', sInfo), [1 2 4 3]);
% L159
tfStack = reshape(tfStack, [size(tfStack, 1) size(tfStack, 2) 1 1 nNumFrames size(tfStack, 4)]);
```

**File / serialization boundaries:**

- L164: `save(strMatFile, 'tsStack');`
- L165: `s = load(strMatFile);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`TS_UnitTest`**, L14: `function TS_UnitTest(strFilename)` — - Make sure TIFFStack is on the path
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_RunTestsOnFile`**, L69: `function TSUT_RunTestsOnFile(strFilename)`
  - Operations: L81 `tfFrame = permute(imread(strFilename, 'Index', nFrame, 'Info', sInfo), [1 2 4 3]);`; L100 `tsStack = permute(tsStack, [3 1 2 4]);`; L101 `tfStack = permute(tfStack, [3 1 2 4]);`

- **`TSUT_TestReferencing`**, L181: `function TSUT_TestReferencing(tsStack, tfStack, strTestName)` — - Test stack sizes
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_compareRef`**, L249: `function TSUT_compareRef(varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_compareEndRefs`**, L268: `function TSUT_compareEndRefs`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`ae`**, L295: `function ae(a, b)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_testInvalidRef`**, L302: `function TSUT_testInvalidRef(strErrorID, varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_TestOverloads`**, L327: `function TSUT_TestOverloads(tsStack, tfStack, strTestName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_TO_TestOverload`**, L334: `function TSUT_TO_TestOverload(fhFun)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_assertFail`**, L357: `function TSUT_assertFail(strErrorID, strCommand)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TSUT_subs2str`**, L380: `function strSubs = TSUT_subs2str(varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/processWF/@TIFFStack/TIFFStack.m`

**Role:** class. **Source:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m).

**Purpose / source contract:**

> <strong>TIFFStack</strong> - Manipulate a TIFF file like a tensor
> 
> Usage: tsStack = <<strong>TIFFStack</strong>(strFilename <, bInvert, vnInterleavedFrameDims>)
> 
> A TIFFStack object behaves like a read-only memory mapped TIFF file.  The
> entire image stack is treated as a matlab tensor.  Each frame of the file must
> have the same dimensions.  Reading the image data is optimised to the extent
> possible; the header information is only read once.
> 
> If this software is useful to your academic work, please cite our
> publication in lieu of thanks:
> 
> D R Muir and B M Kampa, 2015. "FocusStack and StimServer: a new open
>    source MATLAB toolchain for visual stimulation and analysis of two-photon
>    calcium neuronal imaging data". Frontiers in Neuroinformatics 8 (85).
>    DOI: <a href="http://dx.doi.org/10.3389/fninf.2014.00085">10.3389/fninf.2014.00085</a>
> 
> This class attempts to use the version of tifflib built-in to recent

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/private/mapped_tensor_repsum.c](processWF/@TIFFStack/private/mapped_tensor_repsum.c); [preprocess/processWF/@TIFFStack/private/tiffread31_header.m](processWF/@TIFFStack/private/tiffread31_header.m); [preprocess/processWF/@TIFFStack/private/tiffread31_readimage.m](processWF/@TIFFStack/private/tiffread31_readimage.m); [preprocess/processWF/@TIFFStack/private/tiffread31_readtags.m](processWF/@TIFFStack/private/tiffread31_readtags.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L438
oStack = permute(oStack, [2 1 3:numel(vnStackDims)]);
% L474
oStack = permute(oStack, [1 2 5 4 3]);
% L673
tnFrameIndices = reshape(1:oStack.vnDataSize(3), ...
% L679
S.subs = [S.subs(1:2) reshape(vnFrameIndices, [], 1) S.subs(end)];
% L696
tfData = reshape(tfData, vnOutputSize);
% L699
tfData = permute(tfData, oStack.vnDimensionOrder);
% L704
tfData = reshape(tfData, vnRetDataSize);
% L829
oStack = permute(oStack, vnNewOrder);
% L839
oStack = permute(oStack, [2 1]);
% L932
tfResult = sum(oStack, nDim, 'default', true);
```

**File / serialization boundaries:**

- L414: `oStack.TIF.file = fopen(strFilename, 'r', 'l');`
- L498: `if (isfield(oStack.TIF_tr31, 'file') && ~isempty(fopen(oStack.TIF_tr31.file)))`
- L1509: `fid = fopen(strFile);`
- L1510: `strFile = fopen(fid);`
- L1525: `if (ismember(fid, fopen('all')))`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`TIFFStack`**, L180: `function oStack = TIFFStack(strFilename, bInvert, vnInterleavedFrameDims, bForceTiffread)` — - Check usage
  - Operations: L438 `oStack = permute(oStack, [2 1 3:numel(vnStackDims)]);`; L474 `oStack = permute(oStack, [1 2 5 4 3]);`

- **`delete`**, L489: `function delete(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`diagnostic`**, L504: `function diagnostic(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`diagnostic_HEADER`**, L518: `function [TIF, HEADER] = diagnostic_HEADER(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`subsref`**, L526: `function [varargout] = subsref(oStack, S)`
  - Operations: L673 `tnFrameIndices = reshape(1:oStack.vnDataSize(3), ...`; L679 `S.subs = [S.subs(1:2) reshape(vnFrameIndices, [], 1) S.subs(end)];`; L696 `tfData = reshape(tfData, vnOutputSize);`

- **`getFilename`**, L717: `function strFilename = getFilename(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getImageInfo`**, L721: `function sImageInfo = getImageInfo(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getImageTags`**, L725: `function vsTags = getImageTags(oStack, vnFrames)` — getImageTags - METHOD Read TIFF tags for individual frames Usage: vsTags = getImageTags(oStack, vnFrames)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getInvert`**, L746: `function bInvert = getInvert(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getDataClass`**, L750: `function strDataClass = getDataClass(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`numel`**, L755: `function [n] = numel(oStack, varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`size`**, L760: `function [varargout] = size(oStack, vnDimensions)` — - Get original tensor size, and extend dimensions if necessary
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`ndims`**, L817: `function [nNumDims] = ndims(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`permute`**, L822: `function [oStack] = permute(oStack, vnNewOrder)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`ipermute`**, L827: `function [oStack] = ipermute(oStack, vnOldOrder)`
  - Operations: L829 `oStack = permute(oStack, vnNewOrder);`

- **`cstranspose`**, L833: `function [oStack] = cstranspose(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`transpose`**, L838: `function [oStack] = transpose(oStack)`
  - Operations: L839 `oStack = permute(oStack, [2 1]);`

- **`cat`**, L843: `function [varargout] = cat(varargin) %#ok<STOUT>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`horzcat`**, L848: `function [varargout] = horzcat(varargin) %#ok<STOUT>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`vertcat`**, L853: `function [varargout] = vertcat(varargin) %#ok<STOUT>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`end`**, L860: `function nLength = end(oStack, nEndDim, nTotalRefDims)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`sum`**, L872: `function [tfResult, tnNumNonNaNs] = sum(oStack, nDim, flag, bIgnoreNaNs)` — - If this function is called, it must be a sum over the entire stack
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nansum`**, L925: `function tfResult = nansum(oStack, nDim)`
  - Operations: L932 `tfResult = sum(oStack, nDim, 'default', true);`

- **`mean`**, L936: `function y = mean(x,dim,flag, bIgnoreNaNs)`
  - Operations: L954 `[y, tnNumNonNaNs] = sum(x, dim, 'double', bIgnoreNaNs);`

- **`nanmean`**, L964: `function y = nanmean(x,dim)`
  - Operations: L971 `y = mean(x,dim,'default', true);`

- **`sort`**, L977: `function tfSorted = sort(oStack, varargin)` — - Warn about loss of function
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`prctile`**, L990: `function tfPrctile = prctile(oStack, varargin)` — - Warn about loss of function
  - Operations: L999 `tfPrctile = prctile(subsref(oStack, sSubs), varargin{:});`

- **`cast`**, L1005: `function tfStack = cast(oStack, strClass, oTemplate)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`double`**, L1024: `function tfStack = double(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`single`**, L1028: `function tfStack = single(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`int8`**, L1032: `function tfStack = int8(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`int16`**, L1036: `function tfStack = int16(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`int32`**, L1040: `function tfStack = int32(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`int64`**, L1044: `function tfStack = int64(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`uint8`**, L1048: `function tfStack = uint8(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`uint16`**, L1052: `function tfStack = uint16(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`uint32`**, L1056: `function tfStack = uint32(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`uint64`**, L1060: `function tfStack = uint64(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isnumeric`**, L1066: `function bIsNumeric = isnumeric(~)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isfloat`**, L1070: `function bIsFloat = isfloat(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isinteger`**, L1080: `function bIsInteger = isinteger(oStack)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`set`**, L1093: `function set.bInvert(oStack, bInvert)` — - Check contents
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`saveobj`**, L1106: `function sSerialised = saveobj(tsStack)` — - Serialise object and remove transient properties
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadobj`**, L1121: `function oStack = loadobj(sSavedVar)` — - Create a new TIFFStack
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_data_tiffread`**, L1144: `function [tfData] = TS_read_data_tiffread(oStack, cIndices, bLinearIndexing)` — - Fix up final index dimensions, if necessary
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_data_Tiff`**, L1223: `function [tfData] = TS_read_data_Tiff(oStack, cIndices, bLinearIndexing)` — - Convert colon indexing
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_data_MappedTensor`**, L1349: `function [tfData] = TS_read_data_MappedTensor(oStack, cIndices, bLinearIndexing)` — - Fix up subsample detection for unitary dimensions
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`GetLinearIndicesForRefs`**, L1408: `function [vnLinearIndices, vnDimRefSizes] = GetLinearIndicesForRefs(cRefs, vnLims, hRepSumFunc)` — - Find colon references
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`mapped_tensor_repsum_nomex`**, L1468: `function [vfDest] = mapped_tensor_repsum_nomex(vfSourceA, vfSourceB)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isvalidsubscript`**, L1475: `function isvalidsubscript(oRefs)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`get_full_file_path`**, L1506: `function strFullPath = get_full_file_path(strFile)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`iscolon`**, L1538: `function bIsColon = iscolon(ref)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nanemptymin`**, L1543: `function fVal = nanemptymin(fVal, fTestVal)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_striped_separate`**, L1552: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_striped_separate(tfImageBuffer, tlStack, spp, ~, h, rps, ~, ~, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_striped_chunky`**, L1571: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_striped_chunky(tfImageBuffer, tlStack, ~, ~, h, rps, ~, ~, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_tiled_separate`**, L1588: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_tiled_separate(tfImageBuffer, tlStack, spp, w, h, ~, tWidth, tHeight, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_tiled_chunky`**, L1610: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_tiled_chunky(tfImageBuffer, tlStack, ~, w, h, ~, tWidth, tHeight, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_set_directory`**, L1629: `function TS_set_directory(tlStack, nDirectory) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_striped_separate_pre2014`**, L1637: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_striped_separate_pre2014(tfImageBuffer, tlStack, spp, ~, h, rps, ~, ~, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_striped_chunky_pre2014`**, L1656: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_striped_chunky_pre2014(tfImageBuffer, tlStack, ~, ~, h, rps, ~, ~, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_tiled_separate_pre2014`**, L1673: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_tiled_separate_pre2014(tfImageBuffer, tlStack, spp, w, h, ~, tWidth, tHeight, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_read_Tiff_tiled_chunky_pre2014`**, L1695: `function [vfOutputPixels, tfImageBuffer] = TS_read_Tiff_tiled_chunky_pre2014(tfImageBuffer, tlStack, ~, w, h, ~, tWidth, tHeight, vnFrameLinearIndices) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TS_set_directory_pre2014`**, L1714: `function TS_set_directory_pre2014(tlStack, nDirectory) %#ok<DEFNU>`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`TiffgetTag`**, L1721: `function tagValue = TiffgetTag(oTiff,tagId)` — getTag  Retrieve tag from image.   tagValue = getTag(tagId) retrieves the value of the tag tagId   from the current directory.  tagId may be specified either via   the Tiff.TagID property or as a char string.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`GetMexFunctionHandles`**, L1760: `function [hRepSumFunc] = GetMexFunctionHandles` — - Try to use cache for function handle
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`IsImageJBigStack`**, L1803: `function [bIsImageJBigStack, bIsImageJHyperStack, vnStackDims, vnInterleavedFrameDims] = IsImageJBigStack(sInfo, nApparentSize)` — - Set up default return arguments
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`OpenImageJBigStack`**, L1874: `function [mtHandle, bUseMappedTensor, strDataClass] = OpenImageJBigStack(oStack, vnStackDims)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/processWF/exampleGetToneWF.m`

**Role:** MATLAB script. **Source:** [preprocess/processWF/exampleGetToneWF.m](processWF/exampleGetToneWF.m).

**Purpose / source contract:**

> First specify the

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/processWF/fn_getToneActWF_SU.m](processWF/fn_getToneActWF_SU.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/processWF/fn_getToneActWF_sbx.m`

**Role:** function. **Source:** [preprocess/processWF/fn_getToneActWF_sbx.m](processWF/fn_getToneActWF_sbx.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [imgBaselineAvg,imgPresAvg] = fn_getToneActWF_sbx(fileName,paramFun)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L20
imgFOV = reshape(imgFOV,size(imgFOV,1),size(imgFOV,2),nFramesPerTone,nTones);
% L24
imgBaseline{j}{i} = mean(temp(:,:,1:toneOnset),3);
% L25
imgPres{j}{i} =  mean(temp(:,:,toneOnset+1:end),3);
% L32
imgPresAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgPres,'UniformOutput',false),3);
% L33
imgBaselineAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgBaseline,'UniformOutput',false),3);
% L35
imgBaselineF = mean(imgBaselineAvg,3); imgBaselineF(imgBaselineF<0) = 0; imgBaselineF = imgBaselineF+20;
% L42
K = (1/smoothRange.^2)*ones(smoothRange,smoothRange);
% L43
tempImg = conv2(imgPresAvg(:,:,i)-imgBaselineAvg(:,:,i),K,'same');
% L44
tempBaseline = conv2(imgBaselineF,K,'same');
% L51
tempImg = conv2(mean(imgPresAvg,3)-mean(imgBaselineAvg,3),K,'same');
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getToneActWF_sbx`**, L1: `function [imgBaselineAvg,imgPresAvg] = fn_getToneActWF_sbx(fileName,paramFun)`
  - Operations: L20 `imgFOV = reshape(imgFOV,size(imgFOV,1),size(imgFOV,2),nFramesPerTone,nTones);`; L24 `imgBaseline{j}{i} = mean(temp(:,:,1:toneOnset),3);`; L25 `imgPres{j}{i} =  mean(temp(:,:,toneOnset+1:end),3);`

- **`loadSbx`**, L72: `function frames = loadSbx(filename,startFrame,nFrame)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/processWF/fn_getToneActWF_SU.m`

**Role:** function. **Source:** [preprocess/processWF/fn_getToneActWF_SU.m](processWF/fn_getToneActWF_SU.m).

**Purpose / source contract:**

> tiffPath = 'D:\labData\2pData_meso\zz129';
> fileName = 'zz128_AC_00001.tif';
> roiOps.nROI = 6;
> roiOps.ylen = 200;
> roiOps.roiPos = [1 2 3 4 5 6]

**Inputs → outputs (MATLAB signature):**

```matlab
function [imgBaselineAvg,imgPresDff] = fn_getToneActWF_SU(filename, roiOps)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L51
imgBaseline{j}{i} = mean(imgFOV(:,:,1:toneOnset-1),3);
% L52
imgPres{j}{i} = mean(imgFOV(:,:,toneOnset+1:toneOnset+6),3);
% L58
imgPresAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgPres,'UniformOutput',false),3);
% L59
imgBaselineAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgBaseline,'UniformOutput',false),3);
% L62
imgBaselineAvgRep = repmat(nanmean(nanmean(imgBaselineAvg,1),2),[size(imgBaselineAvg,1) size(imgBaselineAvg,2) 1]);
% L63
imgBaselineF = mean(imgBaselineAvg,3);
% L70
imgPresAvgTemp = conv2(imgPresAvg(:,:,i),K,'same');
% L71
imgBaselineAvgTemp = conv2(imgBaselineAvg(:,:,i),K,'same');
% L85
imgPresDffAvgAllTone = nanmean(imgPresDff,3); dffLimit = 0.1;
% L98
imgBaselineTemp = nanmean(imgBaselineAvg,3);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getToneActWF_SU`**, L1: `function [imgBaselineAvg,imgPresDff] = fn_getToneActWF_SU(filename, roiOps)` — tiffPath = 'D:\labData\2pData_meso\zz129'; fileName = 'zz128_AC_00001.tif'; roiOps.nROI = 6; roiOps.ylen = 200;
  - Operations: L51 `imgBaseline{j}{i} = mean(imgFOV(:,:,1:toneOnset-1),3);`; L52 `imgPres{j}{i} = mean(imgFOV(:,:,toneOnset+1:toneOnset+6),3);`; L58 `imgPresAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgPres,'UniformOutput',false),3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/processWF/fn_getToneActWF.m`

**Role:** function. **Source:** [preprocess/processWF/fn_getToneActWF.m](processWF/fn_getToneActWF.m).

**Purpose / source contract:**

> tiffPath = 'D:\labData\2pData_meso\zz129';
> fileName = 'zz128_AC_00001.tif';
> roiOps.nROI = 6;
> roiOps.ylen = 200;
> roiOps.roiPos = [1 2 3 4 5 6]

**Inputs → outputs (MATLAB signature):**

```matlab
function [imgBaselineAvg,imgPresDff] = fn_getToneActWF(filename, roiOps)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L48
imgBaseline{j}{i} = mean(imgFOV(:,:,(tempIdx(j)+1):(tempIdx(j)+toneOnset-1)),3);
% L49
imgPres{j}{i} = mean(imgFOV(:,:,(tempIdx(j)+toneOnset+1):(tempIdx(j)+toneOnset+6)),3);
% L54
imgPresAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgPres,'UniformOutput',false),3);
% L55
imgBaselineAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgBaseline,'UniformOutput',false),3);
% L58
imgBaselineAvgRep = repmat(nanmean(nanmean(imgBaselineAvg,1),2),[size(imgBaselineAvg,1) size(imgBaselineAvg,2) 1]);
% L59
imgBaselineF = mean(imgBaselineAvg,3);
% L66
imgPresAvgTemp = conv2(imgPresAvg(:,:,i),K,'same');
% L67
imgBaselineAvgTemp = conv2(imgBaselineAvg(:,:,i),K,'same');
% L81
imgPresDffAvgAllTone = nanmean(imgPresDff,3); dffLimit = 0.005;
% L91
imgBaselineTemp = nanmean(imgBaselineAvg,3);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getToneActWF`**, L1: `function [imgBaselineAvg,imgPresDff] = fn_getToneActWF(filename, roiOps)` — tiffPath = 'D:\labData\2pData_meso\zz129'; fileName = 'zz128_AC_00001.tif'; roiOps.nROI = 6; roiOps.ylen = 200;
  - Operations: L48 `imgBaseline{j}{i} = mean(imgFOV(:,:,(tempIdx(j)+1):(tempIdx(j)+toneOnset-1)),3);`; L49 `imgPres{j}{i} = mean(imgFOV(:,:,(tempIdx(j)+toneOnset+1):(tempIdx(j)+toneOnset+6)),3);`; L54 `imgPresAvg = fn_cell2mat(cellfun(@(x)(mean(fn_cell2mat(x,3),3)),imgPres,'UniformOutput',false),3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/processWF/fn_splitFOV.m`

**Role:** function. **Source:** [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m).

**Purpose / source contract:**

> Get number of ROIs and image size

**Inputs → outputs (MATLAB signature):**

```matlab
function [roiMovies, reconstructedFOV] = fn_splitFOV(movie, roiOps)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L13
totalROIY = sum(yLen);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_splitFOV`**, L1: `function [roiMovies, reconstructedFOV] = fn_splitFOV(movie, roiOps)` — Get number of ROIs and image size
  - Operations: L13 `totalROIY = sum(yLen);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/readParseData/fn_getMeanImgBin.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_getMeanImgBin.m](readParseData/fn_getMeanImgBin.m).

**Purpose / source contract:**

> READSKIPBIN Reads x amount of data, skips y amount from a .bin file
> 
> Inputs:
>   filename - The name of the .bin file to read
>   x - The number of elements to read in each step
>   y - The number of elements to skip after each read
>   dataType - The data type of the elements to read (e.g., 'int16', 'double')
> 
> Output:
>   data - A vector containing the read data

**Inputs → outputs (MATLAB signature):**

```matlab
function data = fn_getMeanImgBin(filename, x, y, dataType)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L14: `fileID = fopen(filename, 'rb');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_getMeanImgBin`**, L1: `function data = fn_getMeanImgBin(filename, x, y, dataType)` — READSKIPBIN Reads x amount of data, skips y amount from a .bin file Inputs:   filename - The name of the .bin file to read
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getSizeOfDataType`**, L43: `function size = getSizeOfDataType(dataType)` — GETSIZEOFDATATYPE Returns the size of the data type in bytes
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/readParseData/fn_parseROI_2chan.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_parseROI_2chan.m](readParseData/fn_parseROI_2chan.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_parseROI_2chan(mousePath,roiOrder,roiSize)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L67
meanImg = nanmean(meanImg,3);
```

**File / serialization boundaries:**

- L68: `save(saveImgname,'meanImg');`
- L75: `h5write(saveFilename,'/data',tempStack,[1 1 1],[temph5Size size(tempStack,3)]);`
- L77: `h5write(saveFilename,'/data',tempStack,[1 1 totalFrame+1],[temph5Size size(tempStack,3)]);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_parseROI_2chan`**, L1: `function fn_parseROI_2chan(mousePath,roiOrder,roiSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseFrame`**, L27: `function frameParse = parseFrame(frameIdx,frameBin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`saveh5`**, L38: `function saveh5(mousePath,tiffPath,filename,roiOrder,roiSize)`
  - Operations: L67 `meanImg = nanmean(meanImg,3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/readParseData/fn_parseROI_catArea.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_parseROI_catArea.m](readParseData/fn_parseROI_catArea.m).

**Purpose / source contract:**

> fn_parseROI_catArea(mousePath,roiName,roiSize)
> fn_parseROI_catArea(mousePath,'AC',[676 676])

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_parseROI_catArea(mousePath,roiName,roiSize)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L31
stripeSize = floor((size(stack,1) - sum(roiSize)) / (length(roiSize)-1));
% L59
meanImg = nanmean(meanImg,3);
```

**File / serialization boundaries:**

- L60: `save(saveImgname,'meanImg');`
- L64: `h5write(saveFilename,'/data',tempStack,[1 1 1],[temph5Size size(tempStack,3)]);`
- L66: `h5write(saveFilename,'/data',tempStack,[1 1 totalFrame+1],[temph5Size size(tempStack,3)]);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_parseROI_catArea`**, L1: `function fn_parseROI_catArea(mousePath,roiName,roiSize)` — fn_parseROI_catArea(mousePath,roiName,roiSize) fn_parseROI_catArea(mousePath,'AC',[676 676])
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_saveh5`**, L23: `function fn_saveh5(mousePath,tiffPath,filename,roiOrder,roiSize)`
  - Operations: L31 `stripeSize = floor((size(stack,1) - sum(roiSize)) / (length(roiSize)-1));`; L59 `meanImg = nanmean(meanImg,3);`

- **`parseFrame`**, L74: `function frameParse = parseFrame(frameIdx,frameBin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/readParseData/fn_parseROI_meanImg.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_parseROI_meanImg.m](readParseData/fn_parseROI_meanImg.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_parseROI_meanImg(mousePath,roiOrder,roiSize)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L54
meanImg = nanmean(meanImg,3);
```

**File / serialization boundaries:**

- L55: `save(saveImgname,'meanImg');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_parseROI_meanImg`**, L1: `function fn_parseROI_meanImg(mousePath,roiOrder,roiSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseFrame`**, L26: `function frameParse = parseFrame(frameIdx,frameBin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`saveh5`**, L37: `function saveh5(mousePath,tiffPath,filename,roiOrder,roiSize)`
  - Operations: L54 `meanImg = nanmean(meanImg,3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/readParseData/fn_parseROI.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_parseROI.m](readParseData/fn_parseROI.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_parseROI(mousePath,roiOrder,roiSize)
```

**Direct named dependencies:** [preprocess/readParseData/fn_saveh5.m](readParseData/fn_saveh5.m) / [pythonPackageRockfish/registration/step0_convertH5/fn_saveh5.py](../pythonPackageRockfish/registration/step0_convertH5/fn_saveh5.py); [temp.m](../temp.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_parseROI`**, L1: `function fn_parseROI(mousePath,roiOrder,roiSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/readParseData/fn_readh5.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_readh5.m](readParseData/fn_readh5.m).

**Purpose / source contract:**

> Reads a specific chunk of frames from a large H5 dataset.
> 
> This function is designed to safely read subsets of data from very large
> HDF5 files without loading the entire file into memory, which prevents
> crashes due to insufficient RAM.
> 
> INPUTS:
>   filename      - (string) Full path to the HDF5 file.
>   datasetPath   - (string) The path to the dataset within the H5 file
>                   (e.g., '/data').
>   startFrame    - (scalar) The 1-based index of the first frame to read.
>   numFrames     - (scalar) The number of frames to read starting from
>                   startFrame. Use Inf to read all frames until the end.
> 
> OUTPUTS:
>   dataChunk     - The subset of the data read from the file. Its size
>                   will be [height, width, numFramesRead].
>   fileInfo      - (struct) The metadata for the dataset, as returned by

**Inputs → outputs (MATLAB signature):**

```matlab
function [dataChunk, fileInfo] = fn_readh5(filename, datasetPath, startFrame, numFrames)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `h5read`: h5py with explicit dimension mapping.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L81: `dataChunk = h5read(filename, datasetPath, start, count);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_readh5`**, L1: `function [dataChunk, fileInfo] = fn_readh5(filename, datasetPath, startFrame, numFrames)` — Reads a specific chunk of frames from a large H5 dataset. This function is designed to safely read subsets of data from very large HDF5 files without loading the entire file into memory, which prevents
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/readParseData/fn_saveh5.m`

**Role:** function. **Source:** [preprocess/readParseData/fn_saveh5.m](readParseData/fn_saveh5.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_saveh5(mousePath,tiffPath,filename,roiOrder,roiSize)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L10
stripeSize = floor((size(stack,1) - sum(roiSize)) / (length(roiSize)-1));
% L33
meanImg = nanmean(meanImg,3);
```

**File / serialization boundaries:**

- L34: `save(saveImgname,'meanImg');`
- L41: `h5write(saveFilename,'/data',tempStack,[1 1 1],[temph5Size size(tempStack,3)]);`
- L43: `h5write(saveFilename,'/data',tempStack,[1 1 totalFrame+1],[temph5Size size(tempStack,3)]);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_saveh5`**, L1: `function fn_saveh5(mousePath,tiffPath,filename,roiOrder,roiSize)`
  - Operations: L10 `stripeSize = floor((size(stack,1) - sum(roiSize)) / (length(roiSize)-1));`; L33 `meanImg = nanmean(meanImg,3);`

- **`parseFrame`**, L56: `function frameParse = parseFrame(frameIdx,frameBin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/roiTracking/alignStep1_evaluateOffset.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/alignStep1_evaluateOffset.m](roiTracking/alignStep1_evaluateOffset.m).

**Purpose / source contract:**

> Method 1 -- load data, using unaligned and suite2p images

**Execution sections (source order):**

1. L1: Method 1 -- load data, using unaligned and suite2p images
2. L11: Method 1 -- check the alignment of image of whole image
3. L29: Method 2 -- register the imaging sessions with the ref stack 
4. L52: Method 2 -- check offset map inference
5. L58: Method 2 -- comparison with method 1, load offset 
6. L70: Method 2 -- load the ROI 
7. L81: Method 2 -- use reconstruction to ge the reference image
8. L83: Method 2 -- MAIN SCRIPT HERE
9. L129: Method 2 -- use reconstruction to 
10. L148: visualize the result of roi porjection
11. L163: Method 2 -- 
12. L191: all functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [ziyiFunction/math/fn_findLongestAsymptote.m](../../ziyiFunction/math/fn_findLongestAsymptote.m); [preprocess/fn_saveTiff.m](fn_saveTiff.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `h5read`: h5py with explicit dimension mapping.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L19
offsetVar = var(offset,0,2); [~,bestAlign] = min(offsetVar);
% L67
offsetVar = var(offset,0,2); [~,bestAlign] = min(offsetVar);
% L130
offsetAvg = squeeze(nanmean(nanmean(matchedOffsetMap(:,:,:),1),2));
% L174
refStack(:,:,i) =  circshift(refStack(:,:,i),tempShift(2,:));
% L188
offsetAvg = squeeze(nanmean(nanmean(matchedOffsetMap(:,:,:),1),2));
% L202
if normalizeFlag && max(output(:))>1; output = output./prctile(output(:),99.8); end
% L212
output = double(reshape(output,ops.Lx,ops.Ly,[]));
% L213
output = permute(output, [2, 1, 3]); %output = output(:,:,1:2:end);
% L261
refStack = reshape(refStack,size(refStack,1),size(refStack,2),framePerPlane,[]);
% L266
meanStack(:,:,i) = imboxfilt(nanmean(tempStack,3),[3 3]);
```

**File / serialization boundaries:**

- L15: `results{i} = load([datapath filesep resultName{i}]);`
- L48: `save([savingPath filesep 'session_' int2str(i) '.mat'],'offsetMap','offsetImg','offsetX','offsetY');`
- L63: `results{i} = load([datapath filesep resultName{i}]);`
- L165: `save([savingPath filesep 'refStack.mat'],'refStack');`
- L177: `save([savingPath filesep 'refStack_aligned.mat'],'refStack')`
- L208: `load([suite2ppath filesep 'Fall.mat'],'ops','ops_matlab'); if ~exist('ops'); ops = ops_matlab; end`
- L210: `fileID = fopen([suite2ppath filesep 'data.bin'],'r'); % open binary file`
- L228: `save([datapath filesep 'sessionAlignment_raw_crop' int2str(overallCrop(j)) '.mat'],'unalignedImg','alignedImg_matched','corrMetric','offset')`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`loadMat`**, L192: `function output = loadMat(datapath,fieldStr,concatFlag, normalizeFlag)`
  - Operations: L202 `if normalizeFlag && max(output(:))>1; output = output./prctile(output(:),99.8); end`

- **`loadSuite2p`**, L206: `function output = loadSuite2p(suite2ppath)`
  - Operations: L212 `output = double(reshape(output,ops.Lx,ops.Ly,[]));`; L213 `output = permute(output, [2, 1, 3]); %output = output(:,:,1:2:end);`

- **`saveAlignment`**, L218: `function saveAlignment(datapath, refpath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`align`**, L233: `function [offset,alignedImg_matched,corrMetric] = align(testImg,refStack,overallCrop)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadRef`**, L255: `function [meanStack_enhanced,meanStack] = loadRef(refname)`
  - Operations: L261 `refStack = reshape(refStack,size(refStack,1),size(refStack,2),framePerPlane,[]);`; L266 `meanStack(:,:,i) = imboxfilt(nanmean(tempStack,3),[3 3]);`

- **`registerImageWithBlocks`**, L273: `function [offset,alignedImg,corrMetric] = registerImageWithBlocks(fixedImage, movingImage,overallCrop)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`registerImageWithBlocksMap`**, L278: `function [offsetMap,offsetImg,offsetX,offsetY] = registerImageWithBlocksMap(refStack, testImg, Pix, excludeEdge)` — Registers a moving image to a fixed image using block-wise offsets. Inputs:   refStack - Fixed reference image stack (imgHeight x imgWidth x nImg)   testImg - Moving image to align (imgHeight x imgWidth)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nanEdge`**, L382: `function mat = nanEdge(mat)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_align`**, L392: `function [offset,alignedImg, corrMetric, outShift ]= fn_align(fixedBlock,movingBlock)`
  - Operations: L403 `a = reshape(tempAligned,size(tempAligned,1)*size(tempAligned,2),[]);`; L404 `d = corr(a); corrMetric(i) = d(end,1);`; L407 `[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrMetric,'movmean',3),0.006);`

- **`projectROI`**, L419: `function [matchedRoi] = projectROI(roi, offsetRange, suite2pImg, offsetMap,refStack, Pix, excludeEdge)`
  - Operations: L441 `patchOffset = (squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2)));`

- **`convertROIcoord`**, L475: `function [roisMask,roisCoord,roisCentroid] = convertROIcoord(roi,alignedImg)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`plotProjectedROI`**, L488: `function plotProjectedROI(img, roi)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`reconstructImageSave`**, L498: `function reconstructImageSave(stackROI)`
  - Operations: L519 `meanImg = nanmean(tempMeanImg(:,:,refStackMeanIdx),3);`

- **`reconstructImage`**, L527: `function [offsetImg] = reconstructImage(suite2pImg, tempRefImg, offsetMap, refPosition, Pix,excludeEdge)`
  - Operations: L550 `patchOffset = squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2));`; L557 `alignedPatch = nanmean(tempPatch,3);`; L569 `patchOffset = squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/check_extractTC.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/check_extractTC.m](roiTracking/check_extractTC.m).

**Purpose / source contract:**

> read bin file

**Execution sections (source order):**

1. L1: read bin file
2. L31: function

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/roiTracking/fn_readBinSuite2p.m](roiTracking/fn_readBinSuite2p.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L25
selTrace = reshape(selTrace,40,17,10,[]);
% L26
meanTrace = zscore(squeeze(nanmean(nanmean(selTrace,2),3)),0,1);
% L27
figure; subplot(1,2,1);imagesc(smoothdata(meanTrace',2,'movmean',3))
% L29
subplot(1,2,2);plot(nanmean(meanTrace,2)); xline(8);
% L36
TC = squeeze(sum(sum(temp,1),2)) ./ sum(mask(:));
% L68
mask = poly2mask(y, x, imgSize(1), imgSize(2));
```

**File / serialization boundaries:**

- L7: `load([binPath filesep 'stackROI_final_tracked.mat']);`
- L9: `load('G:\rockfish\ziyi\zz153_PPC\imagingSession\zz153_20240509_PT1_parsed\suite2p\plane0\data_F.mat')`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`getTC`**, L32: `function TC = getTC(img,mask)`
  - Operations: L36 `TC = squeeze(sum(sum(temp,1),2)) ./ sum(mask(:));`

- **`createMaskFromROI`**, L40: `function mask = createMaskFromROI(roiCoords, imgSize)` — createMaskFromROI - Converts ROI coordinates to a binary mask. Inputs:   roiCoords - An N×2 array of [x, y] coordinates outlining the ROI.
  - Operations: L68 `mask = poly2mask(y, x, imgSize(1), imgSize(2));`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/example/example_suite2pElastixAlignment.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/example/example_suite2pElastixAlignment.m](roiTracking/example/example_suite2pElastixAlignment.m).

**Purpose / source contract:**

> do it for zz153
> do it for zz153

**Execution sections (source order):**

1. L3: do it for zz153
2. L7: do it for zz153

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/roiTracking/main/step1_createOps.m](roiTracking/main/step1_createOps.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/fn_plotSingleNeuron.m`

**Role:** function. **Source:** [preprocess/roiTracking/fn_plotSingleNeuron.m](roiTracking/fn_plotSingleNeuron.m).

**Purpose / source contract:**

> FN_PLOTSINGLENEURON Show well-tracked neurons across a range of sessions.
>   FN_PLOTSINGLENEURON(ANIMALNAME) reads the animal parameter file, loads
>   stackROI_final_tracked.mat and alignedOps.mat, and plots the best three
>   tracked neurons across 15 sessions sampled over the depth-offset range.
> 
>   ANIMALNAME can be an experiment ID such as 'zz153_PPC'. A mouse name
>   such as 'zz153' is also accepted when only one matching parameter file
>   exists. If it has multiple areas, supply the complete experiment ID.
> 
>   FN_PLOTSINGLENEURON(ANIMALNAME,NCELLS,NSESSIONS) changes the defaults.
> 
>   Name-value options:
>     'MaxAbsOffset' - largest reasonable absolute depth offset (default 10)
>     'CropRadius'   - half-width of each image crop in pixels (default 20)
>     'LineWidth'    - ROI-outline width (default 1.5)
> 
>   SELECTION contains parameter/data paths, selected cell/session indices,
>   session offsets, tracking scores, ROI areas, and brightness scores used

**Inputs → outputs (MATLAB signature):**

```matlab
function [fig,selection] = fn_plotSingleNeuron(animalName,nCells,nSessions,varargin)
```

**Direct named dependencies:** [helper_function/multitaskColors.m](../helper_function/multitaskColors.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L30
addParameter(p,'MaxAbsOffset',10,@(x) isnumeric(x) && isscalar(x) && x>0);
% L31
addParameter(p,'CropRadius',20,@(x) isnumeric(x) && isscalar(x) && x>=5);
% L32
addParameter(p,'LineWidth',1.5,@(x) isnumeric(x) && isscalar(x) && x>0);
```

**Analysis / mathematics:**

- Variance/SD: MATLAB normalization flag 0 uses N−1, flag 1 uses N. Match the specified dimension and NaN policy.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L84
trackingScore = mean(present(sessionIdx,:) & validRoi(sessionIdx,:),1);
% L85
allSessionScore = mean(present & validRoi,1);
% L211
centroids(neuron,:) = mean(coord(:,1:2),1);
% L248
row = mean(coord(:,1));
% L249
column = mean(coord(:,2));
% L271
roiMask = poly2mask(localCoord(:,2),localCoord(:,1), ...
% L284
score = mean(inside,'omitnan');
% L287
backgroundSpread = std(background,0,'omitnan');
% L288
score = (mean(inside,'omitnan')-median(background,'omitnan')) / ...
```

**File / serialization boundaries:**

- L42: `tracked = load(trackingFile);`
- L43: `aligned = load(alignedFile,'alignedOps');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_plotSingleNeuron`**, L1: `function [fig,selection] = fn_plotSingleNeuron(animalName,nCells,nSessions,varargin)` — FN_PLOTSINGLENEURON Show well-tracked neurons across a range of sessions.   FN_PLOTSINGLENEURON(ANIMALNAME) reads the animal parameter file, loads   stackROI_final_tracked.mat and alignedOps.mat, and plots the best three   tracked neurons across 15 sessions sampled over the depth-offset range.
  - Operations: L84 `trackingScore = mean(present(sessionIdx,:) & validRoi(sessionIdx,:),1);`; L85 `allSessionScore = mean(present & validRoi,1);`

- **`loadAnimalParameters`**, L143: `function [myOps,paramFile] = loadAnimalParameters(animalName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`resolveFile`**, L173: `function filePath = resolveFile(myOps,fieldName,defaultName)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getSessionOffset`**, L195: `function sessionOffset = getSessionOffset(tracked,roiFinal,nSessions)`
  - Operations: L211 `centroids(neuron,:) = mean(coord(:,1:2),1);`

- **`selectSessions`**, L223: `function sessionIdx = selectSessions(offset,nRequested,maxAbsOffset)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`showRoiCrop`**, L239: `function showRoiCrop(ax,img,coord,radius,isPresent,lineWidth)`
  - Operations: L248 `row = mean(coord(:,1));`; L249 `column = mean(coord(:,2));`

- **`measureRoiBrightness`**, L262: `function score = measureRoiBrightness(img,coord)` — Contrast of the ROI interior relative to a local annular background.
  - Operations: L271 `roiMask = poly2mask(localCoord(:,2),localCoord(:,1), ...`; L284 `score = mean(inside,'omitnan');`; L287 `backgroundSpread = std(background,0,'omitnan');`

- **`robustUnitScale`**, L292: `function scaled = robustUnitScale(values)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/fn_readBinSuite2p.m`

**Role:** function. **Source:** [preprocess/roiTracking/fn_readBinSuite2p.m](roiTracking/fn_readBinSuite2p.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function A = fn_readBinSuite2p(binPath,filename,to_read,dimensionReverseFlag)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L13
A = double(reshape(A,ops.Ly,ops.Lx,[]));
% L15
A = double(reshape(A,ops.Lx,ops.Ly,[]));
```

**File / serialization boundaries:**

- L3: `load([binPath filesep 'Fall.mat'],'ops');`
- L5: `fileID = fopen([binPath filesep filename],'rb'); % open binary file`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_readBinSuite2p`**, L1: `function A = fn_readBinSuite2p(binPath,filename,to_read,dimensionReverseFlag)`
  - Operations: L13 `A = double(reshape(A,ops.Ly,ops.Lx,[]));`; L15 `A = double(reshape(A,ops.Lx,ops.Ly,[]));`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/helper/fn_gaussianCorr.m`

**Role:** function. **Source:** [preprocess/roiTracking/helper/fn_gaussianCorr.m](roiTracking/helper/fn_gaussianCorr.m).

**Purpose / source contract:**

> weighted_corr2 computes the 2D Pearson correlation coefficient weighted
> by a 2D Gaussian kernel centered on the image.
> 
> Inputs:
>   imgA - First 2D matrix (image).
>   imgB - Second 2D matrix (image), must be the same size as imgA.
>   sigma_factor - (Optional) Controls the width of the Gaussian.
>                  Sigma is calculated as min(rows, cols) * sigma_factor.
>                  Default: 0.25 (so the Gaussian is 1/4 of the min dim).
> 
> Outputs:
>   corr_val - The weighted 2D Pearson correlation coefficient.
>   G        - The 2D Gaussian kernel used for weighting.

**Inputs → outputs (MATLAB signature):**

```matlab
function [corr_val, G] = fn_gaussianCorr(imgA, imgB, sigma_factor)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L40
G = exp(-(((X - centerX).^2) + ((Y - centerY).^2)) / (2 * sigma^2));
% L43
G = G / sum(G(:));
% L52
meanA_w = sum(G(:) .* A(:)) / sum(G(:));
% L53
meanB_w = sum(G(:) .* B(:)) / sum(G(:));
% L60
cov_w = sum(G(:) .* A_centered(:) .* B_centered(:));
% L63
stdA_w = sqrt(sum(G(:) .* A_centered(:).^2));
% L64
stdB_w = sqrt(sum(G(:) .* B_centered(:).^2));
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_gaussianCorr`**, L1: `function [corr_val, G] = fn_gaussianCorr(imgA, imgB, sigma_factor)` — weighted_corr2 computes the 2D Pearson correlation coefficient weighted by a 2D Gaussian kernel centered on the image. Inputs:
  - Operations: L40 `G = exp(-(((X - centerX).^2) + ((Y - centerY).^2)) / (2 * sigma^2));`; L43 `G = G / sum(G(:));`; L52 `meanA_w = sum(G(:) .* A(:)) / sum(G(:));`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/helper/fn_readNPY.m`

**Role:** function. **Source:** [preprocess/roiTracking/helper/fn_readNPY.m](roiTracking/helper/fn_readNPY.m).

**Purpose / source contract:**

> READ_NPY_DICT Reads a .npy file containing a Python dictionary into a MATLAB struct.
> 
>   matStruct = READ_NPY_DICT(npyFilePath)
> 
>   This is a self-contained function that does NOT require Python.
>   It includes the necessary helper functions to parse .npy files,
>   including those with 'object' types (e.g., Python dictionaries),
>   which are loaded as MATLAB structs.
> 
>   This code is based on the npy-matlab fork by landogm, which
>   includes support for object types.
> 
>   Inputs:
>       npyFilePath - A string (or char array) providing the full path
>                     to the .npy file.
> 
>   Outputs:
>       matStruct   - A native MATLAB struct, converted from

**Inputs → outputs (MATLAB signature):**

```matlab
function matStruct = read_npy_dict(npyFilePath)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L150
data = reshape(data, shape);
% L153
data = reshape(data, shape(end:-1:1));
% L154
data = permute(data, length(shape):-1:1);
```

**File / serialization boundaries:**

- L92: `fid = fopen(filename, 'r', 'l');`
- L94: `fid = fopen(filename, 'r', 'b');`
- L168: `fid = fopen(fid_or_filename, 'r');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`read_npy_dict`**, L1: `function matStruct = read_npy_dict(npyFilePath)` — READ_NPY_DICT Reads a .npy file containing a Python dictionary into a MATLAB struct.   matStruct = READ_NPY_DICT(npyFilePath)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readNPY`**, L84: `function data = readNPY(filename)` — Function to read NPY files into matlab. (Local function) Based on code from: https://github.com/landogm/npy-matlab
  - Operations: L150 `data = reshape(data, shape);`; L153 `data = reshape(data, shape(end:-1:1));`; L154 `data = permute(data, length(shape):-1:1);`

- **`readNPYheader`**, L162: `function [shape, dataType, fortranOrder, littleEndian, totalHeaderLength] = readNPYheader(fid_or_filename)` — Function to read NPY file headers. (Local function) Based on code from: https://github.com/landogm/npy-matlab
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readObjectArray`**, L279: `function data = readObjectArray(fid, shape)` — Reads an array of Python objects (pickled) (Local function) Based on code from: https://github.com/landogm/npy-matlab
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readObject`**, L304: `function obj = readObject(fid)` — Reads a single pickled object (Local function) This is a *simplified* pickle parser for numpy.save() Based on code from: https://github.com/landogm/npy-matlab
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readasciiline`**, L396: `function line = readasciiline(fid)` — Reads a line of ASCII text ending in \n (Local function) Based on code from: https://github.com/landogm/npy-matlab
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/helper/fn_registerImg2Stack.m`

**Role:** function. **Source:** [preprocess/roiTracking/helper/fn_registerImg2Stack.m](roiTracking/helper/fn_registerImg2Stack.m).

**Purpose / source contract:**

> Registers a moving image to a fixed image using block-wise offsets.
> Inputs:
>   refStack - Fixed reference image stack (imgHeight x imgWidth x nImg)
>   testImg - Moving image to align (imgHeight x imgWidth)
>   Pix - Block size (assumes square blocks, Pix x Pix)
>   excludeEdge - Number of pixels to exclude from edges
> Output:
>   offsetMap - Smoothed offset map for the whole image, with edges padded with NaN

**Inputs → outputs (MATLAB signature):**

```matlab
function [offsetMap,offsetImg,offsetX,offsetY] = fn_registerImg2Stack(refStack, testImg, Pix, excludeEdge)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [ziyiFunction/math/fn_findLongestAsymptote.m](../../ziyiFunction/math/fn_findLongestAsymptote.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L124
a = reshape(tempAligned,size(tempAligned,1)*size(tempAligned,2),[]);
% L125
d = corr(a); corrMetric(i) = d(end,1);
% L128
[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrMetric,'movmean',3),0.006);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_registerImg2Stack`**, L1: `function [offsetMap,offsetImg,offsetX,offsetY] = fn_registerImg2Stack(refStack, testImg, Pix, excludeEdge)` — Registers a moving image to a fixed image using block-wise offsets. Inputs:   refStack - Fixed reference image stack (imgHeight x imgWidth x nImg)   testImg - Moving image to align (imgHeight x imgWidth)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nanEdge`**, L105: `function mat = nanEdge(mat)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fn_align`**, L113: `function [offset,alignedImg, corrMetric, outShift ]= fn_align(fixedBlock,movingBlock)`
  - Operations: L124 `a = reshape(tempAligned,size(tempAligned,1)*size(tempAligned,2),[]);`; L125 `d = corr(a); corrMetric(i) = d(end,1);`; L128 `[tempIdx, tempVal] = fn_findLongestAsymptote(smoothdata(corrMetric,'movmean',3),0.006);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/helper/fn_splitSuite2pSessionImg.m`

**Role:** function. **Source:** [preprocess/roiTracking/helper/fn_splitSuite2pSessionImg.m](roiTracking/helper/fn_splitSuite2pSessionImg.m).

**Purpose / source contract:**

> Process Suite2p binary files in subfolders of `parentFolder` under `suite2p/plane0/`.
> Calculate mean images for each session and save them as .mat files in `saveFolder`.
> 
> Args:
>   parentFolder - Path to the folder containing subfolders with Suite2p data.
>   saveFolder - Path to the folder where .mat files will be saved.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_splitSuite2pSessionImg(parentFolder, saveFolder)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L69
data = reshape(data, Lx, Ly, nFramesToRead);
% L72
meanImg = nanmean(data, 3);
```

**File / serialization boundaries:**

- L41: `ops = load(opsFile,'ops');`
- L56: `fid = fopen(binFilePath, 'r');`
- L77: `save(saveFilePath, 'meanImg', 'sessionName');`
- L88: `data = py.numpy.load(filename).tolist();  % Requires Python with NumPy installed`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_splitSuite2pSessionImg`**, L1: `function fn_splitSuite2pSessionImg(parentFolder, saveFolder)` — Process Suite2p binary files in subfolders of `parentFolder` under `suite2p/plane0/`. Calculate mean images for each session and save them as .mat files in `saveFolder`. Args:
  - Operations: L69 `data = reshape(data, Lx, Ly, nFramesToRead);`; L72 `meanImg = nanmean(data, 3);`

- **`readNPY`**, L86: `function data = readNPY(filename)` — Reads .npy files (from Python) into MATLAB
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/helper/fn_tempCheckBaselineSize.m`

**Role:** function. **Source:** [preprocess/roiTracking/helper/fn_tempCheckBaselineSize.m](roiTracking/helper/fn_tempCheckBaselineSize.m).

**Purpose / source contract:**

> get_baseline_tif_sizes Loops through subfolders to find TIFFs and get their FILE SIZE.
> 
>   [fileSizesGB, folderNames, fileNames] = get_baseline_tif_sizes(mainFolder)
> 
>   This function iterates through all subfolders in 'mainFolder'. In each
>   subfolder, it searches for the first .tif or .tiff file that
>   ends with '_baseline_00001'.
> 
>   It then uses 'dir' to efficiently get the file size in bytes
>   (without loading the file) and converts it to Gigabytes (GB).
> 
>   Input:
>       mainFolder - The full path to the directory containing session subfolders.
> 
>   Output:
>       fileSizesGB - A numeric array of file sizes in Gigabytes.
>       folderNames - A cell array of the corresponding subfolder names.
>       fileNames   - A cell array of the corresponding .tif file names found.

**Inputs → outputs (MATLAB signature):**

```matlab
function [fileSizesGB, folderNames, fileNames] = fn_tempCheckBaselineSize(mainFolder)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_tempCheckBaselineSize`**, L1: `function [fileSizesGB, folderNames, fileNames] = fn_tempCheckBaselineSize(mainFolder)` — get_baseline_tif_sizes Loops through subfolders to find TIFFs and get their FILE SIZE.   [fileSizesGB, folderNames, fileNames] = get_baseline_tif_sizes(mainFolder)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/main/checkDeconvolution.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/main/checkDeconvolution.m](roiTracking/main/checkDeconvolution.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L5: `load([datapath '\suite2p\plane0\data_dff.mat'])`
- L6: `load([datapath '\suite2p\plane0\data_C.mat'])`
- L7: `load([datapath '\suite2p\plane0\data_spkOps.mat'])`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/main/checkStep2.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/main/checkStep2.m](roiTracking/main/checkStep2.m).

**Purpose / source contract:**

> check elastix

**Execution sections (source order):**

1. L1: check elastix
2. L9: check cross session suite2p

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/roiTracking/fn_readBinSuite2p.m](roiTracking/fn_readBinSuite2p.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L5
B = nanmean(A,3);
% L12
B = nanmean(A,3);
```

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/roiTracking/main/checkStep4ReconstructAlignment.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/checkStep4ReconstructAlignment.m](roiTracking/main/checkStep4ReconstructAlignment.m).

**Purpose / source contract:**

> Check whether the reconstructed ROI reference image is aligned to Suite2p.
> Positive shift values are the row/column shift applied to the reconstructed
> reference image to align it to the Suite2p reference session image.

**Inputs → outputs (MATLAB signature):**

```matlab
function checkStep4ReconstructAlignment(datapath,Pix,stepSize)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L74
tempCorr = corr([fixedBlock(:), movingAlignedBlock(:)],'rows','complete');
% L81
centerRow(r,c) = mean(rowIdx);
% L82
centerCol(r,c) = mean(colIdx);
```

**File / serialization boundaries:**

- L9: `load([datapath filesep 'ops.mat'],'ops');`
- L10: `load([datapath filesep 'alignedOps.mat'],'alignedOps');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`checkStep4ReconstructAlignment`**, L1: `function checkStep4ReconstructAlignment(datapath,Pix,stepSize)` — Check whether the reconstructed ROI reference image is aligned to Suite2p. Positive shift values are the row/column shift applied to the reconstructed reference image to align it to the Suite2p reference session image.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`localShiftMap`**, L51: `function [shiftRow,shiftCol,corrMap,centerRow,centerCol] = localShiftMap(fixedImg,movingImg,Pix,stepSize)`
  - Operations: L74 `tempCorr = corr([fixedBlock(:), movingAlignedBlock(:)],'rows','complete');`; L81 `centerRow(r,c) = mean(rowIdx);`; L82 `centerCol(r,c) = mean(colIdx);`

- **`getBlockStarts`**, L87: `function starts = getBlockStarts(validStart,validEnd,blockSize,blockStep)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/main/checkStep6.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/checkStep6.m](roiTracking/main/checkStep6.m).

**Purpose / source contract:**

> PLOTSESSIONROIS Plots all ROIs for a given set of sessions on top of their aligned Suite2p images.
> 
> Inputs:
>   rootPath        - String path to the animal directory (e.g., 'G:\rockfish\ziyi\zz170_AC1')
>   sessionsToPlot  - Array of session indices to plot (e.g., [1, 10, 20, 30])

**Inputs → outputs (MATLAB signature):**

```matlab
function checkStep6(rootPath, sessionsToPlot)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L22: `load(opsPath, 'ops');`
- L23: `load(alignedOpsPath, 'alignedOps');`
- L24: `load(trackedRoiPath, 'roiFinal', 'ishereFinal');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`checkStep6`**, L1: `function checkStep6(rootPath, sessionsToPlot)` — PLOTSESSIONROIS Plots all ROIs for a given set of sessions on top of their aligned Suite2p images. Inputs:   rootPath        - String path to the animal directory (e.g., 'G:\rockfish\ziyi\zz170_AC1')
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/main/createImagingSessionDeconv.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/createImagingSessionDeconv.m](roiTracking/main/createImagingSessionDeconv.m).

**Purpose / source contract:**

> CREATEIMAGINGSESSIONDECONV Copy only extracted fluorescence files by session.
>   createImagingSessionDeconv('B:\zz153_AC') creates:
>     imagingSessionDeconv/<session>/suite2p/plane0/data_F.mat
>   from the matching path under imagingSession. Existing destination files
>   are skipped. Pass true as the second argument to overwrite them.
>   Source files and unrelated destination files are never removed.

**Inputs → outputs (MATLAB signature):**

```matlab
function outputDir = createImagingSessionDeconv(baseDir, overwrite)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`createImagingSessionDeconv`**, L1: `function outputDir = createImagingSessionDeconv(baseDir, overwrite)` — CREATEIMAGINGSESSIONDECONV Copy only extracted fluorescence files by session.   createImagingSessionDeconv('B:\zz153_AC') creates:     imagingSessionDeconv/<session>/suite2p/plane0/data_F.mat   from the matching path under imagingSession. Existing destination files
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`ensureFolder`**, L59: `function ensureFolder(folder)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/main/distibuteCoord.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/main/distibuteCoord.m](roiTracking/main/distibuteCoord.m).

**Purpose:** Workspace-driven execution/configuration; ordered sections and active operations are listed below.

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L2: `load([datapath '\elastix\alignedElastix\suite2p\plane0\Fall.mat'])`
- L24: `save([subfolderPath filesep 'crossSessionSuite2p.mat'],'yoff1','xoff1','yoff','xoff');`

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/main/labelLowSNR.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/main/labelLowSNR.m](roiTracking/main/labelLowSNR.m).

**Purpose / source contract:**

> labelLowSNR
> Manually label low-SNR regions in a 3-D mean image stack.
> 
> Expected input:
>   meanImg: Y x X x nSession matrix already loaded in the workspace.
> 
> Output:
>   lowSNRFlag: Y x X x nSession logical matrix.
>       1 means low SNR / bad region.
> 
> Edit the section below, then run this script.

**Execution sections (source order):**

1. L1: labelLowSNR
2. L13: User settings
3. L32: Load mean image stack if needed
4. L64: Draw one or more low-SNR masks for each session group
5. L123: Save result
6. L127: Local helper

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L131
displayImg = nanmean(meanImg(:,:,sessionIdx),3);
```

**File / serialization boundaries:**

- L38: `loadedData = load(meanImgFile,meanImgVarName);`
- L124: `save(saveFile,'lowSNRFlag','sessionGroups','displayMode','meanImgVarName','-v7.3');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`getDisplayImage`**, L128: `function displayImg = getDisplayImage(meanImg,sessionIdx,displayMode)`
  - Operations: L131 `displayImg = nanmean(meanImg(:,:,sessionIdx),3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/main/step1_createOps.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step1_createOps.m](roiTracking/main/step1_createOps.m).

**Purpose / source contract:**

> Use 'skipInitialTransform', true to keep mean images unshifted and save
> initial_transform_coord as zeros.

**Inputs → outputs (MATLAB signature):**

```matlab
function ops = step1_createOps(datapath,refIdx, refImg, varargin)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirfun.m](../../ziyiFunction/directory/fn_dirfun.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/fn_saveMP4.m](fn_saveMP4.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L20
ops.datapath = datapath;
% L23
ops.imagingPath = [datapath filesep 'imagingSession'];
% L26
ops.roiTrackingPath = [datapath filesep 'roiTracking'];
% L29
ops.elastixPath = [ops.datapath filesep 'elastix'];
% L50
ops.meanImgEnhanced = round(meanImgEnhanced*5000);
% L51
ops.skipInitialTransform = skipInitialTransform;
% L53
ops.imagingFilename = cellfun(@(x)(x{2}),output,'UniformOutput',false);
% L59
ops.refIdx = refIdx;
```

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L54
tempCorr = reshape(meanImgEnhanced,size(meanImgEnhanced,1)*size(meanImgEnhanced,2),[]);
% L55
tempCorr = corr(tempCorr);
% L56
[~,tempIdx] = max(sum(tempCorr,1));
```

**File / serialization boundaries:**

- L63: `save([ops.datapath filesep '\ops.mat'],'ops','initial_transform_coord');`
- L66: `save([ops.elastixPath filesep 'rawElastix'  filesep ops.mouseArea '_session' num2str(i,'%02d') '.mat'],'meanImg');`
- L68: `save([ops.elastixPath filesep '\refImg.mat'],'ref');`
- L74: `suite2pOps = load(suite2ppath,'ops');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step1_createOps`**, L2: `function ops = step1_createOps(datapath,refIdx, refImg, varargin)` — Use 'skipInitialTransform', true to keep mean images unshifted and save initial_transform_coord as zeros.
  - Operations: L54 `tempCorr = reshape(meanImgEnhanced,size(meanImgEnhanced,1)*size(meanImgEnhanced,2),[]);`; L55 `tempCorr = corr(tempCorr);`; L56 `[~,tempIdx] = max(sum(tempCorr,1));`

- **`saveSuite2pMeanImg`**, L71: `function [meanImgEnhanced,filepath] = saveSuite2pMeanImg(suite2ppath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`checkMeanImgEnhancedSize`**, L79: `function checkMeanImgEnhancedSize(output)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`isNameValueStart`**, L117: `function tf = isNameValueStart(value)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`parseSkipInitialTransform`**, L122: `function skipInitialTransform = parseSkipInitialTransform(varargin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/main/step2_checkElastixSuite2pAlign.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step2_checkElastixSuite2pAlign.m](roiTracking/main/step2_checkElastixSuite2pAlign.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function [alignedOps] = step2_checkElastixSuite2pAlign(datapath,suite2pDoubleFlag)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L14
output = double(reshape(output,alignedOps.ops.Lx,alignedOps.ops.Ly,[]));
% L15
output = permute(output, [2, 1, 3]); %output = output(:,:,1:2:end);
% L74
output = double(reshape(output,ops.Lx,ops.Ly,[]));
% L75
output = permute(output, [2, 1, 3]); %output = output(:,:,1:2:end);
```

**File / serialization boundaries:**

- L4: `load([datapath filesep 'ops.mat'],'ops');`
- L8: `temp = load([meanImgAlignedPath filesep 'suite2p/plane0/Fall.mat'],'ops');`
- L12: `fileID = fopen([alignedOps.suite2ppath filesep 'data.bin'],'r'); % open binary file`
- L38: `save([datapath filesep 'alignedOps.mat' ],'alignedOps');`
- L59: `save([subfolderPath filesep 'crossSessionSuite2p.mat'],'yoff1','xoff1','yoff','xoff');`
- L70: `load([suite2ppath filesep 'Fall.mat'],'ops','ops_matlab'); if ~exist('ops'); ops = ops_matlab; end`
- L72: `fileID = fopen([suite2ppath filesep 'data.bin'],'r'); % open binary file`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step2_checkElastixSuite2pAlign`**, L1: `function [alignedOps] = step2_checkElastixSuite2pAlign(datapath,suite2pDoubleFlag)`
  - Operations: L14 `output = double(reshape(output,alignedOps.ops.Lx,alignedOps.ops.Ly,[]));`; L15 `output = permute(output, [2, 1, 3]); %output = output(:,:,1:2:end);`

- **`loadSuite2p`**, L68: `function output = loadSuite2p(suite2ppath)`
  - Operations: L74 `output = double(reshape(output,ops.Lx,ops.Ly,[]));`; L75 `output = permute(output, [2, 1, 3]); %output = output(:,:,1:2:end);`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/main/step3_alignRefStack.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step3_alignRefStack.m](roiTracking/main/step3_alignRefStack.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function step3_alignRefStack(datapath)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `h5read`: h5py with explicit dimension mapping.

**Configuration statements (source values, not Python defaults):**

```matlab
% L9
ops.refStackPath = [refpath filesep refName];
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L31
refStack = reshape(refStack,size(refStack,1),size(refStack,2),framePerPlane,[]);
% L36
meanStack(:,:,i) = imboxfilt(nanmean(tempStack,3),[3 3]);
```

**File / serialization boundaries:**

- L3: `load([datapath filesep 'ops.mat'],'ops');`
- L4: `load([datapath filesep 'alignedOps.mat' ],'alignedOps');`
- L18: `save([refpath filesep 'refStack.mat'],'refStack','tempShift');`
- L26: `refStack = double(h5read(refname, '/data', [1 1 1], [Inf Inf Inf]));`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step3_alignRefStack`**, L1: `function step3_alignRefStack(datapath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadRef`**, L23: `function [meanStack_enhanced,meanStack] = loadRef(refname)`
  - Operations: L31 `refStack = reshape(refStack,size(refStack,1),size(refStack,2),framePerPlane,[]);`; L36 `meanStack(:,:,i) = imboxfilt(nanmean(tempStack,3),[3 3]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/main/step3_checkOffsetMap.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step3_checkOffsetMap.m](roiTracking/main/step3_checkOffsetMap.m).

**Purpose / source contract:**

> RENAME_SESSIONS_TO_PADDED Finds all session_X.mat files in true numerical
> order and renames them to a zero-padded lexicographical format (e.g., session_001.mat).
> 
> Input:
>   folderPath - (Optional) Path to the directory containing the .mat files.

**Inputs → outputs (MATLAB signature):**

```matlab
function step3_checkOffsetMap(folderPath)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step3_checkOffsetMap`**, L1: `function step3_checkOffsetMap(folderPath)` — RENAME_SESSIONS_TO_PADDED Finds all session_X.mat files in true numerical order and renames them to a zero-padded lexicographical format (e.g., session_001.mat). Input:
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/main/step3_registerOffset.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step3_registerOffset.m](roiTracking/main/step3_registerOffset.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function step3_registerOffset(datapath)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/roiTracking/helper/fn_registerImg2Stack.m](roiTracking/helper/fn_registerImg2Stack.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L7
ops.refStackPath  = [ops.roiTrackingPath filesep 'refStack' ];
```

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**File / serialization boundaries:**

- L3: `load([datapath filesep 'ops.mat'],'ops','initial_transform_coord');`
- L4: `load([datapath filesep 'alignedOps.mat' ],'alignedOps');`
- L25: `save([savingPath filesep 'session_' num2str(i,'%03d') '.mat'],'offsetMap','offsetImg','offsetX','offsetY');`
- L27: `save([datapath filesep 'ops.mat'],'ops','initial_transform_coord');`
- L32: `load([refPath filesep 'refStackAligned.mat'],'refStackAligned');`
- L33: `load([refPath filesep 'refStack.mat'],'refStack');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step3_registerOffset`**, L1: `function step3_registerOffset(datapath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadRef`**, L31: `function [refStackAligned,refStack] = loadRef(refPath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/roiTracking/main/step4_saveMeanImg4ROI.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step4_saveMeanImg4ROI.m](roiTracking/main/step4_saveMeanImg4ROI.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function step4_saveMeanImg4ROI(datapath,Pix)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/fn_saveTiff.m](fn_saveTiff.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L6
ops.suite2pRefImg = alignedOps.suite2pImg(:,:,ops.refIdx); % which session of suite2p is used as suite2p reference
% L9
ops.offsetMap = offsetMap;
% L19
ops.refStackSelLoc = defaultRefStackSelLoc;
% L21
ops.refStackSelLoc = ops.refStackSelLoc(:)';
% L25
ops.refStackSelLocMeanIdx = max(1,centerIdx-1):min(numel(ops.refStackSelLoc),centerIdx+1);
```

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L10
avgOffset = squeeze(nanmean(nanmean(offsetMap,1),2));
% L11
selMean = round(mean(avgOffset));
% L64
meanImg = nanmean(tempMeanImg(:,:,refStackMeanIdx),3);
% L99
patchOffset = squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2));
% L107
alignedPatch = nanmean(tempPatch,3);
% L138
patchOffset = squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2));
% L139
refPosition = round(nanmean(nanmean(refSessionOffsetMap(y:y+Pix-1, x:x+Pix-1))));
% L146
alignedPatch = nanmean(tempPatch, 3);
% L176
if normalizeFlag && max(output(:))>1; output = output./prctile(output(:),99.8); end
```

**File / serialization boundaries:**

- L3: `load([datapath filesep 'ops.mat'],'ops','initial_transform_coord');`
- L4: `load([datapath filesep 'alignedOps.mat' ],'alignedOps');`
- L36: `save([datapath filesep 'ops.mat' ],'ops','initial_transform_coord');`
- L76: `save([savingPath filesep 'refStackReconstruct_info.mat'],'countImg','refImg_refIdx_count','Pix','refStackSelLoc','refStackMeanIdx');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step4_saveMeanImg4ROI`**, L1: `function step4_saveMeanImg4ROI(datapath,Pix)`
  - Operations: L10 `avgOffset = squeeze(nanmean(nanmean(offsetMap,1),2));`; L11 `selMean = round(mean(avgOffset));`

- **`reconstructImageSave`**, L39: `function reconstructImageSave(ops,alignedOps,Pix)`
  - Operations: L64 `meanImg = nanmean(tempMeanImg(:,:,refStackMeanIdx),3);`

- **`reconstructImage`**, L80: `function [offsetImg,countMatrix] = reconstructImage(suite2pImg, tempRefImg, offsetMap, refPosition, Pix,excludeEdge)`
  - Operations: L99 `patchOffset = squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2));`; L107 `alignedPatch = nanmean(tempPatch,3);`

- **`reconstructImageFromMap`**, L118: `function [offsetImg,countMatrix] = reconstructImageFromMap(suite2pImg, tempRefImg, offsetMap, refSessionIdx, Pix, excludeEdge)`
  - Operations: L138 `patchOffset = squeeze(nanmean(nanmean(offsetMap(y:y+Pix-1, x:x+Pix-1, :),1),2));`; L139 `refPosition = round(nanmean(nanmean(refSessionOffsetMap(y:y+Pix-1, x:x+Pix-1))));`; L146 `alignedPatch = nanmean(tempPatch, 3);`

- **`getBlockStarts`**, L158: `function starts = getBlockStarts(validStart,validEnd,blockSize,blockStep)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadMat`**, L168: `function output = loadMat(datapath,fieldStr,concatFlag, normalizeFlag)`
  - Operations: L176 `if normalizeFlag && max(output(:))>1; output = output./prctile(output(:),99.8); end`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/main/step5_manualTracking.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step5_manualTracking.m](roiTracking/main/step5_manualTracking.m).

**Purpose / source contract:**

> Initialize variables

**Inputs → outputs (MATLAB signature):**

```matlab
function step5_manualTracking(datapath)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m); [ziyiFunction/plot/color/matlabColors.m](../../ziyiFunction/plot/color/matlabColors.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Configuration statements (source values, not Python defaults):**

```matlab
% L5
ops.refStackReconPath = [ops.roiTrackingPath filesep 'refStackReconstruct'];
```

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L139
centroid = [mean(rows), mean(cols)];
% L342
roiTemp.corr(r,c) = tempCorr;
% L358
if sum(validCoord) < 3
% L361
mask = poly2mask(col(validCoord),row(validCoord),imgSize(1),imgSize(2));
% L362
mask = conv2(double(mask),ones(5),'same') > 0;
% L367
if sum(validPix(:)) < 5
% L371
r = corr(img(validPix),refImg(validPix));
```

**File / serialization boundaries:**

- L4: `load([datapath filesep 'ops.mat'],'ops');`
- L7: `tempLoad = load([datapath filesep 'stackROI.mat']);`
- L26: `save([datapath filesep 'stackROI.mat'],'stackROI');`
- L36: `save([datapath filesep 'stackROI.mat'],'stackROI');`
- L539: `save([datapath filesep 'stackROI.mat'],'stackROI');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step5_manualTracking`**, L1: `function step5_manualTracking(datapath)` — Initialize variables
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`initiateStackROI`**, L71: `function stackROI=initiateStackROI(ops)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`readTiffMask`**, L122: `function [boundaries,centroid]= readTiffMask(filename)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getCentroid`**, L128: `function centroid = getCentroid(contourCoords)` — Validate the input
  - Operations: L139 `centroid = [mean(rows), mean(cols)];`

- **`loadRefstacksel`**, L145: `function img = loadRefstacksel(folder_path,refStackSelLoc)` — Get a list of all files in the folder
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`syncStackROIDepths`**, L166: `function stackROI = syncStackROIDepths(stackROI)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getFieldOrDefault`**, L212: `function value = getFieldOrDefault(s,fieldName,defaultValue)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getLargestMonitorPosition`**, L220: `function screenSize = getLargestMonitorPosition()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`createGrid`**, L235: `function axHandles = createGrid(fig, rows, plotCols, activeCols, roiTemp, margin)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`updateRoiTemp`**, L284: `function roiTemp = updateRoiTemp(stackROI,refStackSel,roiImgSize)`
  - Operations: L342 `roiTemp.corr(r,c) = tempCorr;`

- **`getRoiCorrelationMask`**, L350: `function mask = getRoiCorrelationMask(coords,imgSize)`
  - Operations: L358 `if sum(validCoord) < 3`; L361 `mask = poly2mask(col(validCoord),row(validCoord),imgSize(1),imgSize(2));`; L362 `mask = conv2(double(mask),ones(5),'same') > 0;`

- **`maskedPearsonCorr`**, L365: `function r = maskedPearsonCorr(img,refImg,mask)`
  - Operations: L367 `if sum(validPix(:)) < 5`; L371 `r = corr(img(validPix),refImg(validPix));`

- **`onImageClick`**, L377: `function onImageClick(~, ~,row, col)` — persistent clickTimer
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`updateDisplay`**, L401: `function updateDisplay(row, col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`redrawROI`**, L413: `function redrawROI(row, col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`pasteROI`**, L443: `function pasteROI(row, col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nextBatch`**, L458: `function nextBatch(~,~)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`clearGridSlot`**, L502: `function clearGridSlot(row,col)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`saveCurrentBatch`**, L513: `function saveCurrentBatch()` — Save the current batch data and export the GUI view as a PDF
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/main/step6_adaptROI.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step6_adaptROI.m](roiTracking/main/step6_adaptROI.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function step6_adaptROI(datapath,Pix,stepSize)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L47
topSessionIdx = sortIdx(1:min(5,sum(validSession)));
% L67
imagesc(ax,bgImg,[double(prctile(bgImg(:),1)) double(prctile(bgImg(:),99))]);
% L162
roiFovExcludedCount(i) = sum(roiFovValid == 0);
% L163
lowSNRExcludedCount(i) = sum(lowSNRRejected == 1);
% L222
alignIdx1Mean = nanmean(abs(alignIdx1Mean(:)));
% L223
alignIdx2Mean = nanmean(alignIdx2Abs);
% L301
shiftSamples(sampleCount,:) = [mean(rowIdx), mean(colIdx), selDepth, localShift(1), localShift(2), minDepthDiff];
% L302
alignIdx2Abs(sampleCount) = nanmean(abs(localShift));
% L348
if sum(useIdx) < 3
% L351
if sum(useIdx) < 3 && any(sameDepth)
```

**File / serialization boundaries:**

- L8: `opsLoad = load([datapath filesep 'ops.mat'],'ops','initial_transform_coord');`
- L18: `load([datapath filesep 'alignedOps.mat' ],'alignedOps');`
- L19: `load([datapath filesep 'stackROI_final.mat' ],'stackROI');`
- L31: `save([datapath filesep 'stackROI_final_tracked.mat'],'roiFinal', 'ishereFinal','alignIdx1Mean','alignIdx2Mean','roiShiftRowFinal','roiShiftColFinal','roiDepthFinal','roiDepthIdxFinal','roiDepthDiffFinal','roiFovValidFinal','roiFovFractionFinal','initialXYShiftFinal','roiFovExcludedCount','lowSNRExcludedCount','Pix','stepSize');`
- L101: `exportgraphics(fig,outFile,'Resolution',200);`
- L535: `loadedLowSNR = load(lowSNRFile);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step6_adaptROI`**, L1: `function step6_adaptROI(datapath,Pix,stepSize)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`saveTopOffsetSessionPlots`**, L35: `function saveTopOffsetSessionPlots(roiTrackingPath,suite2pImg,roiFinal,ishereFinal,initialXYShiftFinal,roiFovExcludedCount)`
  - Operations: L47 `topSessionIdx = sortIdx(1:min(5,sum(validSession)));`; L67 `imagesc(ax,bgImg,[double(prctile(bgImg(:),1)) double(prctile(bgImg(:),99))]);`

- **`projectROI`**, L122: `function [roiFinal, ishereFinal,alignIdx1Mean,alignIdx2Mean,roiShiftRowFinal,roiShiftColFinal,roiDepthFinal,roiDepthIdxFinal,roiDepthDiffFinal,roiFovValidFinal,roiFovFractionFinal,initialXYShiftFinal,roiFovExcludedCount,lowSNRExcludedCount] = projectROI(stackROI, suite2pImg, offsetMap,refImg_roiReference,refStackSelLoc,initial_transform_coord,lowSNRFlag,Pix,stepSize)`
  - Operations: L162 `roiFovExcludedCount(i) = sum(roiFovValid == 0);`; L163 `lowSNRExcludedCount(i) = sum(lowSNRRejected == 1);`

- **`matchImg`**, L170: `function [roiMatched,ishereMatched,alignIdx1Mean,alignIdx2Mean,roiShiftRow,roiShiftCol,roiDepth,roiDepthIdx,roiDepthDiff,roiFovValid,roiFovFraction,lowSNRRejected] = matchImg(suite2pImg,offsetMap,refImg_roiReference,refStackSelLoc,stackROI,initialXYShift,sessionIdx)`
  - Operations: L222 `alignIdx1Mean = nanmean(abs(alignIdx1Mean(:)));`; L223 `alignIdx2Mean = nanmean(alignIdx2Abs);`

- **`estimateShiftField`**, L262: `function [shiftSamples,alignIdx2Abs] = estimateShiftField()`
  - Operations: L301 `shiftSamples(sampleCount,:) = [mean(rowIdx), mean(colIdx), selDepth, localShift(1), localShift(2), minDepthDiff];`; L302 `alignIdx2Abs(sampleCount) = nanmean(abs(localShift));`

- **`selectDepthForRoi`**, L309: `function [selDepth,minDepthDiff] = selectDepthForRoi(roiIdx)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selectRoiShift`**, L338: `function [dRow,dCol] = selectRoiShift(roiCenter,selDepth,shiftSamples)`
  - Operations: L348 `if sum(useIdx) < 3`; L351 `if sum(useIdx) < 3 && any(sameDepth)`; L357 `if sum(useIdx) < 1`

- **`getBlockStarts`**, L372: `function starts = getBlockStarts(validStart,validEnd,blockSize,blockStep)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`fillOffsetEdges`**, L382: `function matOut = fillOffsetEdges(matIn)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`cellRowsToMat`**, L394: `function matOut = cellRowsToMat(cellIn)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`nanMedian`**, L403: `function out = nanMedian(values)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`roiWithinInitialShiftFov`**, L412: `function [isValidFov,inFovFraction] = roiWithinInitialShiftFov(roiCoords,initialXYShift)` — initialXYShift is the [row, col] shift used in circshift to align the raw session image into reference-session coordinates. For aligned pixel (r,c), the raw source is (r-shiftRow,c-shiftCol). Therefore valid aligned rows are 1+shiftRow : imgHeight+shiftRow.
  - Operations: L440 `inFovFraction = mean(roiInFov);`; L442 `roiCenter = [mean(roiRows), mean(roiCols)];`

- **`roiCentroidInLowSNR`**, L448: `function inLowSNR = roiCentroidInLowSNR(roiCoords,sessionIdx)`
  - Operations: L457 `centerRow = round(mean(roiCoords(:,1)));`; L458 `centerCol = round(mean(roiCoords(:,2)));`

- **`validateLowSNRFlag`**, L467: `function lowSNRFlag = validateLowSNRFlag(lowSNRFlag,imgHeight,imgWidth,nImg)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getInitialXYShift`**, L491: `function initialXYShift = getInitialXYShift(initial_transform_coord,sessionIdx,nSession)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadLowSNRFlag`**, L514: `function lowSNRFlag = loadLowSNRFlag(datapath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadRefstacksel`**, L549: `function img = loadRefstacksel(folder_path)` — Get a list of all files in the folder
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/main/step7_evaluateSpkDeconv.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step7_evaluateSpkDeconv.m](roiTracking/main/step7_evaluateSpkDeconv.m).

**Purpose / source contract:**

> STEP7_EVALUATESPKDECONV Summarize every imagingSession subfolder.
> Run step7_evaluateSpkDeconv from the animal directory, or supply its path.
> Output: session_deconv_stats.mat in rootDir, containing:
>   sessionNames                   nSession x 1 cell array (alphabetical order)
>   b, g, lam                      nSession x nNeuron
>   dffPercentiles                 nSession x nNeuron x 5 (F or dff)
>   allTracesPercentiles           nSession x nNeuron x 5 (allTraces)
>   SPercentiles                   nSession x nNeuron x 5 (data_S.mat: S)
>   spkPercentiles                 alias of SPercentiles
>   percentileLevels               [5 25 50 75 95]
>   nFrames                        nSession x 3, in signalNames order
>   signalNames, dffVariableNames  provenance for each input signal/session
> All sessions must have the same neuron columns in the same order.
> Only one signal matrix is loaded at a time. prctile omits NaN values.

**Inputs → outputs (MATLAB signature):**

```matlab
function outputFile = step7_evaluateSpkDeconv(rootDir)
```

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L80
percentiles = permute(prctile(values,percentileLevels,1),[3 2 1]);
```

**File / serialization boundaries:**

- L40: `parameters = load(fullfile(planeDir,'data_spkOps.mat'),'b','g','lam');`
- L71: `loaded = load(filename,variable);`
- L103: `save(outputFile,'sessionNames','b','g','lam','dffPercentiles', ...`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step7_evaluateSpkDeconv`**, L1: `function outputFile = step7_evaluateSpkDeconv(rootDir)` — STEP7_EVALUATESPKDECONV Summarize every imagingSession subfolder. Run step7_evaluateSpkDeconv from the animal directory, or supply its path. Output: session_deconv_stats.mat in rootDir, containing:   sessionNames                   nSession x 1 cell array (alphabetical order)
  - Operations: L80 `percentiles = permute(prctile(values,percentileLevels,1),[3 2 1]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/main/step7_evaluateTracking.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/main/step7_evaluateTracking.m](roiTracking/main/step7_evaluateTracking.m).

**Purpose / source contract:**

> compute image patch correlation
> example image
> make summary plot
> visualize offset map
> visualize all offsetmap
> visualize the stackROI tracked
> functions

**Execution sections (source order):**

1. L8: compute image patch correlation
2. L74: example image
3. L78: make summary plot
4. L126: visualize offset map
5. L154: visualize all offsetmap
6. L169: visualize the stackROI tracked
7. L178: functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [preprocess/helper/fn_plotImgROI.m](helper/fn_plotImgROI.m); [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L58
patch2 = reshape(patch,size(patch,1)*size(patch,2), []);
% L60
patch1 = reshape(patch1,size(patch1,1)*size(patch1,2), []);
% L62
a = corr(patch1,'rows','complete');
% L63
b = corr(patch2,'rows','complete');
% L81
subplot(2,2,1); histogram(nanmean(ishereFinal,1),0:0.05:1);
% L85
subplot(2,2,2);cdfplot(1-nanmean(ishereFinal,1));
% L86
[f,x] = ecdf(1-nanmean(ishereFinal,1));
% L128
tempTotalOff = squeeze(nanmean(nanmean(abs(ops.offsetMap - tempCenter),1),2));
% L208
centroid = [mean(rows), mean(cols)];
```

**File / serialization boundaries:**

- L3: `load([datapath filesep 'ops.mat'],'ops');`
- L4: `load([datapath filesep 'alignedOps.mat' ],'alignedOps');`
- L5: `load([datapath filesep 'stackROI_final_tracked.mat' ]);`
- L6: `load([datapath filesep 'stackROI_final.mat' ]);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`loadRefstacksel`**, L179: `function img = loadRefstacksel(folder_path,refStackSelLoc)` — Get a list of all files in the folder
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`getCentroid`**, L197: `function centroid = getCentroid(contourCoords)` — Validate the input
  - Operations: L208 `centroid = [mean(rows), mean(cols)];`

- **`midIshereIdx`**, L212: `function middleIndices = midIshereIdx(ishere)` — Initialize output array
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/main/step8_evaluateElastixSuite2p.m`

**Role:** function. **Source:** [preprocess/roiTracking/main/step8_evaluateElastixSuite2p.m](roiTracking/main/step8_evaluateElastixSuite2p.m).

**Purpose / source contract:**

> 'G:\rockfish\Jenni\fz017\elastix_plane2\'

**Inputs → outputs (MATLAB signature):**

```matlab
function step8_evaluateElastixSuite2p(datapath)
```

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m); [ziyiFunction/directory/fn_dirfun.m](../../ziyiFunction/directory/fn_dirfun.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/roiTracking/fn_readBinSuite2p.m](roiTracking/fn_readBinSuite2p.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L18
A = nanmean(A,3);
```

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step8_evaluateElastixSuite2p`**, L1: `function step8_evaluateElastixSuite2p(datapath)` — 'G:\rockfish\Jenni\fz017\elastix_plane2\'
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadBin`**, L14: `function [A] = loadBin(filePath)`
  - Operations: L18 `A = nanmean(A,3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/roiTracking/python/debug_first_session_roi_masks.py`

**Role:** Python module. **Source:** [preprocess/roiTracking/python/debug_first_session_roi_masks.py](roiTracking/python/debug_first_session_roi_masks.py).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```python
# L66
return roi_path.contains_points(points).reshape((y_pixels, x_pixels))
# L164
"roi_mask_sum_row_col": np.sum(masks_row_col, axis=0),
# L165
"roi_mask_sum_swapped_xy": np.sum(masks_swapped_xy, axis=0),
```

**File / serialization boundaries:**

- L12: `ops = np.load(ops_path, allow_pickle=True).item()`
- L74: `roi_mat = scipy.io.loadmat(roi_mat_path, squeeze_me=True, struct_as_record=False)`
- L158: `scipy.io.savemat(`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`get_movie_dimensions`**, L10: `def get_movie_dimensions(bin_file_path: str) -> Tuple[int, int, int]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`read_movie_summary`**, L20: `def read_movie_summary(bin_file_path: str, x_pixels: int, y_pixels: int, n_frames: int, max_mean_frames=None):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`roi_to_mask_row_col`**, L42: `def roi_to_mask_row_col(roi_coords: np.ndarray, x_pixels: int, y_pixels: int) -> np.ndarray:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`roi_to_mask_swapped_xy`**, L52: `def roi_to_mask_swapped_xy(roi_coords: np.ndarray, x_pixels: int, y_pixels: int) -> np.ndarray:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`polygon_to_mask`**, L62: `def polygon_to_mask(cols: np.ndarray, rows: np.ndarray, x_pixels: int, y_pixels: int) -> np.ndarray:`
  - Operations: L66 `return roi_path.contains_points(points).reshape((y_pixels, x_pixels))`

- **`load_first_session_rois`**, L69: `def load_first_session_rois(base_directory: str, session_idx_zero_based: int) -> List[np.ndarray]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`get_session_directory`**, L92: `def get_session_directory(base_directory: str, session_idx_zero_based: int) -> str:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`rois_to_object_cell`**, L109: `def rois_to_object_cell(roi_coords_list: List[np.ndarray]) -> np.ndarray:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`main`**, L116: `def main():`
  - Operations: L164 `"roi_mask_sum_row_col": np.sum(masks_row_col, axis=0),`; L165 `"roi_mask_sum_swapped_xy": np.sum(masks_swapped_xy, axis=0),`

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/python/extract_TC_old.py`

**Role:** Python module. **Source:** [preprocess/roiTracking/python/extract_TC_old.py](roiTracking/python/extract_TC_old.py).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```python
# L76
return chunk_array.reshape((y_pixels, x_pixels))
# L113
mask = mask_flat.reshape((y_pixels, x_pixels))
```

**File / serialization boundaries:**

- L35: `ops = np.load(ops_path, allow_pickle=True).item()`
- L54: `ops = np.load(ops_path, allow_pickle=True).item()`
- L151: `scipy.io.savemat(os.path.join(session_dir, 'suite2p', 'plane0', 'mask.mat'), {'mask': mask})`
- L164: `scipy.io.savemat(os.path.join(session_dir, 'suite2p', 'plane0', 'img.mat'), {'chunk32': chunk32})`
- L168: `scipy.io.savemat(mat_save_path, {'allTraces': allTraces})`
- L221: `roi_mat = scipy.io.loadmat(roi_mat_path, squeeze_me=True, struct_as_record=False)`
- L238: `scipy.io.savemat(os.path.join(full_session_dir, 'suite2p', 'plane0', 'roi_cell.mat'), {'shape': roi_cell.shape})`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`__init__`**, L11: `def __init__(self, base_directory: str, animal_name: str, chunk_size: int = 1000):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_get_movie_dimensions`**, L24: `def _get_movie_dimensions(self, bin_file_path: str) -> Tuple[int, int, int]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_get_ops`**, L43: `def _get_ops(self, bin_file_path: str):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_read_chunk`**, L57: `def _read_chunk(self, mm: mmap.mmap, start_frame: int, dimensions: Tuple[int, int, int]) -> np.ndarray:`
  - Operations: L76 `return chunk_array.reshape((y_pixels, x_pixels))`

- **`_roi_to_mask`**, L78: `def _roi_to_mask(self, roi_coords: np.ndarray, x_pixels: int, y_pixels: int) -> np.ndarray:`
  - Operations: L113 `mask = mask_flat.reshape((y_pixels, x_pixels))`

- **`transform_movie`**, L116: `def transform_movie(self, session_dir: str, animal_name: str, session_num: int, roi_coords_list: List[np.ndarray]) -> str:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_extract_traces`**, L174: `def _extract_traces(data, roi_masks):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`process_all_sessions`**, L203: `def process_all_sessions(self):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/python/extract_TC.py`

**Role:** Python module. **Source:** [preprocess/roiTracking/python/extract_TC.py](roiTracking/python/extract_TC.py).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Direct named dependencies:** No other indexed source-file names detected. Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```python
# L76
return chunk_array.reshape((y_pixels, x_pixels))
# L113
mask = mask_flat.reshape((y_pixels, x_pixels))
# L140
'roi_mask_sum_for_extraction': np.sum(roi_masks_for_extraction, axis=0),
```

**File / serialization boundaries:**

- L35: `ops = np.load(ops_path, allow_pickle=True).item()`
- L54: `ops = np.load(ops_path, allow_pickle=True).item()`
- L135: `scipy.io.savemat(`
- L202: `scipy.io.savemat(os.path.join(session_dir, 'suite2p', 'plane0', 'mask.mat'), {'mask': mask})`
- L224: `scipy.io.savemat(os.path.join(session_dir, 'suite2p', 'plane0', 'img.mat'), {'chunk32': chunk32})`
- L245: `scipy.io.savemat(mat_save_path, {'allTraces': allTraces})`
- L297: `roi_mat = scipy.io.loadmat(roi_mat_path, squeeze_me=True, struct_as_record=False)`
- L347: `scipy.io.savemat(os.path.join(full_session_dir, 'suite2p', 'plane0', 'roi_cell.mat'), {'shape': roi_cell.shape})`
- Further file operations are in the linked source.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`__init__`**, L11: `def __init__(self, base_directory: str, animal_name: str, chunk_size: int = 1000):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_get_movie_dimensions`**, L24: `def _get_movie_dimensions(self, bin_file_path: str) -> Tuple[int, int, int]:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_get_ops`**, L43: `def _get_ops(self, bin_file_path: str):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_read_chunk`**, L57: `def _read_chunk(self, mm: mmap.mmap, start_frame: int, dimensions: Tuple[int, int, int]) -> np.ndarray:`
  - Operations: L76 `return chunk_array.reshape((y_pixels, x_pixels))`

- **`_roi_to_mask`**, L78: `def _roi_to_mask(self, roi_coords: np.ndarray, x_pixels: int, y_pixels: int) -> np.ndarray:`
  - Operations: L113 `mask = mask_flat.reshape((y_pixels, x_pixels))`

- **`_rois_to_object_cell`**, L117: `def _rois_to_object_cell(roi_coords_list: List[np.ndarray]) -> np.ndarray:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_save_first_session_debug_mat`**, L123: `def _save_first_session_debug_mat(self, output_dir: str, session_num: int, session_dir: str, bin_file_path: str, roi_coords_list: List[np.ndarray], roi_masks: np.ndarray, first_frame: np.ndarray, mean_img_sum: np.ndarray, mean_img: np.ndarray, x_pixels: int, y_pixels: int, n_frames: int) -> None:`
  - Operations: L140 `'roi_mask_sum_for_extraction': np.sum(roi_masks_for_extraction, axis=0),`

- **`transform_movie`**, L159: `def transform_movie(self, session_dir: str, animal_name: str, session_num: int, roi_coords_list: List[np.ndarray], overwrite: bool = False) -> str:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_extract_traces`**, L251: `def _extract_traces(data, roi_masks):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_get_session_dirs`**, L280: `def _get_session_dirs(self):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_load_roi_cell`**, L292: `def _load_roi_cell(self):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`_roi_row_to_list`**, L303: `def _roi_row_to_list(roi_row):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`process_one_session`**, L308: `def process_one_session(self, session_num: int, overwrite: bool = False) -> str:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`process_session_bucket`**, L352: `def process_session_bucket(self, task_id: int, n_tasks: int, overwrite: bool = False) -> None:`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`process_all_sessions`**, L403: `def process_all_sessions(self, overwrite: bool = False):`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/roiTrackingStack/fn_step1_processRefStack.m`

**Role:** function. **Source:** [preprocess/roiTracking/roiTrackingStack/fn_step1_processRefStack.m](roiTracking/roiTrackingStack/fn_step1_processRefStack.m).

**Purpose:** Implementation details are specified by the signatures, dependencies and operations below; source has no leading prose contract.

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_step1_processRefStack(filename)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L25
tempStack = reshape(tempStack,size(tempStack,1),size(tempStack,2),stackOps.nFrame,stackOps.nSlice);
% L30
meanStack_temp(:,:,j) = imboxfilt(nanmean(temp,3),[3 3]);
```

**File / serialization boundaries:**

- L12: `save(filename_save,'refStack','refStackMean');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_step1_processRefStack`**, L1: `function fn_step1_processRefStack(filename)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadRef`**, L17: `function [meanStack_enhanced,meanStack] = loadRef(refname, roiOps, stackOps)`
  - Operations: L25 `tempStack = reshape(tempStack,size(tempStack,1),size(tempStack,2),stackOps.nFrame,stackOps.nSlice);`; L30 `meanStack_temp(:,:,j) = imboxfilt(nanmean(temp,3),[3 3]);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/roiTrackingStack/fn_step2_processMatchImg.m`

**Role:** function. **Source:** [preprocess/roiTracking/roiTrackingStack/fn_step2_processMatchImg.m](roiTracking/roiTrackingStack/fn_step2_processMatchImg.m).

**Purpose / source contract:**

> filename_match = 'G:\ziyi\mesoData\zz179\0203\zz179_20260204_2AFC_00001.tif';

**Inputs → outputs (MATLAB signature):**

```matlab
function fn_step2_processMatchImg(filename_match,startFlag)
```

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L23
matchImgMean{i} = nanmean(temp,3);
```

**File / serialization boundaries:**

- L28: `save(filename_save,'matchImg','matchImgMean');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_step2_processMatchImg`**, L1: `function fn_step2_processMatchImg(filename_match,startFlag)` — filename_match = 'G:\ziyi\mesoData\zz179\0203\zz179_20260204_2AFC_00001.tif';
  - Operations: L23 `matchImgMean{i} = nanmean(temp,3);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs.

### `preprocess/roiTracking/roiTrackingStack/fn_step3_matchImgStack.m`

**Role:** function. **Source:** [preprocess/roiTracking/roiTrackingStack/fn_step3_matchImgStack.m](roiTracking/roiTrackingStack/fn_step3_matchImgStack.m).

**Purpose / source contract:**

> filename_match = 'C:\Users\zzhu34\Documents\tempdata\zz177\zz177_20260212_2AFC_00001.mat';
> filename = 'C:\Users\zzhu34\Documents\tempdata\zz177\zz177_20260125_stack_00001.mat';

**Inputs → outputs (MATLAB signature):**

```matlab
function [offsetMap,offsetImg,offsetX,offsetY,tempMeanOffset] = fn_step3_matchImgStack(filename_match,filename_stack,save2path)
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/roiTracking/helper/fn_registerImg2Stack.m](roiTracking/helper/fn_registerImg2Stack.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L22
tempMeanOffset(i) = nanmean(offsetMap{i}(:)) - 30;
```

**File / serialization boundaries:**

- L5: `load(filename_stack,'refStack','refStackMean');`
- L6: `load(filename_match,'matchImg','matchImgMean');`
- L30: `save(filename_save,'offsetMap','offsetImg','offsetX','offsetY','tempMeanOffset');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`fn_step3_matchImgStack`**, L1: `function [offsetMap,offsetImg,offsetX,offsetY,tempMeanOffset] = fn_step3_matchImgStack(filename_match,filename_stack,save2path)` — filename_match = 'C:\Users\zzhu34\Documents\tempdata\zz177\zz177_20260212_2AFC_00001.mat'; filename = 'C:\Users\zzhu34\Documents\tempdata\zz177\zz177_20260125_stack_00001.mat';
  - Operations: L22 `tempMeanOffset(i) = nanmean(offsetMap{i}(:)) - 30;`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

### `preprocess/roiTracking/roiTrackingStack/matchDepthTest.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/roiTrackingStack/matchDepthTest.m](roiTracking/roiTrackingStack/matchDepthTest.m).

**Purpose / source contract:**

> load the movies
> get offsetmap
> test non-rigid code
> non-rigid alignment code
> FUNCTION
> Create Dense Pixel Shift Map (Interpolation)
> Apply Non-Rigid Warp

**Execution sections (source order):**

1. L12: load the movies
2. L32: get offsetmap
3. L58: test non-rigid code
4. L68: non-rigid alignment code
5. L96: FUNCTION
6. L271: Create Dense Pixel Shift Map (Interpolation)
7. L289: Apply Non-Rigid Warp

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [preprocess/processWF/@TIFFStack/TIFFStack.m](processWF/@TIFFStack/TIFFStack.m); [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/roiTracking/helper/fn_registerImg2Stack.m](roiTracking/helper/fn_registerImg2Stack.m); [preprocess/processWF/fn_splitFOV.m](processWF/fn_splitFOV.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `imwarp`: scikit-image/SciPy warping or SimpleITK with explicit axis conventions.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.
- Fourier-domain computation: preserve normalization, frequency ordering and inverse-transform convention.
- Spatial transforms: preserve reference→moving direction, row/column order, interpolation and wrap/padding boundaries.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L25
matchImgMean{i} = nanmean(temp,3);
% L53
tempMeanOffset = nanmean(offsetMap{i}(:)) - 30;
% L135
tempStack = reshape(tempStack,size(tempStack,1),size(tempStack,2),stackOps.nFrame,stackOps.nSlice);
% L140
meanStack_temp(:,:,j) = imboxfilt(nanmean(temp,3),[3 3]);
% L244
b_mov_w = (block_mov - mean(block_mov(:))) .* curr_win;
% L245
b_fix_w = (block_fix - mean(block_fix(:))) .* curr_win;
% L248
F_mov = fft2(b_mov_w);
% L249
F_fix = fft2(b_fix_w);
% L268
grid_shifts_x = imgaussfilt(grid_shifts_x, 0.5);
% L269
grid_shifts_y = imgaussfilt(grid_shifts_y, 0.5);
```

**File / serialization boundaries:**

- L10: `save(filename_save,'refStack','refStackMean');`
- L30: `save(filename_save,'matchImg','matchImgMean');`
- L36: `load(filename,'refStack','refStackMean');`
- L37: `load(filename_match,'matchImg','matchImgMean');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`affineRegistrationIntensity`**, L97: `function [registered, tform] = affineRegistrationIntensity(fixed, moving)` — Convert to grayscale if needed
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadRef`**, L127: `function [meanStack_enhanced,meanStack] = loadRef(refname, roiOps, stackOps)`
  - Operations: L135 `tempStack = reshape(tempStack,size(tempStack,1),size(tempStack,2),stackOps.nFrame,stackOps.nSlice);`; L140 `meanStack_temp(:,:,j) = imboxfilt(nanmean(temp,3),[3 3]);`

- **`CalciumImagingRegistration`**, L151: `function [final_reg_img, rigid_reg_img, displacement_field] = CalciumImagingRegistration(moving_img, fixed_img, blockSize)` — CALCIUMIMAGINGREGISTRATION Aligns 2D calcium images using a 2-step process.   [final, rigid, flow] = CalciumImagingRegistration(moving, fixed, blockSize)
  - Operations: L244 `b_mov_w = (block_mov - mean(block_mov(:))) .* curr_win;`; L245 `b_fix_w = (block_fix - mean(block_fix(:))) .* curr_win;`; L248 `F_mov = fft2(b_mov_w);`

- **`find_subpixel_peak`**, L296: `function [dy, dx] = find_subpixel_peak(cc)` — Finds the peak of cross-correlation and refines using Gaussian fit
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`window2`**, L345: `function win = window2(rows, cols, winfunc)` — Creates a 2D window (e.g. Hann)
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`phasecorr2d`**, L353: `function [dy, dx] = phasecorr2d(I1, I2, maxShift)`
  - Operations: L355 `F1 = fft2(I1);`; L356 `F2 = fft2(I2);`

- **`nonrigid_register_patch`**, L382: `function [Ireg, dx_full, dy_full] = nonrigid_register_patch(Iref, Imov, blockSize, overlap, maxShift)` — Convert to double
  - Operations: L418 `dx_block = imgaussfilt(dx_block, 1);`; L419 `dy_block = imgaussfilt(dy_block, 1);`

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/roiTrackingStack/sessionMatchingGUI.m`

**Role:** function. **Source:** [preprocess/roiTracking/roiTrackingStack/sessionMatchingGUI.m](roiTracking/roiTrackingStack/sessionMatchingGUI.m).

**Purpose / source contract:**

> REGISTRATIONTOOL - GUI for matching images to reference stacks.
> This version loads data immediately upon file selection.
> Ensure fn_fastAlign and fn_registerImg2Stack are in your MATLAB path.

**Inputs → outputs (MATLAB signature):**

```matlab
function sessionMatchingGUI()
```

**Direct named dependencies:** [preprocess/alignment/fn_fastAlign.m](alignment/fn_fastAlign.m); [preprocess/roiTracking/helper/fn_registerImg2Stack.m](roiTracking/helper/fn_registerImg2Stack.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.
- Smoothing/filtering is present. Preserve kernel, window, boundary treatment and whether filtering changes analysis data or display only.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L138
tempMeanOffset(i) = nanmean(offsetMap{i}(:)) - 30;
```

**File / serialization boundaries:**

- L54: `vars = load(fullPath, 'refStack', 'refStackMean');`
- L80: `vars = load(fullPath, 'matchImg', 'matchImgMean');`
- L148: `save(filename_save, 'offsetMap', 'offsetImg', 'offsetX', 'offsetY', 'tempMeanOffset');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`sessionMatchingGUI`**, L1: `function sessionMatchingGUI()` — REGISTRATIONTOOL - GUI for matching images to reference stacks. This version loads data immediately upon file selection. Ensure fn_fastAlign and fn_registerImg2Stack are in your MATLAB path.
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selectStack`**, L45: `function selectStack()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`selectMatch`**, L71: `function selectMatch()`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`runProcess`**, L97: `function runProcess()` — Check if data is actually loaded in memory
  - Operations: L138 `tempMeanOffset(i) = nanmean(offsetMap{i}(:)) - 30;`

- **`updateStatus`**, L162: `function updateStatus(msg)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/roiTracking/roiTrackingStack/step2_process_all_tifs.m`

**Role:** function. **Source:** [preprocess/roiTracking/roiTrackingStack/step2_process_all_tifs.m](roiTracking/roiTrackingStack/step2_process_all_tifs.m).

**Purpose / source contract:**

> Get current folder
> rootFolder = pwd;

**Inputs → outputs (MATLAB signature):**

```matlab
function step2_process_all_tifs(rootFolder)
```

**Direct named dependencies:** [preprocess/roiTracking/roiTrackingStack/fn_step2_processMatchImg.m](roiTracking/roiTrackingStack/fn_step2_processMatchImg.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step2_process_all_tifs`**, L1: `function step2_process_all_tifs(rootFolder)` — Get current folder rootFolder = pwd;
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/roiTrackingStack/step3_process_all_tifs.m`

**Role:** function. **Source:** [preprocess/roiTracking/roiTrackingStack/step3_process_all_tifs.m](roiTracking/roiTrackingStack/step3_process_all_tifs.m).

**Purpose / source contract:**

> Get current folder
> rootFolder = pwd;

**Inputs → outputs (MATLAB signature):**

```matlab
function step3_process_all_tifs(filename_stack,rootFolder,save2path)
```

**Direct named dependencies:** [preprocess/roiTracking/roiTrackingStack/fn_step3_matchImgStack.m](roiTracking/roiTrackingStack/fn_step3_matchImgStack.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`step3_process_all_tifs`**, L1: `function step3_process_all_tifs(filename_stack,rootFolder,save2path)` — Get current folder rootFolder = pwd;
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Verify input/output schema and boundary cases against MATLAB fixtures.

### `preprocess/roiTracking/roiTrackingStack/temp_loadMatPlotOffsetMap.m`

**Role:** MATLAB script. **Source:** [preprocess/roiTracking/roiTrackingStack/temp_loadMatPlotOffsetMap.m](roiTracking/roiTrackingStack/temp_loadMatPlotOffsetMap.m).

**Purpose / source contract:**

> organize data

**Execution sections (source order):**

1. L1: organize data
2. L33: all functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/figure/subplot_tight.m](../../ziyiFunction/figure/subplot_tight.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Analysis / mathematics:**

- Correlation: normalized covariance; verify which dimension is observations, missing-value policy and whether pixel/neuron/trial values are correlated.
- Averages reduce only the specified dimensions. Equal-condition means and trial-weighted means are different estimands; do not interchange them.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L7
allOffsetMap1_flat = reshape(allOffsetMap1, size(allOffsetMap1,1)*size(allOffsetMap1,2),[]);
% L9
imagesc(corr(allOffsetMap1_flat,'rows','complete')); colorbar;
% L11
avg_map = nanmean(allOffsetMap2(:,:,20:40),3);
% L20
avg_map = nanmean(allOffsetMap2(:,:,21:46),3);
```

**File / serialization boundaries:**

- L51: `data = load(filePath);`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`load_and_concat_mat`**, L34: `function [var1_all, var2_all, var3_all, var4_all,var5_all] = load_and_concat_mat(folderPath)` — Load all .mat files in folder
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Match NaN/nonfinite behavior and empty inputs. Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent). Separate numerical results from graphics; replace FIG files with saved plotting data and reproducible Python rendering.

### `preprocess/testloadMeanImgSaveH5_103124.m`

**Role:** MATLAB script. **Source:** [preprocess/testloadMeanImgSaveH5_103124.m](testloadMeanImgSaveH5_103124.m).

**Purpose / source contract:**

> 
> 
> 
> 
> 
> 
> all functions

**Execution sections (source order):**

1. L39: all functions

Run sections in order after creating their input workspace variables; do not assume a script is a callable function just because its filename starts with `fn_`. Inspect paths and save calls before a full run.

**Direct named dependencies:** [ziyiFunction/cell/fn_cell2mat.m](../../ziyiFunction/cell/fn_cell2mat.m); [ziyiFunction/directory/fn_dirFilefun.m](../../ziyiFunction/directory/fn_dirFilefun.m); [ziyiFunction/directory/fn_dirfun.m](../../ziyiFunction/directory/fn_dirfun.m) Static named references include function handles; dynamic dispatch and MATLAB path precedence require runtime verification.

**Toolbox / Python replacement candidates:**

- `VideoWriter`: OpenCV/imageio/FFmpeg.

**Analysis / mathematics:**

Data routing, indexing, configuration or graphics; no recognized numerical estimator in the active statements. See local operations for precise transformations.

**Implementation anchors** (selected active statements; line numbers refer to the source, not a runnable standalone fragment):

```matlab
% L19
A = double(reshape(output,510,900,1,[]));
% L20
A  = A - min(A(:)); A = A/prctile(A(:),99.999); A(A>=1) = 1;
% L30
implay(output2./prctile(output2(:),99.8))
% L32
A = double(reshape(output,510,450,1,[]));
% L33
A  = A - min(A(:)); A = A/prctile(A(:),99.8); A(A>=1) = 1;
```

**File / serialization boundaries:**

- L10: `save([datapath filesep '\meanImg\zz159_refImg.mat'],'ref');`
- L13: `save([datapath filesep 'meanImg\sessionImg\zz159_session' int2str(i) '.mat'],'meanImg');`
- L45: `load(datapath,'ops');`

**Function / method ledger:** Every detected declaration is listed, including local helpers. Local inputs/outputs are encoded in each signature; operation anchors describe their implementation without pretending to resolve runtime callbacks.

- **`readTiff`**, L40: `function img = readTiff(x)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

- **`loadSuite2pMeanImg`**, L43: `function meanImg = loadSuite2pMeanImg(suite2ppath)`
  - Control/indexing/graphics helper; no selected numeric anchor in this declaration span.

**Python parity checks:** Translate MATLAB column-major reshape/linear indexing explicitly (`order="F"` where equivalent).

## Rebuild acceptance checklist

1. Freeze input MAT/HDF5 metadata and representative trial arrays; preserve original IDs.
2. Port dependency contracts before numerical consumers. Resolve the unresolved-name table in the original MATLAB environment.
3. Compare inclusion masks, exact trial order, session ranking, tracked-neuron masks and event indices before comparing final curves.
4. Compare reduced responses and deterministic fits with identical splits; then compare stochastic summaries over seeds.
5. Reproduce NaN/empty/singleton behavior, ddof, reshape order and covariance assumptions.
6. Verify plot labels against saved numeric fields and error-bar replication units.
7. Run the relevant MATLAB tests listed above to generate reference expectations; translate assertions to pytest. Documentation generation did not run scientific analyses.

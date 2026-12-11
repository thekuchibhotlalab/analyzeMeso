# Graph Report - analyzeMeso  (2026-12-05)

## Corpus Check
- cluster-only mode — file stats not available

## Summary
- 503 nodes · 1260 edges · 21 communities (14 shown, 7 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 10 edges (avg confidence: 0.85)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Community 0
- Community 1
- Community 2
- Community 3
- Community 4
- Community 5
- Community 6
- Community 7
- Community 8
- Community 9
- Community 10
- Community 11
- Community 12
- Community 13
- Community 14
- Community 15
- Community 16
- Community 17
- Community 18
- Community 19

## God Nodes (most connected - your core abstractions)
1. `MovieTransformationProcessor` - 16 edges
2. `MovieTransformationProcessor` - 16 edges
3. `make_event_aligned_videos()` - 16 edges
4. `pad_h5_if_needed()` - 15 edges
5. `register_all_recordings()` - 13 edges
6. `register_images()` - 13 edges
7. `fn_saveh5()` - 13 edges
8. `Suite2pTransformationBatchProcessor` - 12 edges
9. `register_images()` - 12 edges
10. `TestTwoChannels` - 11 edges

## Surprising Connections (you probably didn't know these)
- `fn_saveh5_one_roi()` --calls--> `TiffStackReader`  [EXTRACTED]
  pythonPackageRockfish/registration/step0_convertH5/fn_parseOneROI.py → pythonPackageRockfish/registration/step0_convertH5/fn_saveh5.py
- `process_session_folder()` --calls--> `load_numeric_variable()`  [EXTRACTED]
  pythonPackageRockfish/registration/step4_extractTC/deconv/newButHasIssue/deconvolve_TC.py → pythonPackageRockfish/registration/step4_extractTC/deconv/collect_session_deconv_stats.py
- `fn_parseROI_2ch()` --calls--> `fn_saveh5_2ch()`  [EXTRACTED]
  pythonPackageRockfish/registration/step0_convertH5/fn_parseROI_2ch.py → pythonPackageRockfish/registration/step0_convertH5/fn_saveh5_2ch.py
- `fn_saveh5_one_roi()` --calls--> `compute_mean_images()`  [EXTRACTED]
  pythonPackageRockfish/registration/step0_convertH5/fn_parseOneROI.py → pythonPackageRockfish/registration/step0_convertH5/fn_saveh5.py
- `fn_saveh5_one_roi()` --calls--> `parse_frame()`  [EXTRACTED]
  pythonPackageRockfish/registration/step0_convertH5/fn_parseOneROI.py → pythonPackageRockfish/registration/step0_convertH5/parse_frame.py

## Import Cycles
- None detected.

## Communities (21 total, 7 thin omitted)

### Community 0 - "Community 0"
Cohesion: 0.06
Nodes (27): find_session_folders(), get_slurm_array_args(), main(), make_ops(), run_suite2p_for_folder(), select_task_folders(), collect_session_deconv_stats(), load_numeric_variable() (+19 more)

### Community 1 - "Community 1"
Cohesion: 0.12
Nodes (34): get_movie_dimensions(), get_session_directory(), load_first_session_rois(), main(), polygon_to_mask(), read_movie_summary(), roi_to_mask_row_col(), roi_to_mask_swapped_xy() (+26 more)

### Community 2 - "Community 2"
Cohesion: 0.12
Nodes (36): get_affine_parameter_map(), register_images(), apply_transform(), center_crop(), get_parameter_map(), log(), median_filter_array(), register_images() (+28 more)

### Community 3 - "Community 3"
Cohesion: 0.09
Nodes (17): fn_parseROI_2ch(), move_stack_folders(), _channel_pages(), fn_saveh5_2ch(), parsed_filename_stem(), TestTwoChannels, apply_transform_to_raw(), as_matlab_cellstr() (+9 more)

### Community 6 - "Community 6"
Cohesion: 0.18
Nodes (11): fn_parseOneROI(), fn_saveh5_one_roi(), move_stack_folders(), fn_parseROI(), move_stack_folders(), compute_mean_images(), fn_saveh5(), nanmean_frames() (+3 more)

### Community 8 - "Community 8"
Cohesion: 0.15
Nodes (20): copy_dataset_attrs(), copy_file_attrs(), copy_root_items_except_data(), main(), process_session(), rename_suite2p_folder(), repair_h5_in_place(), verify_tmp_file() (+12 more)

### Community 9 - "Community 9"
Cohesion: 0.19
Nodes (18): build_entries(), find_trace_file(), get_struct_field(), import_h5py(), import_scipy_io(), load_mat_variable(), load_ops(), main() (+10 more)

### Community 10 - "Community 10"
Cohesion: 0.19
Nodes (18): build_entries(), find_trace_file(), get_struct_field(), import_h5py(), import_scipy_io(), load_mat_variable(), load_ops(), main() (+10 more)

### Community 11 - "Community 11"
Cohesion: 0.22
Nodes (21): align_refstack_to_refimg(), apply_transform_array(), enhance_image(), enhance_stack(), get_parameter_map(), image_corr(), load_mat_image(), load_refstack_h5() (+13 more)

### Community 13 - "Community 13"
Cohesion: 0.26
Nodes (3): main(), slurm_array_args(), Suite2pTransformationBatchProcessor

### Community 15 - "Community 15"
Cohesion: 0.30
Nodes (3): main(), MovieTransformationProcessor, slurm_array_args()

### Community 16 - "Community 16"
Cohesion: 0.32
Nodes (7): enhanced_image(), entries_to_mat(), get_n_frames(), load_suite2p_dims(), mean_frame_block(), process_session(), save_mean_images()

### Community 17 - "Community 17"
Cohesion: 0.27
Nodes (6): _as_numeric_array(), _clip_shift_array(), _install_nonrigid_hard_clip(), phasecorr_with_hard_clip(), _offset_summary(), _print_and_save_registration_check()

### Community 18 - "Community 18"
Cohesion: 0.52
Nodes (6): find_session_folders(), get_slurm_array_args(), main(), make_ops(), run_suite2p_for_folder(), select_task_folders()

## Knowledge Gaps
- **7 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `MovieTransformationProcessor` connect `Community 4` to `Community 7`?**
  _High betweenness centrality (0.101) - this node is a cross-community bridge._
- **Should `Community 0` be split into smaller, more focused modules?**
  _Cohesion score 0.06144393241167435 - nodes in this community are weakly interconnected._
- **Why does `MovieTransformationProcessor` connect `Community 5` to `Community 7`?**
  _High betweenness centrality (0.101) - this node is a cross-community bridge._
- **Should `Community 1` be split into smaller, more focused modules?**
  _Cohesion score 0.12025901942645699 - nodes in this community are weakly interconnected._
- **Should `Community 2` be split into smaller, more focused modules?**
  _Cohesion score 0.11614401858304298 - nodes in this community are weakly interconnected._
- **Should `Community 3` be split into smaller, more focused modules?**
  _Cohesion score 0.08906882591093117 - nodes in this community are weakly interconnected._
- **Should `Community 4` be split into smaller, more focused modules?**
  _Cohesion score 0.11954022988505747 - nodes in this community are weakly interconnected._
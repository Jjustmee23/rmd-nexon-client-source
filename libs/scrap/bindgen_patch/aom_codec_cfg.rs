// Replacement for bindgen stubs: aom_codec_{enc,dec}_cfg (see vpx_codec_cfg.rs).
//
// build.rs splits on @SCRAP_PATCH_AOM_DEC@ / @SCRAP_PATCH_AOM_ENC@

// @SCRAP_PATCH_AOM_DEC@
#[repr(C)]
#[derive(Debug, Copy, Clone)]
pub struct aom_codec_dec_cfg {
    pub threads: ::std::os::raw::c_uint,
    pub w: ::std::os::raw::c_uint,
    pub h: ::std::os::raw::c_uint,
    pub allow_lowbitdepth: ::std::os::raw::c_uint,
}

// @SCRAP_PATCH_AOM_ENC@
#[repr(C)]
#[derive(Debug, Copy, Clone)]
pub struct aom_codec_enc_cfg {
    pub g_usage: ::std::os::raw::c_uint,
    pub g_threads: ::std::os::raw::c_uint,
    pub g_profile: ::std::os::raw::c_uint,
    pub g_w: ::std::os::raw::c_uint,
    pub g_h: ::std::os::raw::c_uint,
    pub g_limit: ::std::os::raw::c_uint,
    pub g_forced_max_frame_width: ::std::os::raw::c_uint,
    pub g_forced_max_frame_height: ::std::os::raw::c_uint,
    pub g_bit_depth: aom_bit_depth_t,
    pub g_input_bit_depth: ::std::os::raw::c_uint,
    pub g_timebase: aom_rational,
    pub g_error_resilient: aom_codec_er_flags_t,
    pub g_pass: aom_enc_pass,
    pub g_lag_in_frames: ::std::os::raw::c_uint,
    pub rc_dropframe_thresh: ::std::os::raw::c_uint,
    pub rc_resize_mode: ::std::os::raw::c_uint,
    pub rc_resize_denominator: ::std::os::raw::c_uint,
    pub rc_resize_kf_denominator: ::std::os::raw::c_uint,
    pub rc_superres_mode: aom_superres_mode,
    pub rc_superres_denominator: ::std::os::raw::c_uint,
    pub rc_superres_kf_denominator: ::std::os::raw::c_uint,
    pub rc_superres_qthresh: ::std::os::raw::c_uint,
    pub rc_superres_kf_qthresh: ::std::os::raw::c_uint,
    pub rc_end_usage: aom_rc_mode,
    pub rc_twopass_stats_in: aom_fixed_buf_t,
    pub rc_firstpass_mb_stats_in: aom_fixed_buf_t,
    pub rc_target_bitrate: ::std::os::raw::c_uint,
    pub rc_min_quantizer: ::std::os::raw::c_uint,
    pub rc_max_quantizer: ::std::os::raw::c_uint,
    pub rc_undershoot_pct: ::std::os::raw::c_uint,
    pub rc_overshoot_pct: ::std::os::raw::c_uint,
    pub rc_buf_sz: ::std::os::raw::c_uint,
    pub rc_buf_initial_sz: ::std::os::raw::c_uint,
    pub rc_buf_optimal_sz: ::std::os::raw::c_uint,
    pub rc_2pass_vbr_bias_pct: ::std::os::raw::c_uint,
    pub rc_2pass_vbr_minsection_pct: ::std::os::raw::c_uint,
    pub rc_2pass_vbr_maxsection_pct: ::std::os::raw::c_uint,
    pub fwd_kf_enabled: ::std::os::raw::c_int,
    pub kf_mode: aom_kf_mode,
    pub kf_min_dist: ::std::os::raw::c_uint,
    pub kf_max_dist: ::std::os::raw::c_uint,
    pub sframe_dist: ::std::os::raw::c_uint,
    pub sframe_mode: ::std::os::raw::c_uint,
    pub large_scale_tile: ::std::os::raw::c_uint,
    pub monochrome: ::std::os::raw::c_uint,
    pub full_still_picture_hdr: ::std::os::raw::c_uint,
    pub save_as_annexb: ::std::os::raw::c_uint,
    pub tile_width_count: ::std::os::raw::c_int,
    pub tile_height_count: ::std::os::raw::c_int,
    pub tile_widths: [::std::os::raw::c_int; 64usize],
    pub tile_heights: [::std::os::raw::c_int; 64usize],
    pub use_fixed_qp_offsets: ::std::os::raw::c_uint,
    pub fixed_qp_offsets: [::std::os::raw::c_int; 5usize],
    pub encoder_cfg: cfg_options_t,
}

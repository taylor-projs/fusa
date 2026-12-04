// ============================================================================
// 11.audio_sram RTL filelist -- audio_sram (audio_sram_top 为顶层; audio_sram_macro 为行为模型, 流片换真实宏)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/11.audio_sram/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 11.audio_sram/rtl ----
${FUSA_DIR}/11.audio_sram/rtl/audio_sram_macro.sv
${FUSA_DIR}/11.audio_sram/rtl/audio_sram_core.sv
${FUSA_DIR}/11.audio_sram/rtl/audio_sram_regfile.sv
${FUSA_DIR}/11.audio_sram/rtl/audio_sram_top.sv

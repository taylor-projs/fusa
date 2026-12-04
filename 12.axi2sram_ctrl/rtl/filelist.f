// ============================================================================
// 12.axi2sram_ctrl RTL filelist -- axi2sram_ctrl (axi2sram_ctrl_top 为顶层; axi2sram_ctrl_macro 为行为模型, 流片换真实宏)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/12.axi2sram_ctrl/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 12.axi2sram_ctrl/rtl ----
${FUSA_DIR}/12.axi2sram_ctrl/rtl/axi2sram_ctrl_macro.sv
${FUSA_DIR}/12.axi2sram_ctrl/rtl/fifo_sync.v
${FUSA_DIR}/12.axi2sram_ctrl/rtl/mcu_sram_wrapper.sv
${FUSA_DIR}/12.axi2sram_ctrl/rtl/axi2sram_ctrl_core.sv
${FUSA_DIR}/12.axi2sram_ctrl/rtl/axi2sram_ctrl_regfile.sv
${FUSA_DIR}/12.axi2sram_ctrl/rtl/axi2sram_ctrl_top.sv

// ============================================================================
// 10.dup_ctrl RTL filelist -- dup_ctrl (dup_ctrl_top 为顶层)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/10.dup_ctrl/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 10.dup_ctrl/rtl ----
${FUSA_DIR}/10.dup_ctrl/rtl/dup_ctrl_regfile.sv
${FUSA_DIR}/10.dup_ctrl/rtl/dup_ctrl_top.sv

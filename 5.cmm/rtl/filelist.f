// ============================================================================
// 5.cmm RTL filelist -- cmm (时钟监测, cmm_top 为顶层)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/5.cmm/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 5.cmm/rtl ----
${FUSA_DIR}/5.cmm/rtl/cmm_core.sv
${FUSA_DIR}/5.cmm/rtl/cmm_regfile.sv
${FUSA_DIR}/5.cmm/rtl/cmm_top.sv

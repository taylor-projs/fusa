// ============================================================================
// 8.reset_checker RTL filelist -- reset_checker (复位监测, reset_checker_top 为顶层)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/8.reset_checker/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 8.reset_checker/rtl ----
${FUSA_DIR}/8.reset_checker/rtl/reset_checker_regfile.sv
${FUSA_DIR}/8.reset_checker/rtl/reset_checker_core.sv
${FUSA_DIR}/8.reset_checker/rtl/reset_checker_top.sv

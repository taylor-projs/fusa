// ============================================================================
// 9.int_prot RTL filelist -- int_prot (中断保护, int_prot_top 为顶层)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/9.int_prot/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 9.int_prot/rtl ----
${FUSA_DIR}/9.int_prot/rtl/int_prot_core.sv
${FUSA_DIR}/9.int_prot/rtl/int_prot_regfile.sv
${FUSA_DIR}/9.int_prot/rtl/int_prot_top.sv

// ============================================================================
// 6.apb2mbus RTL filelist -- apb2mbus (APB -> mbus 桥)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/6.apb2mbus/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 6.apb2mbus/rtl ----
${FUSA_DIR}/6.apb2mbus/rtl/apb2mbus.sv

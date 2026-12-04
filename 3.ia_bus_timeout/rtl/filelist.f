// ============================================================================
// 3.ia_bus_timeout RTL filelist -- ia_bus_timeo (总线超时监测, ia_bus_timeo_top 为顶层)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/3.ia_bus_timeout/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 3.ia_bus_timeout/rtl ----
${FUSA_DIR}/3.ia_bus_timeout/rtl/ia_bus_timeo_mon.sv
${FUSA_DIR}/3.ia_bus_timeout/rtl/ia_bus_timeo_regfile.sv
${FUSA_DIR}/3.ia_bus_timeout/rtl/ia_bus_timeo_core.sv
${FUSA_DIR}/3.ia_bus_timeout/rtl/ia_bus_timeo_top.sv

// ============================================================================
// 1.hang_prot RTL filelist -- hang_prot (mcu2main / main2mcu 两方向顶层)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/1.hang_prot/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 与跨设计依赖已一并引用.
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 1.hang_prot/rtl ----
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_regfile.sv
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_core.sv
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_wskid.sv
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_bdry_in.sv
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_recover.sv
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_mcu2main_top.sv
${FUSA_DIR}/1.hang_prot/rtl/hang_prot_main2mcu_top.sv

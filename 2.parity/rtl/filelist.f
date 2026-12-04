// ============================================================================
// 2.parity RTL filelist -- parity/EDC (edc_top 聚合顶层, edc_core 单点监测)
// 用法: export FUSA_DIR=<fusa 代码根目录>; vcs -sverilog -f ${FUSA_DIR}/2.parity/rtl/filelist.f <TB> ...
// 依赖的公共单元 (-f common_modules/rtl/filelist.f) 已引用 (RTL 不依赖其它 IP; mbus 叶端口由集成方的 apb2mbus 驱动, 见 6.apb2mbus).
// ============================================================================

// ---- common_modules (嵌套引用其 filelist) ----
-f ${FUSA_DIR}/common_modules/rtl/filelist.f

// ---- 2.parity/rtl ----
${FUSA_DIR}/2.parity/rtl/nuclei300_edc_gen.sv
${FUSA_DIR}/2.parity/rtl/edc_site.sv
${FUSA_DIR}/2.parity/rtl/edc_gen.sv
${FUSA_DIR}/2.parity/rtl/edc_chk_req.sv
${FUSA_DIR}/2.parity/rtl/edc_chk_rsp.sv
${FUSA_DIR}/2.parity/rtl/edc_regfile.sv
${FUSA_DIR}/2.parity/rtl/edc_core.sv
${FUSA_DIR}/2.parity/rtl/edc_top.sv

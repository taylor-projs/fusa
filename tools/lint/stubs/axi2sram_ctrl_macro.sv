 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights reserved.
  */
// ============================================================================
// axi2sram_ctrl_macro — 综合性 lint 专用空壳 (tools/lint/syn_check.py)
//
//   行为模型 12.axi2sram_ctrl/rtl/axi2sram_ctrl_macro.sv 含不可综合的仿真
//   结构 (initial/随机上电/SEU 背门任务), 做"可综合性检查"时用本空壳替代:
//   参数与端口同行为模型逐一对应, 输出恒 0 —— 只为让上层完成 elaboration。
//   ASIC 流程里本模块由存储器编译器宏 + 封装替换。
//   改行为模型的端口/参数时必须同步改这里 (端口对不上 syn_check 会报
//   PINMISSING/PINCONNECTEMPTY, 所以不会静默漂移)。
// ============================================================================
module axi2sram_ctrl_macro #(
   parameter integer DEPTH    = 32768,
   parameter bit     RAND_INIT = 1'b0,
   parameter integer AW       = $clog2(DEPTH)
)(
   input  logic              clk,
   input  logic              csn,
   input  logic              wen,
   input  logic [AW-1:0]     addr,
   input  logic [265:0]      wdata,
   input  logic [31:0]       bw,
   input  logic              we_ecc,
   output logic [265:0]      rdata
);
   logic unused_ok;
   assign unused_ok = &{1'b0, clk, csn, wen, addr, wdata, bw, we_ecc};
   assign rdata     = 266'b0;
endmodule

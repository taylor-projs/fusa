 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights reserved.
  */
// ============================================================================
// audio_sram_macro — 综合性 lint 专用空壳 (tools/lint/syn_check.py)
//
//   行为模型 11.audio_sram/rtl/audio_sram_macro.sv 含不可综合的仿真结构,
//   做"可综合性检查"时用本空壳替代: 参数与端口同行为模型逐一对应, 输出
//   恒 0。ASIC 流程里本模块由存储器编译器宏替换。
// ============================================================================
module audio_sram_macro #(
   parameter integer DEPTH = 1024,
   parameter integer AW    = $clog2(DEPTH)
)(
   input  logic              clk,
   input  logic              cen,
   input  logic              wen,
   input  logic [AW-1:0]     addr,
   input  logic [32:0]       wdata,
   output logic [32:0]       rdata
);
   logic unused_ok;
   assign unused_ok = &{1'b0, clk, cen, wen, addr, wdata};
   assign rdata     = 33'b0;
endmodule

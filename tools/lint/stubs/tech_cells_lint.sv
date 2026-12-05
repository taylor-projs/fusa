 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights reserved.
  */
// ============================================================================
// tech_cells_lint — 工艺单元空壳, 综合性 lint 的 "工艺分支" 模式专用
// (tools/lint/syn_check.py --mode asic)
//
//   common_modules 的同步/复位同步单元各有两个实现分支 (define 选择):
//     +define+DG_SIM / +define+HW_VP  = 仿真分支 (行为 RTL)
//     都不定义 (+define+SAMSUNG_4LPP_6P25T) = ASIC 工艺分支 —— 例化工艺库
//     单元。工艺分支才是真正被物理综合的代码, 但仿真永远走不到它。
//   lint 的工艺分支模式用本文件的空壳顶替工艺单元, 让 ASIC 分支也能完成
//   elaboration, 从而检查它的端口连线/位宽。
//
//   端口名取自各单元源码里的例化; 真实单元的极性/位宽以工艺库手册为准
//   (本文件不做功能, 只做连通性与位宽)。
// ============================================================================
// sync_2dff 的 ASIC 分支: 每 bit 例化一个工艺库 2FF 同步宏
module macro_dsync (
   input  logic ck,
   input  logic clb,     // 异步低有效复位
   input  logic d,
   output logic o
);
   assign o = d & !clb;
endmodule

// sync_dff 的 ASIC 分支: 带异步复位 (R 高有效) + scan 的 DFF cell
module SDFFYRPQ2DRLV_D2_N_S6P25TSL_C54L04 (
   output logic Q,
   input  logic CK,
   input  logic D,
   input  logic R,
   input  logic SE,
   input  logic SI
);
   assign Q = (D & !SE) | (SI & SE);
endmodule

// sync_dff 的 ASIC 分支: 复位反相器 (低有效 -> 高有效)
module INV_D12_R2_S6P25TR_C54L04 (
   input  logic A,
   output logic Y
);
   assign Y = !A;
endmodule

// 同上, 第二套工艺角 (SAMSUNG_4LPP_7P94T 分支)
module SDFFYRPQ2DRLV_D2_N_S7P94TSL_C60L04 (
   output logic Q,
   input  logic CK,
   input  logic D,
   input  logic R,
   input  logic SE,
   input  logic SI
);
   assign Q = (D & !SE) | (SI & SE);
endmodule

module INV_D12_N_S7P94TR_C60L04 (
   input  logic A,
   output logic Y
);
   assign Y = !A;
endmodule

// fusa_rst_sync 的 ASIC 分支: 带 scan 旁路的复位同步宏
module reset_sync_w_bypass (
   input  logic resetn_in,
   input  logic clk_in,
   input  logic scan_bypass,
   output logic resetn_out
);
   assign resetn_out = scan_bypass ? resetn_in : 1'b1;
endmodule

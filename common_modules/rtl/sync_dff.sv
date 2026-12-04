// ============================================================================
// sync_dff (fusa 单一源 common_modules/rtl/, 2026-11-05 收编): 单级打拍 FF (标准例化单元)
//   用途: 同步链的延迟级 (如边沿检测的第三级) / 普通打拍对齐.
//   注意: 本单元不做亚稳态吸收 — 跨时钟域第一/二级请用 sync_2dff.
//   default reset value = 'b0
//
//   参数: WIDTH 位宽
//   需要非 0 复位值的信号 (如互补轨的 _n 位): 在本单元前后各异或一次空闲值
//   (进单元前异或、出来再异或), 不要给本单元加复位值参数.
//
// 两个实现分支 (define 选择; 本单元仿真宏为 HW_VP, sync_2dff / fusa_rst_sync
// 用 DG_SIM —— 仿真脚本两个宏都要带):
//   +define+HW_VP    仿真分支: 行为 RTL (复位 0).
//   (都不定义)       ASIC 后端分支: 按工艺库宏例化带异步复位的 DFF cell
//                    +define+SAMSUNG_4LPP_6P25T / +define+SAMSUNG_4LPP_7P94T
//                    (都没定义时 elaboration 报错, 防止空模块把 q 悬空).
// ============================================================================
module sync_dff #(
   parameter integer WIDTH              = 1
)(
   input  logic             clk,
   input  logic             rstn,
   input  logic [WIDTH-1:0] d,
   output logic [WIDTH-1:0] q
);

`ifdef HW_VP
   // ---------------- 仿真分支: 行为 RTL ----------------
   // (输出端口直接由时序进程驱动, 不设内部 q_r: 覆盖率对象与原实现一致)
   always @(posedge clk or negedge rstn) begin
      if (!rstn) begin
         q <= '0;
      end else begin
         q <= d;
      end
   end

`else
   // ---------------- ASIC 后端分支: 工艺库 DFF cell ----------------
   `ifdef SAMSUNG_4LPP_6P25T
      logic rst;
      INV_D12_R2_S6P25TR_C54L04 donttouch_INV (
         .A(rstn),
         .Y(rst )
      );
      //For FV check, and Will build 3-flop synchronizer
      genvar gi;
      generate for (gi = 0; gi < WIDTH; gi = gi + 1) begin : g_bit
      //SDFFRPQRLV_D2_N_S6P25TR_C54L04 donttouch_FF0(.SE(1'b0), .SI(1'b0), .D(d), .R(rst), .CK(ck), .Q(net_1));
      //SDFFRPQRLV_D2_N_S6P25TR_C54L04 donttouch_FF1(.SE(1'b0), .SI(1'b0), .D(net_1), .R(rst), .CK(ck), .Q(o));
      SDFFYRPQ2DRLV_D2_N_S6P25TSL_C54L04 donttouch_DSYNCFF (
         .Q (q[gi] ),
         .CK(clk   ),
         .D (d[gi] ),
         .R (rst   ),
         .SE(1'b0  ),
         .SI(1'b0  )
      );
      end
      endgenerate
   `elsif SAMSUNG_4LPP_7P94T
      logic rst;
      INV_D12_N_S7P94TR_C60L04 donttouch_INV (
         .A(rstn),
         .Y(rst )
      );
      //For FV check, and Will build 3-flop synchronizer
      genvar gi;
      generate for (gi = 0; gi < WIDTH; gi = gi + 1) begin : g_bit
      //SDFFRPQRLV_D2_N_S7P94TR_C60L04 donttouch_FF0(.SE(1'b0), .SI(1'b0), .D(d), .R(rst), .CK(ck), .Q(net_1));
      //SDFFRPQRLV_D2_N_S7P94TR_C60L04 donttouch_FF1(.SE(1'b0), .SI(1'b0), .D(net_1), .R(rst), .CK(ck), .Q(o));
      SDFFYRPQ2DRLV_D2_N_S7P94TSL_C60L04 donttouch_DSYNCFF (
         .Q (q[gi] ),
         .CK(clk   ),
         .D (d[gi] ),
         .R (rst   ),
         .SE(1'b0  ),
         .SI(1'b0  )
      );
      end
      endgenerate
   `else
      `error "sync_dff: define HW_VP (simulation) or SAMSUNG_4LPP_6P25T / SAMSUNG_4LPP_7P94T"
   `endif
`endif

endmodule

 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights reserved.
  */
// ============================================================================
// sync_2dff (fusa 单一源 common_modules/rtl/, 2026-11-05 收编): 两级/三级同步器 (跨时钟域电平/toggle 同步, 标准例化单元)
//   s1 吸收亚稳态, s2 (q) 提供一整拍解析时间后再扇出使用;
//   STAGES=3 额外再一级解析 (低频/高可靠场景), 链末端为 q. 复位值固定 0.
//
//   参数:
//     WIDTH   位宽 (整总线一次同步)
//     STAGES  2 (默认, 标准 2FF) | 3
//
//   设计约定 (永久方法): 模块内凡需要对异步信号做同步的, 一律例化本
//   单元 (不内联手写同步触发器链)。
//   本单元不再提供 RST_VAL 复位电平参数 (2026-12-02 退役, 复位值恒 0):
//   需要非 0 复位值的信号 (如互补轨的 _n 位) 在本单元前后各取反一次
//   (进同步器前取反、出来再取反, 移位链对取反线性, 逐拍等价)。
//
// 两个实现分支 (define 选择, 与 fusa_rst_sync 同约定; sync_dff 的仿真宏是 HW_VP):
//   +define+DG_SIM   仿真分支: 行为 RTL.
//   (都不定义)       ASIC 后端分支: 每 bit 例化一个工艺库 2FF 同步宏
//                    macro_dsync (异步低有效复位 clb); STAGES=3 在宏后
//                    再例化一级 sync_dff cell (同样用 cell 表征).
// ============================================================================
module sync_2dff #(
   parameter integer WIDTH              = 1,
   parameter integer STAGES             = 2
)(
   input  logic             clk,
   input  logic             rstn,
   input  logic [WIDTH-1:0] d,
   output logic [WIDTH-1:0] q
);

`ifdef DG_SIM
   // ---------------- 仿真分支 (DG_SIM): 行为 RTL ----------------
   logic [WIDTH-1:0] s1, s2, s3;
   always @(posedge clk or negedge rstn) begin
      if (!rstn) begin
         s1 <= '0;
         s2 <= '0;
         s3 <= '0;
      end else begin
         s1 <=  d;
         s2 <= s1;
         s3 <= s2;
      end
   end
   assign q = (STAGES == 3) ? s3 : s2;

`else
   // ---------------- ASIC 后端分支: 工艺库 2FF 同步宏 ----------------
   // 每 bit 例化一个 1-bit sync cell; 单元名/端口以工艺库手册为准
   genvar gi;
   logic [WIDTH-1:0] qs2_v;   // macro_dsync 输出 (2FF 链末端)
   generate for (gi = 0; gi < WIDTH; gi = gi + 1) begin : g_bit
      macro_dsync u_2dff_sync (
         .ck (clk      ),
         .clb(rstn     ),
         .d  (d[gi]    ),
         .o  (qs2_v[gi])
      );
   end endgenerate

   // STAGES=3: 第三拍同样用 sync_dff cell 表征 (工艺分支 = 同步 DFF cell)
   generate
      if (STAGES == 3) begin : g_s3
         logic [WIDTH-1:0] qs3_v;
         sync_dff #(.WIDTH(WIDTH)) u_s3_dff (
            .clk (clk   ),
            .rstn(rstn  ),
            .d   (qs2_v ),
            .q   (qs3_v )
         );
         assign q = qs3_v;
      end else begin : g_s2
         assign q = qs2_v;
      end
   endgenerate
`endif

endmodule

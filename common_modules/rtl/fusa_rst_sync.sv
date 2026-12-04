// ============================================================================
// fusa_rst_sync (fusa 单一源 common_modules/rtl/, 2026-11-05 收编; 2026-12-02 由
// rst_sync 更名): 复位同步器 (异步断言 / 同步释放, 标准例化单元), 固定 2 级
//   复位进来立即生效 (异步断言, 零延迟 - 复位入口语义); 释放经 2 级同步器
//   对齐 clk. 复位期间输出 0 (低有效), 释放后为 1.
//   scan_mode: DFT 旁路 — 1 时输出直接选原始 rstn (复位作为测试控制信号由
//   ATPG 经主输入直接可控, 不经同步器链).
//
// 两个实现分支 (define 选择, 与 sync_2dff 同约定; sync_dff 的仿真宏是 HW_VP):
//   +define+DG_SIM   仿真分支: 行为 RTL.
//   (都不定义)       ASIC 后端分支: 例化工艺库带 scan 旁路的复位同步宏
//                    reset_sync_w_bypass.
// ============================================================================
module fusa_rst_sync (
   input  logic clk      ,
   input  logic rstn     ,  // raw async active-low reset: assert = immediate
   input  logic scan_mode,  // DFT: 1 = sel raw rstn (bypass the sync chain)
   output logic rstn_s      // release synchronized to clk (2 FF)
);

`ifdef DG_SIM
   // ---------------- 仿真分支 (DG_SIM): 行为 RTL ----------------
   logic [1:0] sync_ff;
   integer     i;
   always @(posedge clk or negedge rstn) begin
      if (!rstn) begin
         for (i = 0; i < 2; i = i + 1) begin
            sync_ff[i] <= 1'b0;
         end
      end else begin
         for (i = 1; i > 0; i = i - 1) begin
            sync_ff[i] <= sync_ff[i-1];
         end
         sync_ff[0] <= 1'b1;
      end
   end
   assign rstn_s = scan_mode ? rstn : sync_ff[1];

`else
   // ---------------- ASIC 后端分支: 工艺库复位同步宏 ----------------
   reset_sync_w_bypass u_fusa_resetn_sync (
      .resetn_in   (rstn     ),
      .clk_in      (clk      ),
      .scan_bypass (scan_mode),
      .resetn_out  (rstn_s   )
   );
`endif

endmodule

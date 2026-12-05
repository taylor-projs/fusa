 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights are reserved.
  */
// ============================================================================
// tb_common_cells: common_modules 公共单元的单元测试台
//
//   DUT : u_reg_wrap         = reg_wrap      W=8, RESET=8'hA5
//         u_sync_2dff        = sync_2dff     WIDTH=8, STAGES=2
//         u_sync_2dff_3stage = sync_2dff     WIDTH=8, STAGES=3
//         u_sync_dff         = sync_dff      WIDTH=8
//         u_fusa_rst_sync    = fusa_rst_sync (复位同步, scan_mode 旁路)
//
//   T1  reg_wrap: 复位值 / 读写 (00, FF, 走 1 / 走 0 逐位穷举)
//   T2  reg_wrap 注错: 随写 (wr && key) / 无写 (key alone) -> flt 置位;
//       重写 + W1C 清除
//   T3  reg_wrap flt 双轨自愈: flt_q_n 被清 0 -> 失配 -> 自愈回置位
//   T4  sync_2dff (2 级 / 3 级) 与 sync_dff: 00 / FF / 走 1 / 走 0
//       图案打拍后对齐
//   T5  fusa_rst_sync: 复位释放 / scan_mode 旁路 (异步立即生效, 双向) /
//       撤 scan_mode 后功能返回
//
//   来历: 由 tb_reg_wrap_secded 演变 (2026-12-05)。reg_wrap_secded 单元已于
//   2026-11-27 有意删除, 其专用用例 (原 T1~T11) 随之移除; 其余公共单元的
//   用例 (原 T12) 原样保留 (激励序列与判定不变), 重排为 T1~T5。
//
//   force 坑判例 (全仓通用):
//     - 整成员 force, 不做位选 force (同成员多次位选 force 会打错位);
//     - 跨 posedge hold 再 release (release 永不 deposit, 露出过程
//       赋值的底层值)。
// ============================================================================
`timescale 1ns/1ps

module tb_common_cells;

   //--------------------------------------------------------------------------
   // 时钟 / 复位
   //--------------------------------------------------------------------------
   logic clk = 1'b0;
   logic rst_n = 1'b0;
   always #5 clk = ~clk;

   //--------------------------------------------------------------------------
   // reg_wrap (W=8)
   //--------------------------------------------------------------------------
   logic [7:0] cw_wdata = '0;
   logic       cw_wr = 1'b0;
   logic [7:0] cw_rdata;
   logic       cw_key = 1'b0;
   logic       cw_flt;
   logic       cw_w1c = 1'b0;

   reg_wrap #(
      .W    (8     ),
      .RESET(8'hA5 )
   ) u_reg_wrap (
      .clk         (clk     ),
      .rst_n       (rst_n   ),
      .wdata       (cw_wdata),
      .wr          (cw_wr   ),
      .rdata       (cw_rdata),
      .selftest_key(cw_key  ),
      .flt         (cw_flt  ),
      .flt_w1c     (cw_w1c  )
   );

   //--------------------------------------------------------------------------
   // 同步器: sync_2dff (2 级 / 3 级) 与 sync_dff
   //--------------------------------------------------------------------------
   logic [7:0] cell_d = '0;
   logic [7:0] cell_q2;
   logic [7:0] cell_q3;
   logic [7:0] cell_q1;

   sync_2dff #(
      .WIDTH (8    ),
      .STAGES(2    )
   ) u_sync_2dff (
      .clk (clk    ),
      .rstn(rst_n  ),
      .d   (cell_d ),
      .q   (cell_q2)
   );

   sync_2dff #(
      .WIDTH (8    ),
      .STAGES(3    )
   ) u_sync_2dff_3stage (
      .clk (clk    ),
      .rstn(rst_n  ),
      .d   (cell_d ),
      .q   (cell_q3)
   );

   sync_dff #(
      .WIDTH(8    )
   ) u_sync_dff (
      .clk (clk    ),
      .rstn(rst_n  ),
      .d   (cell_d ),
      .q   (cell_q1)
   );

   //--------------------------------------------------------------------------
   // 复位同步: fusa_rst_sync (scan_mode 由 TB 翻转, 规则 19)
   //--------------------------------------------------------------------------
   logic cell_scan_mode = 1'b0;
   logic cell_rstn_s;

   fusa_rst_sync u_fusa_rst_sync (
      .clk      (clk           ),
      .rstn     (rst_n         ),
      .scan_mode(cell_scan_mode),
      .rstn_s   (cell_rstn_s   )
   );

   //--------------------------------------------------------------------------
   integer errors = 0;

`ifdef FSDB
   initial begin
      $fsdbDumpfile("tb_common_cells.fsdb");
      $fsdbDumpvars(0, tb_common_cells, "+all");
   end
`endif

   //--------------------------------------------------------------------------
   // 检查任务
   //--------------------------------------------------------------------------
   task automatic chk32(input string       name,
                        input logic [31:0] got,
                        input logic [31:0] exp);
      begin
         if (got !== exp) begin
            errors = errors + 1;
            $display("[%0t] FAIL %s: got %h exp %h", $time, name, got, exp);
         end else begin
            $display("  PASS %s = %h", name, got);
         end
      end
   endtask

   task automatic chk1(input string name,
                       input logic  got,
                       input logic  exp);
      begin
         if (got !== exp) begin
            errors = errors + 1;
            $display("[%0t] FAIL %s: got %b exp %b", $time, name, got, exp);
         end else begin
            $display("  PASS %s = %b", name, got);
         end
      end
   endtask

   //--------------------------------------------------------------------------
   // 驱动任务 (negedge 驱动; automatic 防静态参数别名坑)
   //--------------------------------------------------------------------------
   task automatic settle(input int n);
      begin
         repeat (n) @(negedge clk);
      end
   endtask

   task automatic cw_write(input logic [7:0] d,
                           input bit         k);
      begin
         @(negedge clk);
         cw_wr    = 1'b1;
         cw_wdata = d;
         cw_key   = k;
         @(negedge clk);
         cw_wr  = 1'b0;
         cw_key = 1'b0;
      end
   endtask

   task automatic cw_clear();
      begin
         @(negedge clk);
         cw_w1c = 1'b1;
         @(negedge clk);
         cw_w1c = 1'b0;
         settle(2);
         chk1("T2 reg_wrap flt clear", cw_flt, 1'b0);
      end
   endtask

   task automatic cell_pattern(input logic [7:0] d);
      begin
         @(negedge clk);
         cell_d = d;
         repeat (4) @(negedge clk);
         chk32($sformatf("T4 sync2 %02h", d), {24'h0, cell_q2}, {24'h0, d});
         chk32($sformatf("T4 sync3 %02h", d), {24'h0, cell_q3}, {24'h0, d});
         chk32($sformatf("T4 sync1 %02h", d), {24'h0, cell_q1}, {24'h0, d});
      end
   endtask

   //--------------------------------------------------------------------------
   // 主流程
   //--------------------------------------------------------------------------
   initial begin
      repeat (5) @(negedge clk);
      rst_n = 1'b1;
      settle(2);

      //==== T1 reg_wrap: 复位值 / 读写 ====
      chk32("T1 reg_wrap reset", {24'h0, cw_rdata}, 32'h0000_00A5);
      chk1 ("T5 fusa_rst_sync released", cell_rstn_s, 1'b1);
      cw_write(8'h00, 1'b0);
      chk32("T1 reg_wrap write 00", {24'h0, cw_rdata}, 32'h0000_0000);
      cw_write(8'hFF, 1'b0);
      chk32("T1 reg_wrap write FF", {24'h0, cw_rdata}, 32'h0000_00FF);
      for (int i = 0; i < 8; i++) begin
         cw_write((8'h1 << i), 1'b0);
         chk32($sformatf("T1 reg_wrap walking1 %0d", i),
               {24'h0, cw_rdata}, {24'h0, (8'h1 << i)});
         cw_write(~(8'h1 << i), 1'b0);
         chk32($sformatf("T1 reg_wrap walking0 %0d", i),
               {24'h0, cw_rdata}, {24'h0, ~(8'h1 << i)});
      end

      //==== T2 reg_wrap 注错: 随写 / 无写 ====
      // Parity injection with write and key-alone both require a clean rewrite.
      cw_write(8'h3C, 1'b1);
      settle(1);
      chk1 ("T2 reg_wrap inject-with-write", cw_flt, 1'b1);
      cw_write(8'h3C, 1'b0);
      cw_clear();
      @(negedge clk);
      cw_key = 1'b1;
      @(negedge clk);
      cw_key = 1'b0;
      settle(1);
      chk1 ("T2 reg_wrap key-alone", cw_flt, 1'b1);
      cw_write(8'h3C, 1'b0);
      cw_clear();

      //==== T3 reg_wrap flt 双轨自愈 (SEU 清 0 -> 失配 -> 回置位) ====
      @(negedge clk);
      force u_reg_wrap.r.flt_q_n = 1'b0;
      settle(1);
      release u_reg_wrap.r.flt_q_n;
      chk1 ("T3 reg_wrap duplicate heal", cw_flt, 1'b1);
      cw_clear();

      //==== T4 sync_2dff (2 级 / 3 级) 与 sync_dff ====
      cell_pattern(8'h00);
      cell_pattern(8'hFF);
      for (int i = 0; i < 8; i++) begin
         cell_pattern(8'h1 << i);
         cell_pattern(~(8'h1 << i));
      end

      //==== T5 fusa_rst_sync: scan_mode 旁路 + 功能返回 ====
      // scan_mode=1 selects raw rstn immediately in both directions.
      @(negedge clk);
      cell_scan_mode = 1'b1;
      rst_n = 1'b0;
      #1;
      chk1 ("T5 fusa_rst_sync scan raw assert", cell_rstn_s, 1'b0);
      @(negedge clk);
      rst_n = 1'b1;
      #1;
      chk1 ("T5 fusa_rst_sync scan raw release", cell_rstn_s, 1'b1);
      repeat (3) @(negedge clk);
      cell_scan_mode = 1'b0;
      #1;
      chk1 ("T5 fusa_rst_sync functional return", cell_rstn_s, 1'b1);

      //==== 收尾 ====
      if (errors == 0) begin
         $display("TB PASS: all checks passed");
      end else begin
         $display("TB FAIL: %0d errors", errors);
      end
      $finish;
   end

endmodule

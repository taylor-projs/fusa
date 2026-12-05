 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights reserved.
  */
// ============================================================================
// tb_aon_ctrl: aon_ctrl_top 集成测试台 (单 apb_clk 域, APB3 从端)
//
//   T0  复位极性 + fusa_rst_sync scan_mode 旁路 (P0) + pready 零等待
//   T1  ID 读回
//   T2  L1/L2 cf_wr 捕获 err_code + 读回
//   T3  STA_CAP 粘滞 (置位优先) + W1C
//   T4  reg_wrap 奇偶注错 (force data_q 位翻) -> reg_par_fault 双轨 + STA_PAR
//   T5  STA_PAR W1C 清奇偶粘滞
//   T6  CFG_REGST REG_SELFTEST keyed 注错 (错 key 整写忽略)
//   T7  CFG_REGST PAR_SELFTEST "有 fault 无源" 签名
//   T8  地址范围守卫: 0x20 起的别名地址读 0 / 写忽略 (真实地址仍然有效)
// ============================================================================
`timescale 1ns/1ps

module tb_aon_ctrl;

   localparam integer ECW = 8;

   //--------------------------------------------------------------------------
   // 时钟 / 复位
   //--------------------------------------------------------------------------
   logic apb_clk = 1'b0;
   always #10 apb_clk = ~apb_clk;             // 50MHz

   logic npor      = 1'b0;                    // AON 上电复位 (裸异步, top 同步)
   logic scan_mode = 1'b0;                    // DFT: 复位同步器旁路

   //--------------------------------------------------------------------------
   // APB3 总线 (TB 驱动)
   //--------------------------------------------------------------------------
   logic [7:0]  apb_paddr   = 8'h0;
   logic        apb_psel    = 1'b0;
   logic        apb_penable  = 1'b0;
   logic        apb_pwrite  = 1'b0;
   logic [31:0] apb_pwdata  = 32'h0;
   logic [31:0] apb_prdata;
   logic        apb_pready;

   //--------------------------------------------------------------------------
   // FCHM 捕获输入 (TB 驱动, apb_clk 域)
   //--------------------------------------------------------------------------
   logic            l1_cf_wr = 1'b0;
   logic [ECW-1:0]  l1_err   = '0;
   logic            l2_cf_wr = 1'b0;
   logic [ECW-1:0]  l2_err   = '0;

   //--------------------------------------------------------------------------
   // ESM 双轨
   //--------------------------------------------------------------------------
   logic reg_par_fault, reg_par_fault_n;

   //--------------------------------------------------------------------------
   // DUT
   //--------------------------------------------------------------------------
   aon_ctrl_top #(
      .ECW(ECW),
      .IDX(0  )
   ) dut (
      .apb_clk         (apb_clk         ),
      .npor            (npor            ),
      .scan_mode       (scan_mode       ),
      .apb_paddr       (apb_paddr       ),
      .apb_psel        (apb_psel        ),
      .apb_penable     (apb_penable     ),
      .apb_pwrite      (apb_pwrite      ),
      .apb_pwdata      (apb_pwdata      ),
      .apb_prdata      (apb_prdata      ),
      .apb_pready      (apb_pready      ),
      .l1_fchm_cf_wr   (l1_cf_wr        ),
      .l1_fchm_err_code(l1_err          ),
      .l2_fchm_cf_wr   (l2_cf_wr        ),
      .l2_fchm_err_code(l2_err          ),
      .reg_par_fault   (reg_par_fault   ),
      .reg_par_fault_n (reg_par_fault_n )
   );

   //--------------------------------------------------------------------------
   // 错误统计 + ESM 双轨互补在线监视
   //--------------------------------------------------------------------------
   integer errors  = 0;
   integer rail_errs = 0;
   integer checks  = 0;
   logic   run_check = 1'b0;

   always @(posedge apb_clk) begin
      if (run_check && (reg_par_fault_n !== ~reg_par_fault)) begin
         rail_errs = rail_errs + 1;
         if (rail_errs <= 8) begin
            $display("[%0t] RAIL-FAIL: par %b/%b", $time, reg_par_fault, reg_par_fault_n);
         end
      end
   end

   //--------------------------------------------------------------------------
   // APB3 基本任务 (零等待: setup 拍 + access 拍)
   //--------------------------------------------------------------------------
   task automatic apb_wr(input logic [7:0] a, input logic [31:0] d);
      begin
         @(negedge apb_clk);
         apb_paddr  = a;
         apb_pwrite = 1'b1;
         apb_pwdata = d;
         apb_psel   = 1'b1;
         @(negedge apb_clk);
         apb_penable = 1'b1;
         @(negedge apb_clk);
         apb_penable = 1'b0;
         apb_psel    = 1'b0;
         apb_pwrite  = 1'b0;
      end
   endtask

   task automatic apb_rd(input logic [7:0] a, output logic [31:0] d);
      begin
         @(negedge apb_clk);
         apb_paddr  = a;
         apb_pwrite = 1'b0;
         apb_psel   = 1'b1;
         @(negedge apb_clk);
         apb_penable = 1'b1;
         @(negedge apb_clk);
         d = apb_prdata;
         apb_penable = 1'b0;
         apb_psel    = 1'b0;
      end
   endtask

   //--------------------------------------------------------------------------
   // 检查原语
   //--------------------------------------------------------------------------
   task automatic chk32(input string name, input logic [31:0] got, input logic [31:0] exp);
      begin
         checks = checks + 1;
         if (got !== exp) begin
            errors = errors + 1;
            $display("[%0t] FAIL %s: got %h exp %h", $time, name, got, exp);
         end else begin
            $display("  PASS %s = %h", name, got);
         end
      end
   endtask

   task automatic chk1(input string name, input logic got, input logic exp);
      begin
         checks = checks + 1;
         if (got !== exp) begin
            errors = errors + 1;
            $display("[%0t] FAIL %s: got %b exp %b", $time, name, got, exp);
         end else begin
            $display("  PASS %s = %b", name, got);
         end
      end
   endtask

   //--------------------------------------------------------------------------
   // 主流程
   //--------------------------------------------------------------------------
   logic [31:0] rd;

   initial begin
      // ---------------- T0: 复位极性 + scan 旁路 (全仓 P0 口径) ----------------
      // u_apb_rst (fusa_rst_sync): scan_mode=1 时 rstn_s 直选 npor (旁路同步链);
      // 正常模式释放经 2 级 FF —— npor 拉高后第 1 个 negedge 仍为 0, 第 2 个才为 1
      npor      = 1'b0;
      scan_mode = 1'b1;
      repeat (4) @(negedge apb_clk);
      chk1("T0 scan: rstn_s low in reset", dut.apb_rstn, 1'b0);
      npor = 1'b1;
      @(negedge apb_clk);
      chk1("T0 scan bypass release", dut.apb_rstn, 1'b1);
      npor      = 1'b0;                        // 回到正常模式重新复位
      scan_mode = 1'b0;
      repeat (4) @(negedge apb_clk);
      chk1("T0 normal: rstn_s low in reset", dut.apb_rstn, 1'b0);
      npor = 1'b1;
      @(negedge apb_clk);
      chk1("T0 normal: 1 clk after release still low", dut.apb_rstn, 1'b0);
      @(negedge apb_clk);
      chk1("T0 normal: 2 clk after release high", dut.apb_rstn, 1'b1);
      repeat (2) @(negedge apb_clk);
      run_check = 1'b1;

      // T0: pready 零等待
      $display("T0: reset + pready");
      chk1("pready zero-wait", apb_pready, 1'b1);

      // T1: ID
      $display("T1: ID");
      apb_rd(8'hFC, rd);
      chk32("ID", rd, 32'hA0C0_1000);

      // T2: 复位默认 + 捕获
      $display("T2: capture err_code");
      apb_rd(8'h00, rd);
      chk32("L1_ERR_CODE reset", rd, 32'h0);
      apb_rd(8'h04, rd);
      chk32("L2_ERR_CODE reset", rd, 32'h0);
      apb_rd(8'h08, rd);
      chk32("STA_CAP reset", rd, 32'h0);
      // L1 捕获: cf_wr 拍锁存 err_code
      @(negedge apb_clk);
      l1_cf_wr = 1'b1; l1_err = 8'h5A;
      @(negedge apb_clk);
      l1_cf_wr = 1'b0;
      apb_rd(8'h00, rd);
      chk32("L1_ERR_CODE captured", rd, 32'h0000_005A);
      // L2 捕获
      @(negedge apb_clk);
      l2_cf_wr = 1'b1; l2_err = 8'hA5;
      @(negedge apb_clk);
      l2_cf_wr = 1'b0;
      apb_rd(8'h04, rd);
      chk32("L2_ERR_CODE captured", rd, 32'h0000_00A5);
      apb_rd(8'h08, rd);
      chk32("STA_CAP both set", rd, 32'h3);
      chk1("reg_par_fault quiet", reg_par_fault, 1'b0);

      // T3: STA_CAP W1C
      $display("T3: STA_CAP W1C");
      apb_wr(8'h08, 32'h0000_0001);            // 清 L1_CAP
      apb_rd(8'h08, rd);
      chk32("STA_CAP L1 cleared", rd, 32'h2);
      apb_wr(8'h08, 32'h0000_0002);            // 清 L2_CAP
      apb_rd(8'h08, rd);
      chk32("STA_CAP all cleared", rd, 32'h0);

      // T4: reg_wrap 奇偶注错 (force data_q 位翻; 跨 posedge 会被 reg 捕获,
      // 故 release 后用 cf_wr 重写恢复正确奇偶, 再 W1C 清粘滞 flt)
      $display("T4: parity fault injection");
      force dut.u_aon_ctrl_regfile.u_l1_err.r.data_q[0] = 1'b1;
      repeat (2) @(negedge apb_clk);
      chk1("reg_par_fault raised", reg_par_fault, 1'b1);
      chk1("reg_par_fault_n rail", reg_par_fault_n, 1'b0);
      apb_rd(8'h0C, rd);
      chk32("STA_PAR PERR0", rd, 32'h0000_0005);
      release dut.u_aon_ctrl_regfile.u_l1_err.r.data_q[0];
      repeat (2) @(negedge apb_clk);
      // 恢复: cf_wr 重写 0 清掉注入的奇偶失配
      @(negedge apb_clk);
      l1_cf_wr = 1'b1; l1_err = 8'h00;
      @(negedge apb_clk);
      l1_cf_wr = 1'b0;

      // T5: STA_PAR W1C 清奇偶粘滞
      $display("T5: STA_PAR W1C");
      apb_wr(8'h0C, 32'h0000_0004);            // 清 PERR0 (组 0)
      apb_rd(8'h0C, rd);
      chk32("STA_PAR cleaned", rd, 32'h0000_0002);
      chk1("reg_par_fault cleared", reg_par_fault, 1'b0);

      // T6: CFG_REGST REG_SELFTEST keyed 注错 (组 0 -> L1_ERR_CODE)
      $display("T6: REG_SELFTEST");
      apb_wr(8'h10, 32'h0000_001A);            // key=1010 + [4]=1 + REGSEL=0
      apb_rd(8'h0C, rd);
      chk32("PERR0 fired", rd, 32'h0000_0005);
      chk1("reg_par_fault (regst)", reg_par_fault, 1'b1);
      // 错 key: 整写忽略
      apb_wr(8'h10, 32'h0000_001B);            // key=1011
      apb_rd(8'h0C, rd);
      chk32("wrong key silent", rd, 32'h0000_0005);
      // 恢复 + W1C
      @(negedge apb_clk);
      l1_cf_wr = 1'b1; l1_err = 8'h00;
      @(negedge apb_clk);
      l1_cf_wr = 1'b0;
      apb_wr(8'h0C, 32'h0000_0004);
      apb_rd(8'h0C, rd);
      chk32("PERR0 healed", rd, 32'h0000_0002);

      // T7: CFG_REGST PAR_SELFTEST "有 fault 无源" 签名
      $display("T7: PAR_SELFTEST");
      apb_wr(8'h10, 32'h0000_002A);            // key=1010 + [5]=1
      apb_rd(8'h0C, rd);
      chk32("PAR_FAULT signature", rd, 32'h0000_0001);
      chk1("reg_par_fault (par selftest)", reg_par_fault, 1'b1);
      apb_wr(8'h0C, 32'h0000_0001);            // 只清自测锁存 (bit0)
      apb_rd(8'h0C, rd);
      chk32("selftest latch cleared", rd, 32'h0000_0002);
      chk1("reg_par_fault cleared (par selftest)", reg_par_fault, 1'b0);

      // T8: 地址范围守卫 (2026-12-05) —— 旧译码只看 paddr[4:2], 0x20 起的地址
      // 别名到低地址寄存器: 别名写能清 STA_CAP / 清奇偶粘滞 / 带 key 触发自测
      // 注错, 别名读返回低地址寄存器。每一步都读回锁存状态判定 (不比瞬态),
      // 且先建立"守卫一旦失效读回值必然变化"的已知状态。
      $display("T8: address range guard");

      // ---- 阶段 A (无故障): 两路都捕获 -> STA_CAP=3; STA_PAR 干净 (读回 0x2) ----
      @(negedge apb_clk);
      l1_cf_wr = 1'b1; l1_err = 8'h11;
      @(negedge apb_clk);
      l1_cf_wr = 1'b0; l2_cf_wr = 1'b1; l2_err = 8'h22;
      @(negedge apb_clk);
      l2_cf_wr = 1'b0;
      apb_rd(8'h00, rd);
      chk32("T8 setup L1 code", rd, 32'h0000_0011);
      apb_rd(8'h04, rd);
      chk32("T8 setup L2 code", rd, 32'h0000_0022);
      apb_rd(8'h08, rd);
      chk32("T8 setup STA_CAP both", rd, 32'h3);
      apb_rd(8'h0C, rd);
      chk32("T8 setup STA_PAR clean", rd, 32'h2);

      // (1) 别名写 STA_CAP (0x28 / 0x68: paddr[7:5] != 0) 不得清粘滞
      apb_wr(8'h28, 32'h0000_0003);
      apb_rd(8'h08, rd);
      chk32("T8 alias 0x28 STA_CAP W1C ignored", rd, 32'h3);
      apb_wr(8'h68, 32'h0000_0003);
      apb_rd(8'h08, rd);
      chk32("T8 alias 0x68 STA_CAP W1C ignored", rd, 32'h3);

      // (2) 别名写 CFG_REGST (0x30 / 0x70 / 0xB0) 不得触发注错 —— 三个组都
      //     干净: REG_SELFTEST 没被挡住会点亮对应 PERR 位, PAR_SELFTEST 没被
      //     挡住会点亮 PAR_FAULT (bit0)
      apb_wr(8'h30, 32'h0000_011A);           // key + REG_SELFTEST + REGSEL=1 (L2)
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0x30 REG_SELFTEST ignored", rd, 32'h2);
      apb_wr(8'h70, 32'h0000_021A);           // key + REG_SELFTEST + REGSEL=2 (STA_CAP)
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0x70 REG_SELFTEST ignored", rd, 32'h2);
      apb_wr(8'hB0, 32'h0000_002A);           // key + PAR_SELFTEST
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0xB0 PAR_SELFTEST ignored", rd, 32'h2);
      chk1 ("T8 reg_par_fault quiet", reg_par_fault, 1'b0);

      // (3) 别名读 / 空洞读一律 0 (ID 仍正常译码)
      apb_rd(8'h20, rd);
      chk32("T8 alias read 0x20 (L1 mirror)", rd, 32'h0);
      apb_rd(8'h24, rd);
      chk32("T8 alias read 0x24 (L2 mirror)", rd, 32'h0);
      apb_rd(8'h2C, rd);
      chk32("T8 alias read 0x2C (STA_PAR mirror)", rd, 32'h0);
      apb_rd(8'h14, rd);
      chk32("T8 hole read 0x14", rd, 32'h0);
      apb_rd(8'hF8, rd);
      chk32("T8 hole read 0xF8", rd, 32'h0);
      apb_rd(8'hFC, rd);
      chk32("T8 ID still decoded", rd, 32'hA0C0_1000);

      // ---- 阶段 B (有粘滞, 用真实地址建立): 组 0 注错 -> STA_PAR=0x5 ----
      apb_wr(8'h10, 32'h0000_001A);           // key + REG_SELFTEST + REGSEL=0 (L1)
      apb_rd(8'h0C, rd);
      chk32("T8 setup PERR0 (real address)", rd, 32'h5);
      // 先恢复 L1 存储奇偶: 这时 PERR0 是"死"粘滞 (源已撤, W1C 能清)。
      // 不先恢复的话, 别名 W1C 即使清掉了下一拍又被活源置位, 检查就是空的。
      @(negedge apb_clk);
      l1_cf_wr = 1'b1; l1_err = 8'h33;
      @(negedge apb_clk);
      l1_cf_wr = 1'b0;
      apb_rd(8'h0C, rd);
      chk32("T8 PERR0 sticky after L1 rewrite", rd, 32'h5);

      // (4) 别名写 STA_PAR (0x2C / 0xAC) 不得清 PERR0
      apb_wr(8'h2C, 32'h0000_0004);
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0x2C PERR0 W1C ignored", rd, 32'h5);
      apb_wr(8'hAC, 32'h0000_0004);
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0xAC PERR0 W1C ignored", rd, 32'h5);
      chk1 ("T8 reg_par_fault still raised", reg_par_fault, 1'b1);
      // 真实地址: 清 PERR0
      apb_wr(8'h0C, 32'h0000_0004);
      apb_rd(8'h0C, rd);
      chk32("T8 real 0x0C W1C still works", rd, 32'h2);
      chk1 ("T8 reg_par_fault cleared", reg_par_fault, 1'b0);

      // ---- 阶段 C: 自测锁存 (真实地址 PAR_SELFTEST) -> STA_PAR=0x1 ----
      apb_wr(8'h10, 32'h0000_002A);
      apb_rd(8'h0C, rd);
      chk32("T8 setup selftest latch (real address)", rd, 32'h1);
      // (4b) 别名 W1C bit0 不得清自测锁存
      apb_wr(8'h6C, 32'h0000_0001);
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0x6C latch W1C ignored", rd, 32'h1);
      apb_wr(8'hCC, 32'h0000_0001);
      apb_rd(8'h0C, rd);
      chk32("T8 alias 0xCC latch W1C ignored", rd, 32'h1);
      // 真实地址: 清锁存
      apb_wr(8'h0C, 32'h0000_0001);
      apb_rd(8'h0C, rd);
      chk32("T8 real latch W1C still works", rd, 32'h2);
      chk1 ("T8 reg_par_fault cleared (latch)", reg_par_fault, 1'b0);

      // (5) 真实地址的 CFG_REGST / STA_CAP 仍然有效 (守卫没有挡住合法访问)
      apb_wr(8'h10, 32'h0000_011A);           // 真实地址: 组 1 注错
      apb_rd(8'h0C, rd);
      chk32("T8 real 0x10 REG_SELFTEST still works", rd, 32'h9);
      @(negedge apb_clk);
      l2_cf_wr = 1'b1; l2_err = 8'h44;        // 重写, 恢复 L2 存储奇偶
      @(negedge apb_clk);
      l2_cf_wr = 1'b0;
      apb_wr(8'h0C, 32'h0000_0008);           // 真实地址: 清 PERR1
      apb_rd(8'h0C, rd);
      chk32("T8 PERR1 healed", rd, 32'h2);
      apb_wr(8'h08, 32'h0000_0003);           // 真实地址: 清 STA_CAP
      apb_rd(8'h08, rd);
      chk32("T8 real 0x08 W1C still works", rd, 32'h0);

      // 收尾
      repeat (5) @(negedge apb_clk);
      chk1("rails clean all run", (rail_errs == 0), 1'b1);
      $display("==================================================");
      if ((errors == 0) && (rail_errs == 0)) begin
         $display("TB PASS: all checks passed (%0d checks, rails clean)", checks);
      end else begin
         $display("TB FAIL: %0d errors, %0d rail errors (%0d checks)",
                  errors, rail_errs, checks);
      end
      $display("==================================================");
      $finish;
   end

endmodule

 /*
  *  Copyright (c) 2018-2026 Nuclei System Technology, Inc.
  *  All rights reserved.
  */
// ============================================================================
// aon_ctrl_top: AON 域 L1/L2 FCHM 错误码捕获 IP — 集成顶层 (薄壳)
//
//   单时钟域 (apb_clk) APB3 从端。L1/L2 FCHM 在 cf_wr 有效拍把 err_code
//   锁存进 u_aon_ctrl_regfile 的奇偶保护只读状态寄存器, SW 经 APB3 读回,
//   捕获事件置粘滞 STA_CAP (W1C 清)。全部寄存器 / 奇偶 / 粘滞收编在
//   u_aon_ctrl_regfile 内, 本模块只剩端口壳 + 复位同步 + regfile 例化。
//
//   复位 (规则 26): npor (AON 上电复位, 异步低有效) 经 u_apb_rst
//   (fusa_rst_sync) 同步释放后给 regfile —— 复位同步收编在设计 top,
//   下层只吃同步后的复位。scan_mode 逐层拉到 top 旁路同步链 (规则 19 DFT)。
//   单时钟域, 只此一条复位通路 (无双域设计的引擎/寄存器面两条通路之分)。
//
//   ESM 双轨 (apb_clk 域): reg_par_fault/_n = 寄存器奇偶错 (PERR 组)。
// ============================================================================
module aon_ctrl_top #(
   parameter integer ECW = 8,     // err_code 位宽 (l1/l2 同宽)
   parameter integer IDX = 0      // 实例号
)(
   input  logic            apb_clk,      // APB 时钟 (单域)
   input  logic            npor,         // AON 上电复位, 异步低有效 (top 同步)
   input  logic            scan_mode,    // DFT: apb 域复位同步器旁路

   // ---------------- APB3 从端 ----------------
   input  logic [7:0]      apb_paddr,
   input  logic            apb_psel,
   input  logic            apb_penable,
   input  logic            apb_pwrite,
   input  logic [31:0]     apb_pwdata,
   output logic [31:0]     apb_prdata,
   output logic            apb_pready,

   // ---------------- L1/L2 FCHM 捕获输入 (apb_clk 域) ----------------
   input  logic            l1_fchm_cf_wr,
   input  logic [ECW-1:0]  l1_fchm_err_code,
   input  logic            l2_fchm_cf_wr,
   input  logic [ECW-1:0]  l2_fchm_err_code,

   // ---------------- ESM (寄存器奇偶, 双轨) ----------------
   output logic            reg_par_fault,
   output logic            reg_par_fault_n
);

   //--------------------------------------------------------------------------
   // apb 域复位同步 (规则 26): npor 同步到 apb_clk -> apb_rstn, 给 regfile。
   //   fusa_rst_sync: 异步断言 / 2 级同步释放, 复位期间输出 0 (规则 28)。
   //--------------------------------------------------------------------------
   logic apb_rstn;   // apb 域同步后复位 (fusa_rst_sync 输出, 给 regfile)

   fusa_rst_sync u_apb_rst (
      .clk      (apb_clk   ),
      .rstn     (npor      ),
      .scan_mode(scan_mode ),
      .rstn_s   (apb_rstn  )
   );

   //--------------------------------------------------------------------------
   // 捕获寄存器文件 (唯一模块: 存储 + 偶校验 + 捕获粘滞 + ID)
   //--------------------------------------------------------------------------
   aon_ctrl_regfile #(
      .ECW(ECW),
      .IDX(IDX)
   ) u_aon_ctrl_regfile (
      .apb_clk         (apb_clk         ),
      .apb_rstn        (apb_rstn        ),
      .apb_paddr       (apb_paddr       ),
      .apb_psel        (apb_psel        ),
      .apb_penable     (apb_penable     ),
      .apb_pwrite      (apb_pwrite      ),
      .apb_pwdata      (apb_pwdata      ),
      .apb_prdata      (apb_prdata      ),
      .apb_pready      (apb_pready      ),
      .l1_fchm_cf_wr   (l1_fchm_cf_wr   ),
      .l1_fchm_err_code(l1_fchm_err_code),
      .l2_fchm_cf_wr   (l2_fchm_cf_wr   ),
      .l2_fchm_err_code(l2_fchm_err_code),
      .reg_par_fault   (reg_par_fault   ),
      .reg_par_fault_n (reg_par_fault_n )
   );

endmodule

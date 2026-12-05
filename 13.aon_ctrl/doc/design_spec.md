# aon_ctrl 设计规格

## 1. 概述

`aon_ctrl` 是 AON (Always-On) 域的 L1/L2 FCHM (Fault Channel Monitor) 错误码
捕获 IP：单 `apb_clk` 时钟域的 APB3 从端寄存器面，**纯捕获状态面**（无配置
寄存器）。

- L1/L2 FCHM 在 `cf_wr` 有效拍把 `err_code` 锁存进各自只读状态寄存器。
- SW 经 APB3 读回捕获错误码；捕获事件置粘滞 `STA_CAP` 供 SW 轮询，W1C 清。
- 每个存储寄存器都是 `reg_wrap` 实例（存储 + 偶校验 + 自带粘滞 flt），奇偶
  故障聚合为 `reg_par_fault/_n` 双轨送 ESM。

## 2. 架构

| 模块 | 说明 |
|---|---|
| `aon_ctrl_top` | 集成顶层（薄壳）：APB3 从端 + FCHM 捕获输入 + ESM 双轨；复位同步 `u_apb_rst` + regfile 例化 |
| `aon_ctrl_regfile` | 寄存器文件：APB3 译码 + 捕获 + 奇偶保护（`reg_wrap`）+ ID |

单时钟域（`apb_clk`），无 CDC。公共单元 `reg_wrap` / `fusa_rst_sync` 引用
`common_modules/rtl/` 单一源（规则 21），经 `rtl/filelist.f` 嵌套引用。

### 2.1 端口

| 端口 | 方向 | 说明 |
|---|---|---|
| `apb_clk` | in | APB 时钟（单域） |
| `npor` | in | AON 上电复位，异步低有效；在 IP 内不直接使用，由 top 同步后下发（§6） |
| `scan_mode` | in | DFT：复位同步器旁路（规则 19，逐层拉到 top） |
| `apb_paddr[7:0]` / `apb_psel` / `apb_penable` / `apb_pwrite` / `apb_pwdata[31:0]` | in | APB3 从端 |
| `apb_prdata[31:0]` / `apb_pready` | out | APB3 从端，零等待（`pready` 恒 1） |
| `l1_fchm_cf_wr` / `l1_fchm_err_code[ECW-1:0]` | in | L1 FCHM 捕获输入 |
| `l2_fchm_cf_wr` / `l2_fchm_err_code[ECW-1:0]` | in | L2 FCHM 捕获输入 |
| `reg_par_fault` / `reg_par_fault_n` | out | 寄存器奇偶错双轨（ESM） |

参数：`ECW` = 8（err_code 位宽，l1/l2 同宽）、`IDX` = 0（实例号，ID 低字节）。

## 3. 寄存器地图

APB3，`paddr[7:0]`，32bit，零等待（`pready=1`）。

**合法地址 = 0x00–0x10 与 0xFC；其余偏移（0x14–0xF8）读 0、写忽略。** 范围检查
`range_ok = (paddr[7:2] <= 4) || id_sel` 连 `paddr[7:5]` 一起看（2026-12-05 修：
此前只取 `paddr[4:2]`，0x20 起的偏移会镜像到低地址寄存器 —— 别名写能清 `STA_CAP`、
清奇偶粘滞、带 key 触发自测注错）。读译码与三条写通路（`STA_CAP` W1C / `STA_PAR`
W1C / `CFG_REGST`）都带 `range_ok`。

| 偏移 | 名称 | 类型 | 字段 |
|---|---|---|---|
| 0x00 | `L1_ERR_CODE` | RO | `[ECW-1:0]` L1 FCHM 捕获错误码（`cf_wr` 拍锁存） |
| 0x04 | `L2_ERR_CODE` | RO | `[ECW-1:0]` L2 FCHM 捕获错误码 |
| 0x08 | `STA_CAP` | RW1C | `[0]` L1_CAP / `[1]` L2_CAP 捕获粘滞（置位优先） |
| 0x0C | `STA_PAR` | RW1C/R | `[1:0]` PAR_FAULT_N/PAR_FAULT（写 1 只清自测锁存）/ `[4:2]` PERR2..PERR0（W1C，bit=2+组号） |
| 0x10 | `CFG_REGST` | W(带key) | `[3:0]` key=1010 / `[4]` REG_SELFTEST / `[5]` PAR_SELFTEST / `[11:8]` REGSEL（读回 0） |
| 0xFC | `ID` | RO | `32'hA0C0_1000 | IDX` |

## 4. 捕获语义

`cf_wr` 是 FCHM 侧的写使能脉冲：`cf_wr == 1` 的 `apb_clk` 拍，`err_code` 被
锁存进对应 `L*_ERR_CODE` 的 `reg_wrap`，同时置 `STA_CAP` 对应粘滞位。

- `L*_ERR_CODE` 只读（SW 无写路径，仅 FCHM 捕获写）。
- `STA_CAP` 置位优先于 W1C（同拍捕获事件压 W1C 清）。

## 5. 奇偶保护（FuSa）

| PERR 组号 | STA_PAR bit | 寄存器 |
|---|---|---|
| 0 | `[2]` | `L1_ERR_CODE`（`u_l1_err`） |
| 1 | `[3]` | `L2_ERR_CODE`（`u_l2_err`） |
| 2 | `[4]` | `STA_CAP`（`u_cap`） |

`PAR_FAULT = PERR0 | PERR1 | PERR2 | 自测锁存`，作为 `reg_par_fault/_n` 双轨
输出。每个 `reg_wrap` 的 `flt` 是粘滞电平（存储偶校验失配即置位），`STA_PAR`
组位 W1C 清对应 `flt`。`reg_wrap` 自带反相副本（flt_q_n），SEU 清 0 自愈回
SET（规则 11/12 家族标准）。

## 5.1 自测注错（CFG_REGST，规则 25）

`CFG_REGST`（写带 key=1010，读回 0）提供两条注错通路：

- **REG_SELFTEST**（`[4]=1` + `REGSEL` 选组）：对选中组（0=L1 / 1=L2 / 2=STA_CAP）
  的 `reg_wrap` 注入校验错（`selftest_key` 翻奇偶位，数据不破坏）→ 点亮对应
  PERR 组位 → 经 粘滞→`reg_par_fault` 出 ESM，W1C 清。
- **PAR_SELFTEST**（`[5]=1`）：只置自测锁存（Q/Q_n，heal-to-SET），产生
  "有 fault 无源" 签名（`STA_PAR[0]=1` 但无 PERR 组位），`STA_PAR` bit0 W1C 清。

## 6. 复位

`npor` 是 AON 上电复位，异步低有效，**在 IP 内不直接使用**。top 的 `u_apb_rst`
（`fusa_rst_sync`，规则 19 / 26）把它同步到 `apb_clk`：异步断言、2 级同步释放，
复位期间输出 0（规则 28）；同步后的 `apb_rstn` 下发给 regfile，regfile 内不再
例化复位同步单元。`scan_mode = 1` 时旁路同步链（`npor` 原样直通，断言与释放
都立即生效），供 DFT 使用。

复位后：`L*_ERR_CODE = 0`、`STA_CAP = 0`、奇偶故障与自测锁存清 0。

单时钟域只有这一条复位通路（没有双域设计"引擎 / 寄存器面"两条通路之分）；
本设计不在 mbus 上，不适用规则 26 对 `mbus_rstn` 的免同步豁免。

## 7. ESM 输出

| 信号 | 域 | 语义 |
|---|---|---|
| `reg_par_fault/_n` | `apb_clk` | 寄存器奇偶错双轨（`\|PERR` 或自测锁存），ESM 侧逐拍互补校验 |

## 8. 验证

`sim/run_vcs.sh`（VM，VCS + Verdi）：编译后先过 `tools/lint` 三道门禁（VCS 编译
日志 lint / 规则型可综合性 / Verilator），再跑 `tb_aon_ctrl`，结果自检。

| 用例 | 内容 |
|---|---|
| T0 | 复位极性；`fusa_rst_sync` 的 `scan_mode` 旁路（断言/释放立即生效）与正常模式 2 拍释放；`pready` 零等待 |
| T1 | ID 读回 |
| T2 | L1 / L2 `cf_wr` 捕获 `err_code` + 读回；`STA_CAP` 置位 |
| T3 | `STA_CAP` 粘滞 + W1C |
| T4 | `reg_wrap` 奇偶注错 → `reg_par_fault` 双轨 + `STA_PAR` PERR0；重写 + W1C 恢复 |
| T5 | `STA_PAR` W1C 清粘滞 |
| T6 | `CFG_REGST` REG_SELFTEST keyed 注错；错 key 整写忽略 |
| T7 | `CFG_REGST` PAR_SELFTEST "有 fault 无源" 签名 |
| T8 | 地址范围守卫（§3）：别名地址读 0；`STA_CAP` W1C / PERR 与自测锁存的 W1C / REG_SELFTEST / PAR_SELFTEST 的别名写全部忽略；真实地址仍然有效 |

现状（2026-12-05）：**61 checks 全过**，ESM 双轨全程互补。T8 经变异检查：读译码、
`STA_CAP` W1C、`STA_PAR` W1C、`CFG_REGST` 四处守卫逐个拆掉，均有对应用例失败
（不是空检查）。

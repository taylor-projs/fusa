# FuSa IP 用户指南 (fusa_ip_user_guide)

> **生成**: 2026-11-07; 2026-11-08 复核刷新 (dup_ctrl v3 双域 regfile / parity 与 ia 两级独立 IP 架构 + 聚合器 / rpar 读回程奇偶叶端契约); 2026-11-25 增补 audio_sram / axi2sram_ctrl / aon_ctrl; **2026-11-30 对照仓库现状刷新: 删除仓内已不存在的设计 (5.esm 整章 / common_modules 的 reg_wrap_secded / 附录中不存在的 10.tmp、covx.py、空目录 7.l1_fchm), 章号顺延重排, 附录 A 补 14.sysctrl**; **2026-12-04 对照仓库现状刷新**: 五个 mbus 叶端 (hang_prot / ia_bus_timeout / dup_ctrl / audio_sram / axi2sram_ctrl) 的偏移译码修复 (范围检查改比 `addr[7:2]`, 高位偏移不再镜像低地址寄存器 —— 见"通用约定·偏移译码"与各章寄存器节); 第 11 章 axi2sram_ctrl 按 RTL v4.2~v4.6 重写 (上电默认 BYPASS / 硬件不再自动扫片 / ECC 使能 4bit 码字 + INIT_REQ / 新端口 `oc_sram_rdy_o` / CFG_INJ 读回修复); 第 12 章补 aon_ctrl 的译码现状注记; 同日 `mcu_sram_wrapper` 的注错掩码为综合性改写 (`$clog2(pos)` → 常量循环, 接口/寄存器不变); 同日**全仓综合 lint 清理** (第 1/2/3/4/7 章各一处 RTL: 端口位宽不匹配 / 无位宽常数 / 重复端口声明, 逻辑函数与接口均不变, 见"通用约定·可综合性")。18 个模块的端口/参数名与 10 个 regfile 头注释的寄存器表已用脚本按名称对照 RTL, 除新增端口外无其它漂移 (位宽/位域未逐项核对)**; **2026-12-05 刷新**: 第 12 章 aon_ctrl 落实复位同步 (top `u_apb_rst`, 新端口 `scan_mode`) 并修复偏移译码 (越界读 0、写忽略); 第 11 章 axi2sram_ctrl 补 WRAP 拍地址改写 (门禁查出, 功能等价); "通用约定·可综合性"补 `tools/lint` 三道门禁**。内容为 fusa 仓库 11 个交付 RTL IP + common_modules 公共单元的汇总快照。
> **权威性**: 参数/端口以各 IP RTL 端口声明为准, 寄存器以各 regfile RTL 为准; 本文档与源冲突时以源为准。首次汇总发现的各设计 doc/ 过期点共 16 处 (原 18 处中 2 处属已删除的 esm 设计, 随之移除), 已全部按 RTL 修正正文, 清单见附录 B。
> **章节结构**: 按 IP (目录名) 逐章统计, 每章 = 概述 / 参数 / IO 接口 / 寄存器 / 信息来源 五节。

## 总览

| 章 | 目录 | 顶层模块 | 配置总线 | 功能一句话 |
|----|------|----------|----------|------------|
| 1 | 1.hang_prot | `hang_prot_mcu2main_top` / `hang_prot_main2mcu_top` (两个单向顶层; v3.5 起 `hang_prot_top` 壳层已并入 mcu2main) | mbus leaf | AXI4 互连挂死检测与自动恢复 (SLVERR dummy 排空; 出向自动恢复 + 入向隔离/QSR) |
| 2 | 2.parity | `edc_core` (×N, 单 AXI 口旁路) + `edc_top` (聚合器) | mbus leaf | NIC 每条 AXI4 端口的旁路 EDC 监控 (SIDE 定 GEN/CHK 角色) + per-core fault/rail 聚合 |
| 3 | 3.ia_bus_timeout | `ia_bus_timeo_core` (×N, 单口) + `ia_bus_timeo_top` (聚合器) | mbus leaf | AXI 握手 req2accept/req2resp 超时监视 (只观测) + per-core fault/rail 聚合 |
| 4 | 5.cmm | `cmm_top` | mbus leaf | N_DUT 路时钟监视 (窗口比值计数, FAIL_FREQ/DEAD) |
| 5 | 6.apb2mbus | `apb2mbus` | APB3 从端 / mbus 主端 | APB↔mbus CDC 桥 (MCP 直采 + drain; 0xFF 本地诊断面 ID/STA_EVT/CFG_INJ, 事件粘滞电平双轨送 fchm) |
| 6 | 8.reset_checker | `reset_checker_top` | mbus leaf | POR 复位双轨 (p/m) 一致性检查 + 32 拍滤波 |
| 7 | 9.int_prot | `int_prot_top` | mbus leaf | NUM_INT 对互补中断 (spi/spi_chk) 数量/时间失配检测 |
| 8 | 10.dup_ctrl | `dup_ctrl_top` | mbus leaf | DCLS err 捕获粘滞 + 故障注入 (FI) 寄存器化 (v3 双域 regfile) |
| 9 | common_modules | 4 个叶单元 | — | 全仓单一源: 同步器 / 复位同步器 / 寄存器保护 wrap |
| 10 | 11.audio_sram | `audio_sram_top` | mbus leaf | 音频 32bit SRAM (33,32) 奇偶包封 (只检不纠 + 地址折入错行检出) |
| 11 | 12.axi2sram_ctrl | `axi2sram_ctrl_top` | mbus leaf | AXI4 256bit 从端 SRAM 控制器 ((266,256) 单码字 ECC + 数据面防护 + 运行时 ECC/BYPASS, 扫片仅由软件触发)) |
| 12 | 13.aon_ctrl | `aon_ctrl_top` | APB3 从端 | AON 域 L1/L2 FCHM 错误码捕获 (纯捕获状态面) |

## 目录

- 1. 1.hang_prot — hang_prot
- 2. 2.parity — parity/edc
- 3. 3.ia_bus_timeout — ia_bus_timeo
- 4. 5.cmm — cmm
- 5. 6.apb2mbus — apb2mbus
- 6. 8.reset_checker — reset_checker
- 7. 9.int_prot — int_prot
- 8. 10.dup_ctrl — dup_ctrl
- 9. common_modules — 公共基础单元
- 10. 11.audio_sram — audio_sram
- 11. 12.axi2sram_ctrl — axi2sram_ctrl
- 12. 13.aon_ctrl — aon_ctrl
- 附录 A. 仓库内非交付 RTL 的目录与工具
- 附录 B. 本次汇总发现的 RTL/文档不一致清单

## 通用约定 (各 IP 共性, 逐章不再重复展开)

**mbus 叶端协议** (hang_prot / parity / ia / cmm / reset_checker / int_prot / dup_ctrl 的配置面; apb2mbus 为其 APB 桥):

- 接口信号: `ce`(单拍命令使能) / `wr` / `addr[15:0]`(`[15:8]`=实例号 IDX, `[7:0]`=字节偏移) / `wdata[31:0]` / `par` / `rdata[31:0]`(组合返回, 零等待) / `rpar`(读回程偶校验, 见下)。
- **无 wait/error 通道**: 非对齐、越界、写只读、错实例访问一律静默丢弃 (读回 0), SW bug 靠状态位发现。
- **偏移译码 (2026-12-03 修复)**: 合法偏移 = 各 IP 寄存器总表所列 + ID 0xFC, **其余一律为保留空洞 (读 0 / 写忽略 / 不发起 CDC 命令)**。hang_prot / ia_bus_timeout / dup_ctrl / audio_sram / axi2sram_ctrl 五个 regfile 的范围检查此前只比 `wsel` (`addr[5:2]`; axi2sram 为 `addr[6:2]`), 高位偏移线不参与译码 —— 0x40 / 0x80 / 0xC0 (axi2sram 仅 0x80) 起的偏移会**镜像**到低地址寄存器 (地址线单点翻转可把本应落空洞的访问变成对真实寄存器的写); 现统一为 `range_ok = (addr[7:2] <= 末寄存器偏移>>2) || id_sel`。空洞范围: hang_prot 0x34..0xFB / ia_bus_timeout 0x2C..0xFB / dup_ctrl 与 audio_sram 0x24..0xFB / axi2sram_ctrl 0x40..0xFB。cmm / reset_checker / int_prot 本就按完整 `addr[7:0]` 精确比较、edc 按 `addr[7:2]` 全量 + 范围判断, 无此问题; 13.aon_ctrl (APB3) 为同类结构, 尚未修改 (见第 12 章)。
- **命令在途奇偶** `par = ^{addr, wr, wdata}`: 每条命令 ce 拍检查 (与实例译码无关); 失配 = APB→mbus 通路在途 1bit 损坏, fail-safe: 写不落任何寄存器 + 读驱 0 + 锁 PERR_CMD。
- **读回程奇偶** `rpar = ^rdata` (2026-11-08 全仓叶端契约): 叶端**无条件组合驱动** (不做选中/命令门控; 未选中或坏命令时 rdata=0 → rpar=0, 集成侧 OR 网合并天然成立); apb2mbus 桥读命令完成拍比对, 失配 = mbus→APB 回程在途 1bit 损坏 → 该笔 pslverr + `rpar_flt` 粘滞电平双轨送 fchm (2026-11-10 改粘滞, W1C 清)。双翻转 (数据+奇偶同时) 为 parity 极限, 属文档化残余风险。
- **可综合性 (2026-12-04 全仓 lint 清理后)**: VCS 对"端口位宽不匹配 / 连续赋值位宽不匹配 / 标识符重复声明"只给编译告警 (`PCWM` / `CAWM` / `IPDW`), 严格的综合/lint 流程当错误报。已清理: `edc_top` 与 `ia_bus_timeo_top` 的 sticky 次态信号 `sta_*_w` (原 `[NUM_CORE-1:0]` 对 32 位 wrap 端口, SoC 物理综合报错)、`fifo_sync.v` 与 `cmm_regfile.sv` 的无位宽常数、`int_prot_core` 与 `hang_prot_bdry_in` 的重复端口声明、`mcu_sram_wrapper` 的 `$clog2(pos)`。改 RTL 后建议用 `vcs +lint=all` 做一次编译期全量复查 (开 `+lint=all` 后诊断以 `Lint-[TAG]` 前缀输出)。**门禁 (2026-12-05)**: 上述检查已内建到各仓 `sim/run_vcs.sh` —— 每次编译后自动过 `tools/lint` 三道门禁 (VCS 编译日志 lint: 端口/赋值位宽、重复声明、隐式线、未连引脚 / 规则型可综合性: 非常量 `$clog2`、延时、initial、变量除数等 / Verilator 综合视角: 推演锁存、位宽截断), 任一失败即停、不进仿真; 13.aon_ctrl 与 common_modules 也已接入。门禁建立当天又查出并修掉 axi2sram_ctrl 的 WRAP 地址 `% c` (可变除数 → 按位与) 与 `row_a` 缺默认赋值 (推演锁存)。**同步各仓到 VM 时须带上 `tools/` 目录** (缺了会明确报错停下); 用法、豁免规则与局限见 `tools/lint/README.md`。注意它不能替代真正的综合签核: 工艺映射、时序、SoC 顶层集成处的端口/参数匹配仍要在综合流程里查。
- **CDC 写纪律**: 跨域配置写经 toggle 握手 (req_t/req_edge/ack_t); 写前轮询 CFG_BUSY == 0, busy 时到达的写被丢弃并置 WR_DROPPED (fail-visible)。
- **双域寄存器面标准** (rtl-coding-style 规则 23, 样板 `3.ia_bus_timeo_regfile` / `2.parity/edc_regfile` / `10.dup_ctrl/rtl/dup_ctrl_regfile` v3): 凡模块带第二时钟域, regfile 是唯一双域模块 (全部 CDC 收编, top 除复位同步外只剩端口壳); 每个寄存器都是所在域的 reg_wrap (SW 直写面 = mbus 域 image, 功能消费面 = 功能域 shadow, 状态/sticky 放信号源所在域); 一次合法写两域同施 (image 当拍 + 影子经握手); 在途保护 = 写锁存奇偶 lane + 命令奇偶 W=1 wrap; 影子侧对 key/码字复检 (双门); 复位同步见下条规则 26。
- **复位同步标准** (rtl-coding-style 规则 26): 复位同步一律收编在设计 top, 下层 regfile/core/macro 不再自行例化 `fusa_rst_sync` (`scan_mode` 在 top 旁路)。有独立功能域裸复位的 IP 采用**双 `fusa_rst_sync`**: 功能域裸复位同步后给 core/macro/checker 引擎, `mbus_rstn` 同步到功能域时钟后专门给 regfile 非 mbus 域; 因此功能域单独复位只重启引擎, regfile 配置影子与 sticky 故障保留, sticky 须 W1C 才清 (`mbus_rstn` 全局复位除外)。双路实例为 `1.hang_prot` (`u_aclk_rst`/`u_aclk_reg_rst`)、`2.parity` (`u_axi_rst`/`u_mod_rst`)、`3.ia_bus_timeout` (`u_axi_rst`/`u_axi_reg_rst`)、`11.audio_sram` (`u_sram_rst`/`u_sram_reg_rst`)、`12.axi2sram_ctrl` (`u_axi_rst`/`u_axi_reg_rst`)。`5.cmm`/`10.dup_ctrl` 已删除独立 ref/mod 复位端口, 分别由 `mbus_rstn`/`rstn` 单源经 top 一路 `fusa_rst_sync` 供给功能域 regfile (cmm 还统一复位 core FSM)。

**house 寄存器惯例** (各 IP 布局不同但遵守同一惯例):

- `STA_PAR` 固定段**倒数第 3**, 静息读 `0x2` (仅 `[1] PAR_FAULT_N`=1); `[0]` PAR_FAULT 电平 = 全部 PERR ∨ 自检锁存, `PERR` 位 = 2+组号, W1C。
- `CFG_REGST` 固定段**倒数第 2**, house key `wdata[3:0] = 4'b1010`; `[4]` REG_SELFTEST (REGSEL 选组注入奇偶错) / `[5]` PAR_SELFTEST (无源注入, ESM 服务签名) / `[11:8]` REGSEL; 写恒 0。
- `ID` **殿后 0xFC**。
- W1C 恒 CPU 优先于并发置位; 故障源仍存活时清后下一拍重置 ("清不掉 = 故障持续")。
- 4bit 编码使能 (1111 开 / 0000 关): 写侧非法码整写拒绝; 读侧 d=4 最近邻纠 1bit 写回, 平局按默认方向 (功能使能开 = fail-visible, 注错使能关 = fail-safe)。
- **双轨输出**: 各 IP 的 FuSa 事件一律 `xxx` / `xxx_n` 互补双轨送 ESM, ESM 侧校验互补 (失配 = 汇聚通路自身故障)。
- **ESM 三轨统一契约** (2026-11-13, rtl-coding-style 规则 25): 监控类 IP 一律输出三对双轨, 全仓同名同义:
  - `esm_err` = **监控职责错误** —— 被监控对象真实出错 (总线超时/挂死/SPI 协议失配/DCLS 失配/ECC 数据错/时钟偏移; 含"有机"判别位, 注错期间屏蔽), 源在 `STA_ERR` 逐位粘滞 (W1C);
  - `esm_fault` = **监视器自身完整性故障** —— 计数器 Q/Q_n 失配 (cnt_fault)、在途命令奇偶 (PERR_CMD/在途锁存 lane)、忙丢 WR_DROPPED、监视器 FSM 非法态/影子失配, 源在 `STA_FAULT` (或其原生状态寄存器) 粘滞可查;
  - `reg_par_fault` = **寄存器面奇偶** —— 仅存储型寄存器 PERR 组 (在途命令奇偶位保留在 STA_PAR 供诊断, 但事件聚合走 esm_fault);
  - 注错一律 **keyed 源级注入**: 点亮对应 status 位、经同一 粘滞→轨 逻辑出 ESM (禁止裸轨 OR; 聚合器的 PATH_SELFTEST 0x28 为例外 —— 通路连通性测试, 掩码可读回即溯源), 严重级 (中断/fatal) 由 ESM 通道映射 G1/G2 决定, 不由轨名承载。
  - 2026-11-13 落地: int_prot (新 STA_FAULT 0x1C + PERR6 组)、dup_ctrl (新 STA_FAULT 0x20)、audio_sram/axi2sram (CNT_DUP 迁 fault 面 / PERR_ORG/DERR_ORG 迁 err 面 + STA_FAULT 源查询面 + FLT_SELFTEST)、cmm (在途自 reg_par_fault 剥离入 esm_fault)、hang_prot/cmm/reset_checker 端口改名 (err_event/fu_fault/cmm_err/cmm_fu/rst_por_n_err/rchk_par_fault → esm_err/esm_fault/reg_par_fault)。reset_checker 暂无 esm_fault 轨 (无自身故障检测机制, 文档化)。
  - 2026-11-16 二轮补漏 (parity/ia/hang 在途剥离): edc_regfile (PERR13/14 事件 → esm_fault)、edc_top 与 ia_bus_timeo_top 聚合器 (自体 cmd_r → esm_fault)、ia_bus_timeo_regfile (PERR9 lane + PERR10 cmd_r → esm_fault)、hang_prot (PERR9/PERR10 → regfile iflt_lvl 经 2FF 折入 top esm_fault, 三 top 同款)。诊断位全部保留, reg_par_fault 全仓纯寄存器面。

---

## 1. 1.hang_prot — hang_prot (mcu↔main 总线挂死检测与恢复)

### 1.1 概述

hang_prot 是 AXI4 互连超时监视与恢复单元（参考 TI Hercules RM57Lx TRM SPNU562A ch.3 SCM / ch.4.3.5）：内联在单 master 通路上（单元拥有通路，m 侧=从机口、s 侧=主机口），监视器观察恢复 shim 的 m 侧握手，地址相（req2accept）/数据相（req2resp）超时即置粘滞 `esm_err`，其上升沿触发恢复流程——shim 阻断新请求、吸收迟到响应、以带正确原始 id、LEN 精确的 SLVERR dummy 响应退休全部在途事务，账本（rd/wr otd + skid 槽）清零后自动退回直通；SW 只需 W1C 状态位（+可选 TO_CLR），后续处置由 ESM 决定。配置面为 mbus leaf（单拍 `ce`、零等待、命令奇偶 `par`、字对齐），数据面为 AXI4（`m_*` / `s_*` 两组五通道）。顶层为两个单向单元：出向 `hang_prot_mcu2main_top.sv`（岛→main，自动恢复）、入向 `hang_prot_main2mcu_top.sv`（main→岛，隔离 + keyed QSR_REL 释放；**v3.5 起 `hang_prot_top` 壳层已删除、内容并入 mcu2main**）。

主要子模块（各一句话，详见各自头注释）：

- `hang_prot_regfile`：mbus leaf SCM 寄存器模型 + mbus_clk↔aclk 双向 CDC（写单飞 toggle 握手、读 2 拍同步），逐寄存器 `reg_wrap` 偶校验保护。
- `hang_prot_core`：AXI4 超时监视核——TI 双流（读/写）req2accept/req2resp 计数模型 + FuSa 完整性层（码字使能、keyed 配置、阈值/计数器反相副本、双比较器、双轨输出）。
- `hang_prot_recover`：出向（island→main）恢复桥——ID 重映射 + 每类 ID FIFO + LEN 精确 dummy R/B + 幽灵响应吸收，超时后自动排空并自动退回直通。
- `hang_prot_wskid`：双 slot AW/W store-and-forward skid（recover 与 bdry_in 共享）——AW 等齐完整 W burst 才一起下发，半截 W 永不过界，写占空约 100%。
- `hang_prot_bdry_in`：入向（main→island）域边界单元（隔离 + dummy/吸收引擎），仅用于集成变体 `hang_prot_main2mcu_top`，见 §1.5。

### 1.2 `hang_prot_mcu2main_top` 参数 (Parameters)

`hang_prot_mcu2main_top` 全部 parameter（共 22 个；v3.5 合并前以 `hang_prot_top` 名义发布，参数集等同，下表沿用）：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `OTD_MAX` | 8 | outstanding 饱和深度（监视器 otd 计数上限 / ID FIFO 深度） |
| `OTD_W` | `$clog2(OTD_MAX+1)` | otd 计数位宽（默认 4） |
| `REQ2ACCEPT_RST` | 16'h000F | SCMTHRESH0（req2accept 阈值）复位值 |
| `REQ2RESP_RST` | 16'h00FF | SCMTHRESH1（req2resp 阈值）复位值 |
| `IDX` | 0 | mbus 实例号（`mbus_addr[15:8]` 译码匹配） |
| `AXI_ID_W` | 4 | AXI id 宽度 |
| `N_DIST_CLS` | 2 | 被匹配读类个数（v3.9 由 `N_MCORE` 改名，语义不变，**不含 others，≥0**；0 = 只有 others 一类，此时 `CLS_LSB`/`CLS_W`/`DIST_CLS_*` 不使用，取默认即可，`AR_ID_REMAP` 低 1 位须为 0）：每个被匹配 master 一个 class k（0..N_DIST_CLS-1），其余 master 共享 class N_DIST_CLS（others）；总类数 = N_DIST_CLS+1 |
| `CLS_LSB` | 0 | 分类字段 LSB = `nic1_master_num` 宽度（NIC 低位补 master_num：`m_arid = {arid, nic0_master_num, nic1_master_num}`） |
| `CLS_W` | 2 | 分类字段宽度 = `nic0_master_num` 宽度；分类键 = `m_arid[CLS_LSB +: CLS_W]` |
| `DIST_CLS_MASTER_IDS` | '0 | 各匹配 master 的 `nic0_master_num` 值表（N_DIST_CLS×CLS_W 位拼接，k=0 在最低位），表项须唯一；命中 slice index k → 索引 `DIST_CLS_REMAP_IDS[k]` |
| `DIST_CLS_REMAP_IDS` | '0 | 各匹配 master 统一转发读 id（该 master 全部 arid 折叠成 1 个 id → DDR 端同 id 天然保序）；约束：低 CLSW 位 = k（CLSW = clog2(N_DIST_CLS+1)） |
| `AR_ID_REMAP` | '0 | 其余所有（表外）master 共享的转发读 id；约束：低 CLSW 位 = N_DIST_CLS（others 类） |
| `AW_ID_REMAP` | '0 | 所有 AW 统一重映射到的写 id（写保持单类，被双 slot skid 串行化） |
| `AXI_ADDR_W` | 32 | AXI 地址宽度 |
| `AXI_DATA_W` | 32 | AXI 数据宽度 |
| `ARUSER_W` / `AWUSER_W` / `WUSER_W` / `RUSER_W` / `BUSER_W` | 1 | 五个通道 USER 边带宽度（v3.11；最小 1，不用的通道输入接 0、输出悬空）。AR/R/B user 组合直通（dummy R/B 拍 user 为 0），AW/W user 随 skid 存取并入奇偶 |
| `WSKID_BEATS` | 16 | W skid 每 slot 最大缓存拍数（写突发拍数上限） |
| `NSLOT` | 2 | W skid ring 深度（v2.4；2 ≤ NSLOT ≤ OTD_MAX） |

### 1.3 `hang_prot_mcu2main_top` IO 接口 (Ports)

`hang_prot_mcu2main_top` 全部端口按功能分组如下（方向/位宽照端口声明转录；v3.5 合并前的 `hang_prot_top` 端口集与之逐名一致）。

时钟 / 复位 / DFT / s 域复位保持：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `mbus_clk` | input | 1 | mbus 寄存器面时钟（mbus_clk 域） |
| `mbus_rstn` | input | 1 | mbus 域复位，异步低有效；同时是 regfile aclk 域的复位源，经顶层 `u_aclk_reg_rst` 同步到 `ia_bus_aclk` |
| `ia_bus_aclk` | input | 1 | 监视器 / 恢复桥时钟（aclk 域） |
| `rstn` | input | 1 | aclk 域引擎裸复位，异步低有效 (2026-11-07 全仓统一低有效清仓，原高有效 `rst` 已更名)；在两个顶层经 `u_aclk_rst` 同步到 `ia_bus_aclk`，只给 core/recover/bdry_in/wskid 等引擎 |
| `scan_mode` | input | 1 | DFT：旁路顶层 `u_aclk_rst` / `u_aclk_reg_rst` 两路复位同步 |
| `s_in_rst` | input | 1 | ESM 电平（aclk 域）："s 侧（互连/main）域在复位保持"——强制排空 + 受控清槽 + 推迟退出，保证复活的 s 侧见到五通道全 idle |
| `s_in_rst_n` | input | 1 | `s_in_rst` 反相轨（v3.2 FuSa）：ESM 互补驱动同一复位保持源；失配 → 强制进入 + 退出阻塞 + 粘滞 `sk_fault` |

mbus 配置总线接口（mbus_clk 域）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `mbus_ce` | input | 1 | 单拍 chip enable |
| `mbus_wr` | input | 1 | 1=写，0=读 |
| `mbus_addr` | input | 16 | [15:8]=实例号（== `IDX`），[7:0]=字节偏移 |
| `mbus_wdata` | input | 32 | 写数据 |
| `mbus_par` | input | 1 | 命令在飞奇偶 `^({addr, wr, wdata})`，每次 `ce` 都检查 |
| `mbus_rdata` | output | 32 | 读数据，组合输出、零等待；未选中/坏奇偶读 0 |
| `mbus_rpar` | output | 1 | 读回程偶校验 `^mbus_rdata`，无条件组合驱动 (mbus leaf 契约， 2026-11-08 增) |

AXI4 m 侧（来自 master；单元 = 从机；握手/响应由 shim 持有，载荷直通）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `m_arvalid` | input | 1 | AR 请求有效 |
| `m_arready` | output | 1 | AR 请求接收（FIFO 满背压 `otd<OTD_MAX` 门控） |
| `m_arid` | input | AXI_ID_W | AR 事务 id（mcore 全匹配分类依据） |
| `m_araddr` | input | AXI_ADDR_W | AR 地址（组合直通 `s_araddr`） |
| `m_arlen` | input | 8 | AR burst 长度（直通） |
| `m_arsize` | input | 3 | AR 拍宽（直通） |
| `m_arburst` | input | 2 | AR burst 类型（直通） |
| `m_arprot` | input | 3 | AR 保护属性（直通） |
| `m_arlock` | input | 1 | AR lock（v3.10，直通） |
| `m_arcache` | input | 4 | AR cache（v3.10，直通） |
| `m_arqos` | input | 4 | AR qos（v3.10，直通） |
| `m_arregion` | input | 4 | AR region（v3.10，直通） |
| `m_aruser` | input | ARUSER_W | AR user（v3.11，直通） |
| `m_rvalid` | output | 1 | R 数据有效（正常=转发，恢复=dummy 引擎） |
| `m_rid` | output | AXI_ID_W | R id（任何模式都从 per-class ID FIFO 头还原原始 id） |
| `m_rdata` | output | AXI_DATA_W | R 数据（recover_active 时 dummy 拍置 0，否则直通 `s_rdata`） |
| `m_rresp` | output | 2 | R 响应（dummy 为 SLVERR） |
| `m_rlast` | output | 1 | R 末拍（dummy 按剩余拍数 LEN 精确补齐） |
| `m_ruser` | output | RUSER_W | R user（v3.11；dummy 拍置 0，否则直通 `s_ruser`） |
| `m_rready` | input | 1 | R 接收 |
| `m_awvalid` | input | 1 | AW 请求有效 |
| `m_awready` | output | 1 | AW 接收（skid 有 FREE 槽 + otd 门控；恢复态=0） |
| `m_awid` | input | AXI_ID_W | AW 事务 id（入 aw FIFO，B 时还原） |
| `m_awaddr` | input | AXI_ADDR_W | AW 地址（锁存进 skid 槽，随 READY/REPLAY 下发） |
| `m_awlen` | input | 8 | AW burst 长度 |
| `m_awsize` | input | 3 | AW 拍宽 |
| `m_awburst` | input | 2 | AW burst 类型 |
| `m_awprot` | input | 3 | AW 保护属性 |
| `m_awlock` | input | 1 | AW lock（v3.10，随 AW 存入 skid 槽并入 AW 奇偶） |
| `m_awcache` | input | 4 | AW cache（同上） |
| `m_awqos` | input | 4 | AW qos（同上） |
| `m_awregion` | input | 4 | AW region（同上） |
| `m_awuser` | input | AWUSER_W | AW user（v3.11，同上） |
| `m_wvalid` | input | 1 | W 数据有效 |
| `m_wready` | output | 1 | W 接收（正常=填最老 FILL 槽 + 溢出保护；恢复态吞 FILL 槽的拍） |
| `m_wdata` | input | AXI_DATA_W | W 数据（存入 skid 缓存） |
| `m_wstrb` | input | AXI_DATA_W/8 | W 字节选通 |
| `m_wlast` | input | 1 | W 末拍 |
| `m_wuser` | input | WUSER_W | W user（v3.11，逐拍存入 skid 并入每拍奇偶） |
| `m_bvalid` | output | 1 | B 响应有效（正常=转发，恢复=dummy B，门控该笔 WLAST 已过 m 侧） |
| `m_bid` | output | AXI_ID_W | B id（aw FIFO 头还原） |
| `m_bresp` | output | 2 | B 响应（dummy 为 SLVERR） |
| `m_buser` | output | BUSER_W | B user（v3.11；dummy B 置 0，否则直通 `s_buser`） |
| `m_bready` | input | 1 | B 接收 |

AXI4 s 侧（去往互连/从机；单元 = 主机）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `s_arvalid` | output | 1 | AR 转发（恢复态=0） |
| `s_arready` | input | 1 | AR 被下游接收 |
| `s_arid` | output | AXI_ID_W | 重映射读 id（`AR_ID_REMAP` 或 `DIST_CLS_REMAP_IDS[k]`，低 CLSW 位=类号） |
| `s_araddr` | output | AXI_ADDR_W | = `m_araddr`（组合直通） |
| `s_arlen` | output | 8 | = `m_arlen`（直通） |
| `s_arsize` | output | 3 | = `m_arsize`（直通） |
| `s_arburst` | output | 2 | = `m_arburst`（直通） |
| `s_arprot` | output | 3 | = `m_arprot`（直通） |
| `s_arlock` | output | 1 | = `m_arlock`（直通） |
| `s_arcache` | output | 4 | = `m_arcache`（直通） |
| `s_arqos` | output | 4 | = `m_arqos`（直通） |
| `s_arregion` | output | 4 | = `m_arregion`（直通） |
| `s_aruser` | output | ARUSER_W | = `m_aruser`（直通） |
| `s_rvalid` | input | 1 | 下游 R 有效（`otd==0`/恢复态时被吸收丢弃=幽灵吸收） |
| `s_rid` | input | AXI_ID_W | 下游 R id（低 CLSW 位=响应类，供 shim 选 per-class FIFO） |
| `s_rdata` | input | AXI_DATA_W | 下游 R 数据（正常直通 `m_rdata`） |
| `s_rresp` | input | 2 | 下游 R 响应 |
| `s_rlast` | input | 1 | 下游 R 末拍 |
| `s_ruser` | input | RUSER_W | 下游 R user（v3.11） |
| `s_rready` | output | 1 | R 接收（恢复态/幽灵吸收时恒 1） |
| `s_awvalid` | output | 1 | AW 下发（skid READY 槽，仅正常态） |
| `s_awready` | input | 1 | AW 被下游接收 |
| `s_awid` | output | AXI_ID_W | 重映射写 id（恒 = `AW_ID_REMAP`） |
| `s_awaddr` | output | AXI_ADDR_W | = skid issue 槽锁存值 |
| `s_awlen` | output | 8 | 同上（槽锁存） |
| `s_awsize` | output | 3 | 同上（槽锁存） |
| `s_awburst` | output | 2 | 同上（槽锁存） |
| `s_awprot` | output | 3 | 同上（槽锁存） |
| `s_awlock` | output | 1 | 同上（槽锁存，v3.10） |
| `s_awcache` | output | 4 | 同上（槽锁存，v3.10） |
| `s_awqos` | output | 4 | 同上（槽锁存，v3.10） |
| `s_awregion` | output | 4 | 同上（槽锁存，v3.10） |
| `s_awuser` | output | AWUSER_W | 同上（槽锁存，v3.11） |
| `s_wvalid` | output | 1 | W 下发（REPLAY 槽，两模式都跑完） |
| `s_wdata` | output | AXI_DATA_W | = skid 缓存真数据 |
| `s_wstrb` | output | AXI_DATA_W/8 | = skid 缓存真选通 |
| `s_wlast` | output | 1 | W 末拍（`ridx==beats-1`） |
| `s_wuser` | output | WUSER_W | = skid 缓存的 W user（v3.11） |
| `s_wready` | input | 1 | W 被下游接收 |
| `s_bvalid` | input | 1 | 下游 B 有效（`otd==0`/恢复态时被吸收） |
| `s_bid` | input | AXI_ID_W | 下游 B id（为重映射 id，忽略） |
| `s_bresp` | input | 2 | 下游 B 响应 |
| `s_buser` | input | BUSER_W | 下游 B user（v3.11） |
| `s_bready` | output | 1 | B 接收（恢复态/幽灵吸收时恒 1） |

FuSa / ESM 输出（双轨，aclk 域；应路由到不同 ESM 组，使坏掉的监视器绝不与真总线超时不可区分）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `esm_err` | output | 1 | 真实总线超时事件，电平（粘滞 OR），双轨真轨 |
| `esm_err_n` | output | 1 | `esm_err` 双轨补码 |
| `esm_fault` | output | 1 | 监视器自身故障：完整性（fu 粘滞）∨ 在途命令奇偶事件（PERR9/PERR10，2026-11-16 三轨统一经 2FF 折入），双轨真轨 |
| `esm_fault_n` | output | 1 | `esm_fault` 双轨补码 |
| `reg_par_fault` | output | 1 | regfile 寄存器面奇偶故障（存储型 PERR + 自测锁存的 OR，**不含在途事件**），双轨真轨 |
| `reg_par_fault_n` | output | 1 | `reg_par_fault` 双轨补码 |
| `skid_fault` | output | 1 | 边界完整性聚合故障，粘滞，双轨真轨（recover 内 wskid one-hot/载荷奇偶/计数器副本 + mode_r 轨 + ID-FIFO 奇偶/副本 + 本 wrapper 边沿检测轨故障；真轨 OR / 假轨 AND 聚合） |
| `skid_fault_n` | output | 1 | `skid_fault` 双轨补码 |

恢复 / 功能状态输出（~~双轨引脚~~ **v3.4 起寄存器化退役**，读 0x30 `STA_RCV`；下表为 v3.2 旧引脚，仅存目）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| ~~`recover_active`~~ | ~~output~~ | 1 | **已退役** → `STA_RCV[0]` ACTIVE（出向=mode_r / 入向=blk_r） |
| ~~`recover_done`~~ | ~~output~~ | 1 | **已退役** → `STA_RCV[1]` DONE（出向=recover_exit / 入向=quiesce_exit，粘滞 W1C） |

### 1.4 寄存器 (Register Map)

**总线访问机制**（mbus leaf，协议与 apb2mbus 相同）：

- 偏移基地址由 SoC 集成决定；`mbus_addr[15:8]` = 实例号（须等于参数 `IDX`），`[7:0]` = 字节偏移。仅 32 位字对齐访问；非对齐、越界、写只读目标一律静默丢弃（SW bug；mbus 无 wait/error 通道）。**合法偏移只有 0x00–0x30 与 0xFC（ID）；0x34–0xFB 整段为保留空洞**（读 0 / 写忽略 / 不发起 CDC 命令；2026-12-03 修复：`range_ok` 改比 `addr[7:2]`，此前 `addr[7:6]` 不参与译码，0x40/0x80/0xC0 起的偏移镜像到 0x00–0x30）。
- 命令奇偶 `mbus_par = ^({addr, wr, wdata})` 在**每次** `ce` 检查（与实例译码无关——被损坏的地址不可信任其选择）：失配时写被阻断、读门控为 0，并锁存 `PERR_CMD`（`STA_PAR[12]`）。
- 零等待：`mbus_rdata` 组合返回；未选中或坏奇偶时读 0（集成层做分布式 OR 总线）。
- CDC：mbus→aclk 为单飞 toggle 握手（写在飞期间数据稳定，不用 Gray 码）；握手忙时到达的写被**丢弃**并置粘滞 `WR_DROPPED`（`SCMIAFUSTAT[5]`）——依赖写之前须轮询 `CFG_BUSY`（`SCMIAFUSTAT[4]`）为 0，或间隔一个握手往返（约 3 aclk + 2 mbus 拍）。aclk→mbus 为 2 拍同步：粘滞状态位逐位独立、恒一致；动态多比特值（IASTAT/OTD/阈值回读/ena_rd）读取可能竞态，仅影响观测，重读解决。
- 写 key：`SCMCNTRL[7:4]` 必须为 4'b1010，否则整个写被忽略；`CFG_REGST[3:0]` 为 house key 4'b1010（与 SCMCNTRL 不同位段），错 key 写静默丢弃（无副作用、无锁存）。regfile 向监视核出示的 `cfg_key` 恒为 4'b1010（by construction），特权在 SoC 总线/MPU 层强制。
- 使能码字：`SCMCNTRL.ENA` 0xF 开 / 0x0 关（汉明距 4），非法码字被监视器拒绝；动作写（TO_CLR 等）必须保 ENA=0xF。
- W1C 语义：写 1 清对应位；W1C 相对并发错误置位有 CPU 优先（TI TRM 3.2.2）；故障源仍存活时清后下一拍重新置位（"清不掉 = 故障持续"）。
- 静息读值：`STA_PAR` 静息读 0x00000002（仅 PAR_FAULT_N=1）；`CFG_REGST` 与地址空洞读恒 0。
- 复位：两个顶层均收编双 `fusa_rst_sync`——`u_aclk_rst` (`rstn` → `ia_bus_aclk`) 给 core/recover/bdry_in/wskid 等引擎，`u_aclk_reg_rst` (`mbus_rstn` → `ia_bus_aclk`) 给 regfile aclk 域，下层不再自行例化。aclk 域单独复位时 regfile 配置影子和 sticky 故障保留，sticky 由 W1C 清；`mbus_rstn` 为寄存器面两域的全局复位。注：design.md §10.2 写作"presetn 与 rst 同源同步释放"，RTL 端口名为 `mbus_rstn` / `rstn`（无 presetn），以 RTL 为准。

寄存器总表（13 个寄存器 0x00–0x30 + ID 殿后 0xFC；0x2C/0x30 为 v3.4/v3.6 增补）：

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
|---|---|---|---|---|
| 0x00 | `SCMIAERR0STAT` | W1C/R | 0x00000000 | req2accept（请求→接收）超时状态，粘滞 |
| 0x04 | `SCMIAERR1STAT` | W1C/R | 0x00000000 | req2resp（接收→响应）超时状态，粘滞 |
| 0x08 | `SCMIASTAT` | R | — | IA 活动（pending 事务），动态值 |
| 0x0C | `SCMOTD` | R | — | 每流 outstanding 深度，动态值 |
| 0x10 | `SCMCNTRL` | W/R | 0x0000000F | 控制：KEY / ENA 码字 / 动作脉冲 |
| 0x14 | `SCMTHRESH0` | W/R | 0x0000_000F | [15:0] REQ2ACCEPT_MAX 地址相阈值 |
| 0x18 | `SCMTHRESH1` | W/R | 0x0000_00FF | [15:0] REQ2RESP_MAX 数据相阈值 |
| 0x1C | `SCMIAFUSTAT` | W1C/R | 0x00000000 | 监视器完整性/事件状态 + CDC 忙/丢写 |
| 0x20 | `SCMIAFUSRC` | W1C/R | 0x00000000 | 完整性故障源（含顶位 OTDSAT） |
| 0x24 | `STA_PAR` | W1C/R | 0x00000002 | 寄存器奇偶状态（house standard，倒数第 3；静息读 0x2） |
| 0x28 | `CFG_REGST` | WO | — | 寄存器奇偶自检控制（house standard，倒数第 2；读恒 0） |
| 0x2C | `SCMSWRST` | W(key)/R | 0x00000000 | v3.4：出向软复位保持窗（原 sl_sw_rst_on 引脚退役）。[7:4] key=1010 + [3:0] d=4 码（1111=窗开 0x000000_00AF / 0000=窗关 0x0000_00A0），SEC 纠 1 写回，平局向遏制侧；读回 SEC 后真值 |
| 0x30 | `STA_RCV` | R/W1C | 0x00000000 | v3.6 出入向统一：[0] ACTIVE 跟随（出向=mode_r 恢复态 / 入向=blk_r 隔离态）；[1] DONE 粘滞（出向=recover_exit / 入向=quiesce_exit 脉冲，set 优先于 W1C）。S2 序列第 4 步 poll 本寄存器确认隔离退出 |
| 0xFC | `ID` | R | 0x4841_0001 | "HA" v1（house standard 殿后） |

各寄存器位域：

**SCMIAERR0STAT（0x00）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [NUM_IA-1:0] | R2A_STAT | W1C/R | 每 IA 流 req2accept 超时粘滞位；本顶层 NUM_M=1 → [0]=读流、[1]=写流（据 design.md §7.4）；写 1 清，故障存续时清后重新置位 |

**SCMIAERR1STAT（0x04）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [NUM_IA-1:0] | R2R_STAT | W1C/R | 每 IA 流 req2resp 超时粘滞位；[0]=读流、[1]=写流（据 design.md §7.4）；W1C |

**SCMIASTAT（0x08）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [NUM_IA-1:0] | IA_ACT | R | 各流活动（有 pending 事务）；动态值，跨域读取可能竞态，重读解决 |

**SCMOTD（0x0C）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [NUM_IA*OTD_W-1:0] | OTD | R | 每流 outstanding 深度（每流 OTD_W 位；默认配置下 [3:0]=读流、[7:4]=写流，据 RTL `otd` 连接）；动态值 |

**SCMCNTRL（0x10）**（动作位为写脉冲、读回恒 0；读时 [3:0] 显示当前生效的 ena_rd 码字，KEY 只写不读）

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [3:0] | ENA | W/R | 使能码字：0xF 开 / 0x0 关；非法码字被监视器拒绝、回读不变 |
| [7:4] | KEY | W | 写 key，必须 4'b1010，否则整个写被忽略 |
| [8] | TO_CLR | W 脉冲 | 重启实时计数器（仅允许在业务静默/隔离态使用——会清在途账） |
| [9] | SELFTEST | W 脉冲 | 强制比较器触发，证明 esm_err 上报链路 |
| [10] | FU_SELFTEST | W 脉冲 | 强制 esm_fault，证明监视器故障上报链路 |
| [12] | QSR_REL | W 脉冲 | 入向边界单元（`hang_prot_bdry_in`）隔离释放：仅在 main 保持复位时使用，配合 TO_CLR + W1C 完成服务序列；mcu2main（出向顶层）中无入向单元，该脉冲悬空，main2mcu 侧有效 |

注（据 design.md §7.2）：v3.3 起 PAR_SELFTEST/REG_SELFTEST/REGSEL 从 SCMCNTRL 移至 `CFG_REGST`（0x28），原 SCMCNTRL [11]/[20]/[19:16] 位写入为无害忽略。

**SCMTHRESH0（0x14）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [15:0] | REQ2ACCEPT_MAX | W/R | 地址相超时阈值（无钥匙直接写，经 CDC 影子寄存器生效）；必须 > 最坏合法等待：满 FIFO（OTD_MAX 笔）排空 + 仲裁延迟 + W skid 攒齐/补发时间 |

**SCMTHRESH1（0x18）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [15:0] | REQ2RESP_MAX | W/R | 数据相超时阈值；必须 > slave 最坏合法响应延迟（含 256 拍突发整流时间） |

**SCMIAFUSTAT（0x1C）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [0] | FU_FAULT | W1C/R | 监视器完整性故障，粘滞 |
| [1] | FU_FAULT_N | R | FU_FAULT 双轨补码（RO 双轨） |
| [2] | ERR_EVENT | R | 总线超时事件（RO 双轨） |
| [3] | ERR_EVENT_N | R | ERR_EVENT 双轨补码（RO 双轨） |
| [4] | CFG_BUSY | R | 配置 CDC 握手在途；依赖写前须轮询（mbus 无等待态） |
| [5] | WR_DROPPED | W1C/R | 粘滞：CDC 忙时到达的写被丢弃 |

**SCMIAFUSRC（0x20）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [4+3*NUM_M-1:0] | FU_SRC | W1C/R | 完整性故障源（ENA/THRA/THRR + 每 master CNT/CMP/STAT；顶位 [3+3*NUM_M] OTDSAT = outstanding 账本饱和：深度达 OTD_MAX 时又来了握手 → 深度欠计数，需 quiesce + TO_CLR 重启）；非零写清 FU_FAULT + FUSRC，存活源下一拍重新置位；本顶层 NUM_M=1 → 有效位 [6:0]，OTDSAT=[6] |

**STA_PAR（0x24）**（house standard 布局；静息读 0x2）

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [0] | PAR_FAULT | R（电平）/W1C | = 寄存器面 PERR 位（存储型）与自检锁存的 OR（**组 9/10 在途事件不在电平，走 esm_fault**，2026-11-16 三轨统一）；直连 ESM 双轨 `reg_par_fault`/`reg_par_fault_n`；写 [0] 仅清自检锁存，各 PERR 位在各自 bit 清除 |
| [1] | PAR_FAULT_N | R | PAR_FAULT 双轨补码 |
| [12:2] | PERR10..PERR0 | W1C/R | 每组奇偶错误，bit = 2+组号；组 k = 偏移 0x4*k 的寄存器（组 4..6 = mbus 镜像 + aclk 影子两处 sticky 汇总，一次 W1C 写两域同清）；组 9 = 在途写锁存奇偶（latch lane，无注错目标）；组 10 = PERR_CMD 命令在飞奇偶（W=1 wrap：sticky 体即 wrap 存储，写 bit[12] 是一次重写并重算奇偶）。**组 9/10 在途事件本体不进 PAR_FAULT 电平与 reg_par_fault 轨，聚合走 esm_fault（2026-11-16 三轨统一；诊断位不变）** |

**CFG_REGST（0x28）**（WO，读恒 0）

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [3:0] | KEY | W | house key，必须 4'b1010（注意与 SCMCNTRL [7:4] 不同位段）；错 key 写静默丢弃（无副作用、无锁存） |
| [4] | REG_SELFTEST | W 脉冲 | 向 REGSEL 所选组的 `reg_wrap` 注入奇偶错误（组 0..10；组 9 = 在途锁存 lane、无目标、忽略；>10 忽略）；组 4..6 的镜像与影子同注入（镜像 wr=1 下一拍自恢复，影子持到该寄存器被重写） |
| [5] | PAR_SELFTEST | W 脉冲 | 置 PAR_FAULT 但不置任何 PERR 位（"故障、无源"= ESM 服务例程中的自检签名） |
| [11:8] | REGSEL | W | REG_SELFTEST 的目标组号 |

典型写值（据 design.md §7.2c）：组 k 注入 `0x1A | (k << 8)`；PAR_SELFTEST `0x2A`。
注：RTL 头注释寄存器表将本寄存器访问标为 W/R，但同注释注明 reads 0，且 RTL 读数据通路对本地址恒返回 0，design.md §7.1 标 WO——以 RTL 代码为准：WO，读恒 0。

**ID（0xFC）**

| 位 | 字段 | 访问 | 说明 |
|---|---|---|---|
| [31:0] | ID | R | 常量 0x4841_0001 = "HA" v1（house standard 殿后）；仅 `addr[7:0]==8'hFC` 精确译码；0x34–0xFB 整段为保留空洞、读 0（2026-12-03 起 `range_ok` 覆盖 `addr[7:2]`；此前 0x3C/0x7C/0xBC 越界读 0，而 0x40/0x80/0xC0 起的其它高偏移会别名到低地址寄存器；据 design.md §7.1） |

软件配置/服务序列（上电初始化、S1 出向超时恢复、S2 入向 QSR_REL 隔离释放）参见 `hang_prot_design.md` §7.3–§7.5。

### 1.5 `hang_prot_main2mcu_top` 参数 (Parameters)

`hang_prot_main2mcu_top`（`rtl/hang_prot_main2mcu_top.sv`）——SCENARIO 1 / Unit B 入向集成顶层（原 `hang_prot_b_wrap`）：main（可能死，经 ADB400）在 m 侧 → island NIC SI 口（存活，通向 SRAM/岛侧从机）在 s 侧；结构镜像 `mcu2main`，但以 `hang_prot_bdry_in`（入向边界：隔离 + dummy/吸收引擎 + 双 slot W skid + 字段匹配多类 AR remap，v3.9 起与出向同构）取代 recover shim，且 regfile 的 `qsr_rel` 输出在本单元接入 bdry_in。全部 17 个 parameter（与 `mcu2main` 同名同义同默认值，v3.9 起入向亦为字段匹配）：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `OTD_MAX` | 8 | outstanding 饱和深度（监视器 otd 计数上限 / ID FIFO 深度） |
| `OTD_W` | `$clog2(OTD_MAX+1)` | otd 计数位宽（默认 4） |
| `REQ2ACCEPT_RST` | 16'h000F | SCMTHRESH0（req2accept 阈值）复位值 |
| `REQ2RESP_RST` | 16'h00FF | SCMTHRESH1（req2resp 阈值）复位值 |
| `IDX` | 0 | mbus 实例号（`mbus_addr[15:8]` 译码匹配） |
| `AXI_ID_W` | 4 | AXI id 宽度 |
| `N_DIST_CLS` | 2 | 被匹配读类个数（不含 others，≥0，0 = 只有 others；无需 2 的幂；总类数 = N_DIST_CLS+1） |
| `CLS_LSB` | 0 | 分类字段 LSB（NIC master 号字段下面的字段宽度） |
| `CLS_W` | 2 | 分类字段宽度；分类键 = `m_arid[CLS_LSB +: CLS_W]` |
| `DIST_CLS_MASTER_IDS` | '0 | 各匹配 master 的字段值表（N_DIST_CLS×CLS_W 位，表项唯一） |
| `DIST_CLS_REMAP_IDS` | '0 | 各匹配 master 的转发读 id（低 CLSW 位 = k） |
| `AR_ID_REMAP` | '0 | 表外 master 共享的转发读 id（低 CLSW 位 = N_DIST_CLS，others） |
| `AW_ID_REMAP` | '0 | 所有 AW 统一重映射到的写 id（写保持单类，被双 slot skid 串行化） |
| `AXI_ADDR_W` | 32 | AXI 地址宽度 |
| `AXI_DATA_W` | 32 | AXI 数据宽度 |
| `ARUSER_W` / `AWUSER_W` / `WUSER_W` / `RUSER_W` / `BUSER_W` | 1 | 五个通道 USER 边带宽度（v3.11；最小 1，不用的通道输入接 0、输出悬空）。AR/R/B user 组合直通（dummy R/B 拍 user 为 0），AW/W user 随 skid 存取并入奇偶 |
| `WSKID_BEATS` | 16 | W skid 每 slot 最大缓存拍数（写突发拍数上限） |
| `NSLOT` | 2 | W skid ring 深度（v2.4；2 ≤ NSLOT ≤ OTD_MAX） |

与 `mcu2main`（§1.2，22 个）参数集**完全同名同义**（v3.9 起入向 `bdry_in` 与出向 `recover` 共用同一套字段匹配参数 / 同一段匹配逻辑，集成配方统一；旧入向位域参数 `N_AR_CLASS` / `AR_CLS_LSB` 已退役；`N_MCORE` 同步改名 `N_DIST_CLS` = 总类数含 others）。

### 1.6 `hang_prot_main2mcu_top` IO 接口 (Ports)

端口与 `mcu2main`（§1.3）相比，除下表差异外，mbus 叶 / `ia_bus_aclk`/`rstn`/`scan_mode` / AXI4 m/s 五通道 / 四对 ESM 双轨（`esm_err`/`esm_fault`/`reg_par_fault`/`skid_fault` 及各自 `_n`）全部同名同宽：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| （无 `s_in_rst`/`s_in_rst_n`） | — | — | 入向无 ESM 复位保持契约，退出改走软件 keyed `QSR_REL`（前提 main 在复位） |
| `block_active` | output | 1 | 隔离保持电平（aclk 域，双轨真轨；入向隔离/遏制状态，v3.1） |
| `block_active_n` | output | 1 | `block_active` 反相轨 |
| `wskid_st` | output | 4*NSLOT | {slotN-1..slot0} one-hot 观测口（W skid 槽占用观测） |

（`mcu2main` 的 `recover_active`/`recover_done` 已在 v3.4 寄存器化退役到 `STA_RCV`，见 §1.4；`main2mcu` 的隔离状态仍以 `block_active`/`_n` 电平双轨直出。）

### 1.7 信息来源

本节内容取自以下文件（相对 FuSa 仓库根目录）：

- `1.hang_prot/rtl/hang_prot_mcu2main_top.sv`（出向集成顶层, §1.2/§1.3 参数/端口/架构头注释）
- `1.hang_prot/rtl/hang_prot_regfile.sv`（寄存器地图/位域/CDC/key 机制）
- `1.hang_prot/rtl/hang_prot_main2mcu_top.sv`（入向集成顶层, §1.5 参数/端口差异）
- `1.hang_prot/doc/hang_prot_design.md`（寄存器/机制交叉核对、软件序列）
- 参考（仅头注释一句话描述）：`1.hang_prot/rtl/hang_prot_core.sv`、`1.hang_prot/rtl/hang_prot_recover.sv`、`1.hang_prot/rtl/hang_prot_bdry_in.sv`、`1.hang_prot/rtl/hang_prot_wskid.sv`

---

## 2. 2.parity — parity/edc (AXI 总线 EDC 旁路监控 + fault 聚合器)

### 2.1 概述

**两级独立 IP 架构 (2026-11-08 钦定)**: 每条被保护 AXI4 端口例化一个 `edc_core` (单口旁路 EDC 监控 leaf), 各 core 的 ESM 双轨再接 `edc_top` (独立 mbus leaf 聚合器) 汇总送 ESM。EDC 通过 AXI user 位随事务在 NIC 前后两个接口之间搬运, 一端生成 (GEN)、另一端检查 (CHK), 保护范围 = 源端站点寄存级 + NIC 内部通路 + 目的端站点寄存级, 可检出任意 1/2 bit 错误 (缩短汉明码, d=3, 只检不纠), 错误按 err/fault 双轨上报并支持逐站点逐比特注错。

- `edc_core` (顶层 `rtl/edc_core.sv`): **单 AXI4 接口旁路挂线** —— 五通道 payload/valid/ready 全输入 tap, 不驱动不切断业务通路 (零延迟); 只有 user 位 (EDC 随路侧带) 的方向随部署角色 `SIDE` 变化: **SIDE=0 NIC 入口** (master 侧): AW/W/AR = GEN (`awuser_o/wuser_o/aruser_o` 组合重算 EDC 驱动总线 user, 与 payload 同拍同沿被下游采样, 不插拍), B/R = CHK; **SIDE=1 NIC 出口** (slave 侧): AW/W/AR = CHK, B/R = GEN; **SIDE=2 观测** (默认, 旧行为): 全通道 CHK, 全部 user 为输入, user_o 恒 0 (纯挂线监控, 集成可不接)。进 NIC 前 req gen / rsp check, NIC 后 req check / rsp gen —— 同一 IP 两种配置挂 NIC 前后两个接口, 即覆盖 req/rsp 全部在途路径。
- GEN 方向注错只翻 EDC 位 (数据位槽位忽略, **永不破坏 payload**), 本地不置位 —— 由链路对端 CHK 检出上报 (对端表现为 err+fault, organic); CHK 方向注错语义不变 (数据位/校验位/force, 本侧 err 置位且被编码使能掩蔽出 fault)。
- `edc_top` (顶层 `rtl/edc_top.sv`): 独立 mbus leaf, 不接入任何 AXI 信号。四件事: (1) per-core sticky status (STA_ERR/STA_FAULT); (2) per-core 寄存器奇偶 sticky (STA_PARCORE, 与站点 fault 不同失效模式分开查询); (3) 输入轨互补校验 (每 core 三对轨逐拍查真/反轨同值违例, STA_RAIL 粘滞 + rail_fault 双轨; 真值捕获仍用真轨, 违例只上报不改写); (4) 聚合 fault 双轨送 ESM (esm_err/esm_fault/reg_par_fault/rail_fault 各带反轨)。core 自带 ESM 双轨仍直出可用 (独立冗余通道); **core 的 reg_par_fault 不并入 STA_ERR/STA_FAULT**, 走 STA_PARCORE 单独聚合。
- 子模块: `edc_regfile` (双域寄存器文件: cfg + sta + RW1C + 命令 toggle 握手 + 寄存器奇偶保护, 全部 CDC 收编在内, mod 域 = axi_clk); `edc_site` (单站点引擎, 纯组合, MODE 在 GEN/CHK 间切换, 带注错); `edc_chk_req` (AW/W/AR 检查器, SIDE!=0 例化); `edc_chk_rsp` (B/R 检查器, SIDE!=1 例化); `edc_gen` (GEN 方向站点引擎)。
- 配置面: mbus leaf (ce 单拍/零等待/par/rpar), 经 apb2mbus 桥 (见第 5 章) 从 APB3 访问; `addr[15:8]` = 实例号 IDX。

### 2.2 参数 (Parameters)

edc_core 的全部 parameter：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `IDW` | 4 | AXI ID 位宽 |
| `IDX` | 0 | mbus 实例号 (`addr[15:8]` 译码匹配) |
| `SIDE` | 2 | 部署角色: 0=NIC 入口 (master 侧, req GEN/rsp CHK) / 1=NIC 出口 (slave 侧, req CHK/rsp GEN) / 2=观测 (默认, 全 CHK) |
| `AXI_DW` | 64 | **AXI 数据位宽（32 \| 64）**：`wdata_axi`/`rdata_axi` 位宽，`wstrb` 位宽 = `AXI_DW/8`；其它值 elaboration 期 `$fatal`。`edc_gen` / `edc_chk_req` / `edc_chk_rsp` / `edc_nic_wrap` 同名同义 |
| `EDW` | 由 `AXI_DW` 阶梯推导 | wdata / rdata 站点 EDC 位宽（64→7，32→6） |
| `EMW` | 由 `AXI_DW/8` 阶梯推导 | wstrb 站点 EDC 位宽（8B→4，4B→3） |
| `EWID` | `(IDW>=58)?7:(IDW>=27)?6:(IDW>=12)?5:(IDW>=5)?4:(IDW>=2)?3:1` | EDC 校验位宽，由 IDW 按阶梯自动推导（IDW=4 时为 3） |
| `AWUW` | `18 + EWID` | awuser/aruser 位宽 = {addr_hi, addr_lo, attri0, attri1, id} 的 EDC（IDW=4 时为 21） |
| `WUW` | `EDW + EMW + 1` | wuser 位宽 = {wdata, wmask, wlast} 的 EDC（64 位时 12，32 位时 10） |
| `BUW` | `3 + EWID` | buser 位宽 = {battri, bid} 的 EDC（IDW=4 时为 6） |
| `RUW` | `EDW + 3 + EWID` | ruser 位宽 = {rdata, rattri, rid} 的 EDC（IDW=4：64 位时 13，32 位时 12） |

edc_top 的 parameter：`IDX`（默认 0，mbus 实例号）与 `NUM_CORE`（默认 2，**约束 1..32**，STA 按字内位图）。

### 2.3 IO 接口 (Ports)

#### 2.3.1 edc_core — mbus leaf（mbus_clk 域）

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| `mbus_clk` | input | 1 | mbus 时钟（24MHz） |
| `mbus_rstn` | input | 1 | mbus 复位，异步低有效 |
| `ce` / `wr` | input | 1 | 单拍命令使能 / 写选通 |
| `addr` | input | 16 | [15:8]=实例号（== IDX），[7:0]=寄存器偏移 |
| `wdata` | input | 32 | 写数据 |
| `par` | input | 1 | 命令在途偶校验 `^{addr,wr,wdata}`（apb2mbus 同深度同步广播），每次 ce 检查 |
| `rdata` | output | 32 | 读数据，组合输出、零等待；未选中/坏奇偶读 0（集成侧按位 OR 汇聚） |
| `rpar` | output | 1 | 读回程偶校验 `^rdata`，无条件组合驱动（mbus leaf 契约） |

#### 2.3.2 edc_core — AXI 侧时钟 / 复位

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| `axi_clk` | input | 1 | 被监视端口时钟（= regfile 的 mod_clk 域） |
| `axi_rstn` | input | 1 | AXI 域引擎裸复位，异步低有效；经 `edc_core` 顶层 `u_axi_rst` 同步到 `axi_clk`，**只复位 CHK 站点引擎**（监视器重新对齐被监视域），不复位 regfile mod 域 |

**复位方案 (FuSa 关键语义)**: 复位同步收编在 `edc_core` 顶层，双 `fusa_rst_sync` 为 `u_axi_rst` (`axi_rstn` → `axi_clk` → `axi_rstn_s`，给 CHK 站点引擎) 与 `u_mod_rst` (`mbus_rstn` → `axi_clk` → `mod_rstn_s`，给 regfile mod 域)，下层不再自行例化。AXI 域单独复位时 err/fault sticky 与 cfg 影子全部保留（故障已记录不能丢），sticky 须 CPU W1C 后才清；`mbus_rstn` 复位则 regfile 两域全清（req_t/ack_t 同归零，握手对齐）。`scan_mode` 在顶层旁路两路复位同步器。

#### 2.3.3 edc_core — AXI4 五通道 tap（全输入，不驱动业务通路）

| 通道 | 端口 | 位宽 | 说明 |
| --- | --- | --- | --- |
| AW | `awid` / `awaddr` | IDW / 40 | AW ID / 地址（站点 0/1 = addr 高低段） |
| AW | `awlen` / `awsize` | 8 / 3 | 站点 2 = {awlen, awsize} |
| AW | `awlock` / `awcache` / `awprot` / `awburst` | 1 / 4 / 3 / 2 | 站点 3 = {awlock, awcache, awprot, awburst} |
| AW | `awuser` | AWUW | 随路 EDC；**CHK 方向 (SIDE!=0) 为输入**，GEN 方向不用 |
| AW | `awvalid` / `awready` | 1 / 1 | 握手 tap |
| W | `wdata_axi` / `wstrb` / `wlast` | AXI_DW / AXI_DW/8 / 1 | 站点 5/6/7（W 数据端口命名加 `_axi` 后缀避免与 mbus wdata 重名） |
| W | `wuser` | WUW | 随路 EDC（CHK 方向输入） |
| W | `wvalid` / `wready` | 1 / 1 | 握手 tap |
| AR | `arid` / `araddr` / `arlen` / `arsize` / `arlock` / `arcache` / `arprot` / `arburst` | 同 AW | 站点 8..12（与 AW 对称） |
| AR | `aruser` | AWUW | 随路 EDC（CHK 方向输入） |
| AR | `arvalid` / `arready` | 1 / 1 | 握手 tap |
| B | `bid` / `bresp` | IDW / 2 | 站点 13 = battri(bresp) / 14 = bid |
| B | `buser` | BUW | 随路 EDC（CHK 方向 (SIDE!=1) 输入） |
| B | `bvalid` / `bready` | 1 / 1 | 握手 tap |
| R | `rid` / `rdata_axi` / `rresp` / `rlast` | IDW / AXI_DW / 2 / 1 | 站点 15 = rdata / 16 = {rresp, rlast} / 17 = rid |
| R | `ruser` | RUW | 随路 EDC（CHK 方向输入） |
| R | `rvalid` / `rready` | 1 / 1 | 握手 tap |

qos / region 不在 EDC 站点内，旁路 IP 不触及、不引入端口。

#### 2.3.4 edc_core — user 生成面（GEN 方向输出，组合零延迟）与 ESM 输出

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| `awuser_o` / `wuser_o` / `aruser_o` | output | AWUW / WUW / AWUW | SIDE=0: req EDC 重算驱动总线 user（与 payload 同拍同沿被下游采样，不插拍）；非生成方向恒 0（不接即可） |
| `buser_o` / `ruser_o` | output | BUW / RUW | SIDE=1: rsp EDC 重算驱动；非生成方向恒 0 |
| `esm_err` / `esm_err_n` | output | 1 / 1 | 任一站点 sticky err（含注错）→ ESM 中断级（双轨）；真轨同时是 edc_top 聚合器的每 core 输入 |
| `esm_fault` / `esm_fault_n` | output | 1 / 1 | 监视器自身故障：任一站点 sticky fault（organic）∨ 在途命令奇偶事件（PERR13/PERR14 粘滞，2026-11-16 三轨统一折入）→ ESM（双轨） |
| `reg_par_fault` / `reg_par_fault_n` | output | 1 / 1 | 任一寄存器奇偶错（PERR 组）→ ESM fatal 级（独立事件：寄存器损坏与总线数据错是不同失效模式） |
| `irq` | output | 1 | \|(err_st & irqen)（冗余通知级，单轨，mbus 域输出） |

ESM 侧必须校验真/反轨互补（真轨 != ~反轨 即汇聚通路自身故障）。

#### 2.3.5 edc_top — 聚合器端口（单 mbus 域）

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| `clk` / `rstn` | input | 1 / 1 | mbus 时钟 / 异步低有效复位 |
| `ce` / `wr` / `addr` / `wdata` / `par` / `rdata` / `rpar` | — | — | mbus leaf 配置面（同 2.3.1） |
| `core_err_i` / `core_err_i_n` | input | NUM_CORE | <- 各 core esm_err 真轨 / 反轨 |
| `core_fault_i` / `core_fault_i_n` | input | NUM_CORE | <- 各 core esm_fault 真轨 / 反轨 |
| `core_par_i` / `core_par_i_n` | input | NUM_CORE | <- 各 core reg_par_fault 真轨 / 反轨 |
| `esm_err` / `esm_err_n` | output | 1 / 1 | 聚合 sticky err（双轨）→ ESM |
| `esm_fault` / `esm_fault_n` | output | 1 / 1 | 聚合 sticky fault ∨ 自身在途命令奇偶事件（2026-11-16 三轨统一折入，双轨）→ ESM |
| `reg_par_fault` / `reg_par_fault_n` | output | 1 / 1 | 聚合寄存器面奇偶（含各 core STA_PARCORE；在途事件不在内，双轨）→ ESM |
| `rail_fault` / `rail_fault_n` | output | 1 / 1 | 输入轨互补违例（第 4 对 ESM 双轨）→ ESM |

core_*_i/_n 是各 core regfile（mbus_clk 域）的寄存器输出 —— mbus 树同源同时钟，同域直采粘滞，无需同步器；若集成上有异构时钟的 core，必须在源侧同步后再接入（本模块不做）。

### 2.4 寄存器 (Register Map)

#### 2.4.1 总线访问机制 (edc_core / edc_regfile)

- 访问路径：APB3 → `apb2mbus`（toggle 握手 CDC）→ mbus(24MHz) 广播；`addr[15:8]` = 实例号 IDX，`addr[7:0]` = 寄存器偏移，每实例 256B，32bit 寄存器。mbus 从端零等待：`ce` 单拍，读数据与 ce 同拍组合输出。
- 未定义偏移读 0、写忽略（无副作用，不翻转 `req_t`）。
- **双域架构 (规则 23)**: regfile 双时钟域 (mbus + mod=axi_clk), 全部 CDC 收编在内。配置 (INJ_EN/FORCE/IRQEN) 为 mod 域影子 + mbus 域图像 (单一事实源在 mod 影子); 一次合法写经 req_t/req_edge 握手**两域同施**; sticky err/fault 在 mod 域 (站点 err 同域直入), W1C 经握手一次性掩码清除 (置位优先)。
- **INJ_POS 不同步 (设计取舍)**: pos 是准静态位置数据, 软件协议先写 pos 后开 en; en/force 经握手跨域, 开启沿即门控沿, pos 早已稳定 —— 省掉 1152b 同步链与 mod 影子 (面积大头), 存储仍有 mbus 域 reg_wrap 偶校验保护 (PERR3)。pos 写为 mbus 本地操作, 不占握手 (不会被忙丢)。
- **CDC 忙丢写**: mbus 零等待不能反压 → busy 时到达的写被**丢弃**, 置粘滞 WR_DROPPED (0xB4[1]); SW 契约: 相邻跨域写之间轮询 0xB4[0] CFG_BUSY = 0 (或按握手往返 ~3 mod + ~2 mbus 拍间隔)。
- **写 key**：`CFG_REGST`（0xB0）写保护，`wdata[3:0]` 必须为 4'b1010，否则整写忽略；`CFG_INJ_EN` 的 nibble 编码（1111/0000）本身也是写准入条件，非法码 nibble 拒绝载入（影子保持旧值）。
- **W1C**：STA_ERR / STA_FAULT / STA_PAR 为 RW1C——W1C 掩码锁存后随握手 req_edge 一次性清除, 置位优先；写后约 2~3 个 mbus 周期读回仍可能为 1。
- **静息读值**：无故障时 STA_PAR（0xAC）读回 0x2（bit1 反轨常为 1）。
- **命令在途奇偶**：apb2mbus 对 `{paddr, pwrite, pwdata}` 算 1bit 偶校验 `par` 同深度同步；各实例 ce 拍重组比对，失配 fail-safe：写不落任何寄存器、读回 0、置 PERR14（所有实例都检查，置位模式即诊断信息）。

#### 2.4.2 寄存器总表 (edc_core)

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
| --- | --- | --- | --- | --- |
| 0x00 / 0x04 / 0x08 | CFG_INJ_EN[2:0] | RW | 0x0 | 每站点 4bit 编码使能（1111=开/0000=关），6 站点/字；字 [2]=站点 12..17，[1]=6..11，[0]=0..5；非法码 nibble 拒绝写入（fail-safe 方向: 1bit 翻转→非法码→按关处理, fault 轨解除屏蔽） |
| 0x0C | CFG_INJ_FORCE | RW | 0x0 | 每站点强制报错 [17:0] |
| 0x10 + 8·s | CFG_INJ_POS[s] | RW | 0x0 | 每站点注错位置，64bit = 2 个 32bit 字（0x10..0x9F，s=0..17）；准静态不同步, mbus 域直出 |
| 0xA0 | STA_ERR | RW1C | 0x0 | err 轨粘滞状态（含注错）[17:0]，mod 域 sticky 的同步镜像 |
| 0xA4 | STA_FAULT | RW1C | 0x0 | fault 轨粘滞状态（organic）[17:0] |
| 0xA8 | CFG_IRQEN | RW | 0x0 | err 轨中断使能 [17:0] |
| 0xAC | STA_PAR | RW1C/R | 0x2 | 寄存器奇偶状态（bit1 为反轨，复位常读 0x2） |
| 0xB0 | CFG_REGST | W（key=0xA） | — | 寄存器奇偶自测控制，读回 0 |
| 0xB4 | STA_MISC | R/W1C | 0x0 | [0] CFG_BUSY (RO): 握手在途; [1] WR_DROPPED (W1C): 忙时写被丢 |
| 0xFC | ID | RO | 0xEDC01000\|IDX | 实例标识 |
| 其余 | — | — | — | 保留：读 0，写忽略 |

`[17:0]` 寄存器的 bit s 对应全局站点 s；[31:18] 保留，读 0 写忽略。GEN 方向站点恒不报错：SIDE=0 实例只有响应站 13..17 能置位/注错，SIDE=1 实例只有请求站 0..12，SIDE=2 全站点。

#### 2.4.3 位域详表

**CFG_INJ_EN[2:0]（0x00/0x04/0x08，RW，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| 每字 6 个 nibble，nibble n（bit 4n+3:4n） | en[s] | 站点 s = 字序号×6 + n 的编码使能：`4'b1111`=开（配合 CFG_INJ_POS 在 CHK 侧检查镜像上按位翻转），`4'b0000`=关；其余为非法码——**该 nibble 拒绝写入**（保持旧值），其余合法 nibble 正常写入 |
| 超出 NSITES 的 nibble | — | 拒绝写入 |

fail-safe 语义：任何 1bit 翻转 → 非法码 → 按关处理，注错失效且 fault 轨解除屏蔽（不永久屏蔽 organic fault），同时被影子寄存器奇偶（PERR7）捕获。

**CFG_INJ_FORCE（0x0C，RW，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [17:0] | force[s] | 1 = 强制站点 s 报错（不看 CFG_INJ_POS，也不受 CFG_INJ_EN 门控）；`force=1 且 inj_en=0` 时 ERR+FAULT 双轨置位，`inj_en=1` 时只报 ERR |
| [31:18] | — | 保留，读 0 写忽略 |

64bit 数据站点（s=5/15，DW+EDCW=71>64）无法经 CFG_INJ_POS 注校验位错，"任意错"注入只能用本寄存器。

**CFG_INJ_POS[s]（0x10+8·s 低字 / 0x14+8·s 高字，RW，复位 0，s=0..17）**

每站点 64bit 注错位置，仅在 `inj_en[s]=1` 时生效；低字 = `cfg_pos[s][31:0]`，高字 = `cfg_pos[s][63:32]`。

| 位 | 说明 |
| --- | --- |
| bit i（i < DW） | 翻转检查镜像的数据位 i |
| bit DW+j（DW+j < 64，j < EDCW） | 翻转检查镜像的校验位 j |
| 其余 | 无效 |

多个 bit 同时置 1 = 同时翻转多位（可构造 ≥2bit 错误；≥3bit 部分组合可能漏检，属编码特性）。DW/EDCW 见站点表：站点 0/1/8/9（awaddr/araddr 高低段）DW=20/EDCW=5；站点 2/10 DW=11/EDCW=4；站点 3/11 DW=10/EDCW=4；站点 4/12/14/17（id 类）DW=IDW；站点 5/15（wdata/rdata）DW=64/EDCW=7，校验位不可注；站点 6 DW=8/EDCW=4；站点 7 DW=1/EDCW=1；站点 13 DW=2/EDCW=3；站点 16 DW=3/EDCW=3。

**STA_ERR（0xA0，RW1C，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [17:0] | err[s] | 读：AXI 域 `err_st` 粘滞位的 2FF 同步值（含注错）。写：写 1 的位并入 `clr_mask`，随下一条命令在 AXI 域清除（置位优先） |
| [31:18] | — | 保留，读 0 写忽略 |

**STA_FAULT（0xA4，RW1C，复位 0）**

结构同 STA_ERR，对应 fault 轨：`fault_st[s]` 置位条件 = 站点 s syndrome 错且 `inj_en[s]=0`（organic）；注错使能的站点 fault 轨被屏蔽，读回恒 0。

**CFG_IRQEN（0xA8，RW，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [17:0] | irqen[s] | 1 = 站点 s 的 err 参与实例中断：`irq = \|(err_st & irqen)`（AXI 域计算，2FF 回 mbus 域输出）；只影响本实例 `irq`，不影响 esm_err/esm_fault |
| [31:18] | — | 保留，读 0 写忽略 |

**STA_PAR（0xAC，RW1C/R，复位读 0x2）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [0] | PAR_FAULT | 读：电平 = 所有 PERR 源之或 + 自测锁存。写 1：只清自测锁存（源仍置时读回保持 1） |
| [1] | PAR_FAULT_N | RO 反轨（双轨 ESM 输出 `reg_par_fault_n` 的回读），正常时 = ~bit0 |
| [16:2] | PERR14..PERR0 | W1C，bit = 2 + 组号：每位清除对应寄存器的奇偶粘滞。mbus 域组当拍直接清；mod 域组（7/8/9/11/12）经握手 req_edge 译码清（一个 SW 写，两域同步清除）；组 14（bit16）= 命令在途奇偶（APB→mbus，本域检查），W1C 当拍清 |
| [31:17] | — | 保留，读 0 |

PERR 组号：0=CFG_INJ_EN 图像（mbus）；1=CFG_INJ_FORCE 图像；2=CFG_IRQEN 图像；3=CFG_INJ_POS（mbus 本体）；4=**（退役）**原 CLR_MASK —— W1C 改锁存+req_edge 一次性掩码后无 mbus 域累加寄存器，组号保留不重排（bit6 恒 0，REGSEL=4 无目标）；5=STA_ERR 镜像（err_s2，mbus）；6=STA_FAULT 镜像（fault_s2）；7=inj_en_q 影子（mod）；8=inj_force_q 影子（mod）；9=irqen_q 影子（mod）；10=**（退役）**原 inj_pos_q 影子 —— pos 不同步后无 mod 域影子（bit12 恒 0）；11=err_st sticky（mod）；12=fault_st sticky（mod）；13=在途写锁存奇偶（mbus 域锁存通道，检查在 mbus 侧）；14=命令在途奇偶（APB→mbus，mbus 本域 ce 拍检查；bit16）。**2026-11-16 三轨统一：组 13/14 的在途事件本体不进 PAR_FAULT（bit0）电平与 reg_par_fault 轨，聚合走 esm_fault；诊断位 bit15/bit16 保留。**

**CFG_REGST（0xB0，W，读回 0）**

写保护：`wdata[3:0]` 必须为 4'b1010（key），否则整写忽略。

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [3:0] | KEY | 必须为 4'b1010 |
| [4] | REG_SELFTEST | 脉冲：对 REGSEL 选中的组注入校验错（只翻校验位，数据不污染）；REGSEL 0..3/5/6 在 mbus 图像/本体当拍注入，7..9/11/12 经握手在 mod 域注入，组 4/10 退役无目标，其余（13 在途锁存 / 14 / 15）忽略 |
| [5] | PAR_SELFTEST | 脉冲：只置自测锁存（"有 fault 无源" = ESM 服务程序的自检签名） |
| [11:8] | REGSEL | REG_SELFTEST 的目标组号 |
| 其余 | — | 忽略 |

**STA_MISC（0xB4，R/W1C，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [0] | CFG_BUSY | RO：跨域命令握手在途（req_t != ack_s2）；依赖前一笔的写先轮询此位为 0 |
| [1] | WR_DROPPED | W1C：CDC 忙时到达的有效写被丢弃（sticky，fail-visible） |

**ID（0xFC，RO）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [31:0] | id | `32'hEDC0_1000 \| IDX`（如 IDX=0 → 0xEDC01000）；只读，写忽略；软件可用低 8bit 反查实例号，常用于总线连通性自检 |

#### 2.4.4 edc_top 聚合器寄存器 (独立 mbus leaf, [NUM_CORE-1:0] 位图)

访问机制同通用约定 (单 mbus 域, 无 CDC; 同域直采粘滞)。sticky 无功能使能门控 (观测恒使能, fail-visible); sticky 位在 reg_wrap 内已双副本自愈, 无内部计数器, 不需 Q/Q_n 副本。

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
| --- | --- | --- | --- | --- |
| 0x00 | STA_ERR | RW1C | 0x0 | 各 core sticky err（真实总线数据错, 含注错归因; 置位优先于 W1C: 源在线清不掉, 撤源后可清） |
| 0x04 | STA_FAULT | RW1C | 0x0 | 各 core sticky fault（organic） |
| 0x08 | STA_RAWERR | RO | 0x0 | 各 core err 当前电平（区分"正在报"与"报过已被粘滞"） |
| 0x0C | STA_RAWFLT | RO | 0x0 | 各 core fault 当前电平 |
| 0x10 | STA_PARCORE | RW1C | 0x0 | 各 core 寄存器奇偶 sticky（源 = core reg_par_fault 电平; 先在 core 侧 W1C 撤源, 此处才可清） |
| 0x14 | STA_RAWPAR | RO | 0x0 | 各 core reg_par_fault 当前电平 |
| 0x18 | STA_PAR | RW1C/R | 0x2 | house 标准布局：[0] PAR_FAULT = 所有 PERR 源或 + 自测锁存 + 各 core 寄存器奇偶 sticky 或（**不含** ESM 自测掩码）；[1] PAR_FAULT_N（RO）；[7:2] PERR5..PERR0（W1C，bit=2+组号；单笔 W1C 同步重写本组 wrap 复原奇偶） |
| 0x1C | CFG_REGST | W（key=0xA） | — | [4] REG_SELFTEST（REGSEL 0..5）；[5] PAR_SELFTEST；读回 0 |
| 0x20 | STA_RAIL | RW1C | 0x0 | 各 core 输入轨互补违例 sticky（err/fault/par 任一对真/反轨同值; 置位优先, 线修复/释放后可清） |
| 0x24 | STA_RAWRAIL | RO | 0x0 | 输入轨互补违例当前电平 |
| 0x28 | CFG_ESMTEST | W（key=0xA）/R | 0x0 | **PATH_SELFTEST** ESM 通路自测掩码：[3:0] key（不符整写忽略）；[7:4] TST_MSK 带 key 装载（读回 = 当前掩码），bit0→esm_err / bit1→esm_fault / bit2→reg_par_fault / bit3→rail_fault，测试位 OR 进对应输出（只添警报不遮蔽；忘记释放 = 持续误报，key+0000 释放）。签名 = 通道报 1 而一切 STA 源读 0（"有 fault 无源"） |
| 0xFC | ID | RO | 0xEDC02000\|IDX | 聚合器标识 |

聚合器 PERR 组号：0=STA_ERR / 1=STA_FAULT / 2=命令在途奇偶 / 3=STA_PARCORE / 4=STA_RAIL / 5=CFG_ESMTEST。**2026-11-16 三轨统一：组 2 在途事件粘滞（cmd_r）不进 PAR_FAULT 电平与 reg_par_fault 轨，聚合走 esm_fault（组 2 wrap 存储奇偶仍属寄存器面）；STA_PAR bit4 诊断读出不变。**

**ESM 单端集成契约（2026-11-09）**：ESM 输入为单端时连四根正轨，四根 `*_n` 悬空保留（端口不删）；core→top 段六根双轨必须照常全接（互补检查不受影响）。top→ESM 末段在线双轨检查随 `_n` 一起失效（残余，与片内其他单轨网络同级），潜藏故障覆盖改为**周期 PATH_SELFTEST**：装载 msk=1111 → ESM 期望四通道报警 → 装载 0000 → 期望回 0（tie-0/tie-1 双向都抓）；诊断间隔 DTI 由 ESM 周期任务定义并写入 safety case。

### 2.5 信息来源

- `2.parity/rtl/edc_core.sv`：单口旁路监控 IP 的参数、SIDE 角色语义、端口、子模块例化（文件头注释含站点表与 user 位布局）。
- `2.parity/rtl/edc_top.sv`：聚合器参数、端口、per-core sticky / PARCORE / rail 校验与寄存器地图（文件头注释）。
- `2.parity/rtl/edc_regfile.sv`：寄存器地图、位域、PERR 分组、双域 CDC（req_t 握手/忙丢/复位方案）、key/W1C/奇偶机制（文件头注释 + RTL 实现）。
- `2.parity/doc/edc_regfile.md`：apb2mbus 交互时序与寄存器逐条说明、访问示例。
- `2.parity/doc/design_spec.md`：架构、EDC 编码、站点划分、双轨语义、集成约束与已知限制。
- 子模块一句话描述取自 `rtl/edc_site.sv` / `edc_chk_req.sv` / `edc_chk_rsp.sv` / `edc_gen.sv` 文件头注释。

---

## 3. 3.ia_bus_timeout — ia_bus_timeo (IA 总线超时监视)

### 3.1 概述

**两级独立 IP 架构 (2026-11-08, 集成范例 = 2.parity edc_core/edc_top)**: 每个被监视的 AXI4 接口例化一个 `ia_bus_timeo_core` (单口超时监视 leaf), 各 core 的 ESM 双轨再接 `ia_bus_timeo_top` (独立 mbus leaf 聚合器) 汇总送 ESM。本设计为互连总线超时监视器（参考 TI Hercules RM57Lx TRM SPNU562A ch.3 SCM / ch.4.3.5）：在 `axi_clk` 域对单个 AXI4 接口的握手信号做 req2accept / req2resp 超时监视（RD+WR 两条流），真实超时以 `esm_err` 双轨电平上报；监视器自身完整性故障以 `esm_fault` 双轨粘滞上报；寄存器奇偶故障以 `reg_par_fault` 双轨上报——三类事件送**不同** ESM 组（坏监视器与抓到的总线超时绝不可混）。

- `ia_bus_timeo_core` (顶层 `rtl/ia_bus_timeo_core.sv`): = `ia_bus_timeo_regfile`（SCM 寄存器模型, mbus leaf, mbus↔aclk CDC 全部内置, 逐寄存器 reg_wrap 奇偶保护）+ `ia_bus_timeo_mon`（axi_clk 域超时监视核, 纯观测 tap, 含监视计数/比较与 FuSa 完整性自检）打包成一个 mbus 叶端 IP。
- `ia_bus_timeo_top` (顶层 `rtl/ia_bus_timeo_top.sv`): 镜像 2.parity edc_top 的轨校验版聚合器 —— per-core sticky status (STA_ERR/STA_FAULT, 再进 core 查流级明细 SCMIAERR0/1STAT / SCMIAFUSRC)、per-core 寄存器奇偶 sticky (STA_PARCORE)、输入轨互补校验 (STA_RAIL + rail_fault 双轨)、聚合 fault 双轨送 ESM (四对, 含 rail)。不接入任何 AXI 信号。
- 总线接口：mbus leaf 寄存器面（单拍 `ce`、零等待、`addr[15:8]`=实例号、命令在途奇偶 `par`、读回程奇偶 `rpar`、无 wait/error 通道）；被监视面为 AXI4 握手信号（只观测，不插入路径）。
- ESM 双轨输出 (mbus_clk 域, 来自 regfile 的 rail_s2 寄存器面镜像, 奇偶保护存储 —— 聚合器同域直采, 不再另起同步链): `esm_err/_n`（真实总线超时 = esm_err 电平）、`esm_fault/_n`（监视器完整性故障 = esm_fault 粘滞）、`reg_par_fault/_n`（寄存器面奇偶故障）。

### 3.2 参数 (Parameters)

ia_bus_timeo_core 的全部 parameter：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `OTD_MAX` | 8 | outstanding 饱和深度（≥1） |
| `OTD_W` | `$clog2(OTD_MAX+1)` | 深度位宽（默认 4） |
| `REQ2ACCEPT_RST` | 16'h000F | SCMTHRESH0（req2accept 阈值）复位值，非零 |
| `REQ2RESP_RST` | 16'h00FF | SCMTHRESH1（req2resp 阈值）复位值，非零 |
| `IDX` | 0 | mbus 实例号（0–255；`addr[15:8]` 须等于 IDX 才译码本实例） |

每实例固定两条流（RD+WR），v1 的多主控向量参数 NUM_M 已随单口化撤销。ia_bus_timeo_top 的 parameter：`IDX`（默认 0）与 `NUM_CORE`（默认 2，**约束 1..32**）。

### 3.3 IO 接口 (Ports)

#### 3.3.1 ia_bus_timeo_core — mbus leaf（mbus_clk 域）

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `mbus_clk` | input | 1 | mbus 时钟 |
| `mbus_rstn` | input | 1 | mbus 域复位，异步断言、低有效 |
| `mbus_ce` | input | 1 | 单拍选通（chip enable 脉冲） |
| `mbus_wr` | input | 1 | 1=写 / 0=读 |
| `mbus_addr` | input | 16 | [15:8]=实例号（== IDX），[7:0]=字节偏移，字对齐访问 |
| `mbus_wdata` | input | 32 | 写数据 |
| `mbus_par` | input | 1 | 命令在途奇偶 `^({addr, wr, wdata})`，每次 ce 都检查 |
| `mbus_rdata` | output | 32 | 读数据，组合返回、零等待（ce 当拍有效；未选中/坏奇偶读 0，集成侧按位 OR 汇聚） |
| `mbus_rpar` | output | 1 | 读回程偶校验 `^mbus_rdata`，无条件组合驱动（mbus leaf 契约） |

#### 3.3.2 ia_bus_timeo_core — 监视时钟 / 复位

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `axi_clk` | input | 1 | 监视器时钟（= 被监视 AXI 时钟域） |
| `axi_rstn` | input | 1 | 监视域引擎裸复位，异步断言、**低有效**（2026-11-07 全仓统一低有效清仓）；在 core 顶层经 `u_axi_rst` 同步到 `axi_clk` 后只给 mon，regfile axi 域不使用它 |
| `scan_mode` | input | 1 | DFT：旁路 core 顶层 `u_axi_rst` / `u_axi_reg_rst` 两路复位同步 |

#### 3.3.3 ia_bus_timeo_core — AXI4 观测口（axi_clk 域，只观测，标量 tap）

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `axi_arvalid` / `axi_arready` | input | 1 | AR 握手 |
| `axi_rvalid` / `axi_rready` / `axi_rlast` | input | 1 | R 握手 |
| `axi_awvalid` / `axi_awready` | input | 1 | AW 握手 |
| `axi_wvalid` / `axi_wready` / `axi_wlast` | input | 1 | W 握手 |
| `axi_bvalid` / `axi_bready` | input | 1 | B 握手 |

#### 3.3.4 ia_bus_timeo_core — ESM 输出（双轨，mbus_clk 域）

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `esm_err` / `esm_err_n` | output | 1 / 1 | 真实总线超时（esm_err 电平）；真轨同时是聚合器的每 core 输入 |
| `esm_fault` / `esm_fault_n` | output | 1 / 1 | 监视器自身故障：完整性（esm_fault 粘滞）∨ 在途命令奇偶事件（2026-11-16 三轨统一折入） |
| `reg_par_fault` / `reg_par_fault_n` | output | 1 / 1 | regfile 寄存器面奇偶故障（存储型 PERR + 自测锁存，**不含在途事件**），粘滞 |

#### 3.3.5 ia_bus_timeo_top — 聚合器端口（单 mbus 域）

同 2.3.5 edc_top：`mbus_clk`/`mbus_rstn` + mbus leaf（含 rpar）+ `core_err_i/_n`、`core_fault_i/_n`、`core_par_i/_n`（[NUM_CORE-1:0]）+ 聚合 ESM 四对双轨输出（`esm_err/_n`、`esm_fault/_n`、`reg_par_fault/_n`、`rail_fault/_n`）。core_*_i/_n 是各 core regfile（mbus_clk 域）的寄存器输出，同域直采粘滞，无需同步器。

### 3.4 寄存器 (Register Map)

#### 3.4.1 总线访问机制

- mbus leaf（协议同 apb2mbus 桥）：`ce` 单拍、`addr[15:8]`=实例号（须等于参数 IDX）、`addr[7:0]`=字节偏移；读数据组合返回、零等待；所有访问必须字对齐。**合法偏移只有 0x00–0x28 与 0xFC（ID）；0x2C–0xFB 整段为保留空洞**（读 0 / 写忽略 / 不发起 CDC 命令；2026-12-03 修复：`range_ok` 改比 `addr[7:2]`，此前 `addr[7:6]` 不参与译码、0x40/0x80/0xC0 起的偏移镜像到 0x00–0x28）。
- **无 wait/error 通道**：非对齐/越界/写只读访问被静默忽略（SW bug，对应旧 APB pslverr 场景）；`par = ^{addr, wr, wdata}` 命令在途奇偶在**每次 ce 都检查**（与实例号译码无关），坏奇偶写被阻断（无任何副作用）、坏奇偶读门控为 0，并锁存 PERR_CMD（组 10，STA_PAR bit12）。
- **写 key**：SCMCNTRL（0x10）要求 `wdata[7:4] = 4'b1010`（本地 key），且 ENA 码字必须合法（0xF/0x0），否则整个写被忽略（regfile + 监视器双重检查）；CFG_REGST（0x28）用 house key `wdata[3:0] = 4'b1010`（独立于 SCMCNTRL 的 key 位置），错 key 写静默丢弃。
- **W1C**：SCMIAERR0STAT / SCMIAERR1STAT / SCMIAFUSTAT / SCMIAFUSRC / STA_PAR 为 W1C/R；W1C 恒有 CPU 优先于并发错误置位（TI TRM 3.2.2），源仍存活时下一拍重新置位。
- **CDC 忙丢写**：mbus 零等待、写不阻塞；配置写经单飞 toggle 握手跨域（~3 aclk + ~2 mbus 拍），CFG_BUSY=1 期间到达的有效写被**丢弃**并置粘滞 WR_DROPPED（fail-visible）；依赖前一笔的写必须先轮询 SCMIAFUSTAT[4] CFG_BUSY=0。
- **静息读值**：无故障时 STA_PAR（0x24）读回 0x2（bit1 反轨常为 1）。
- 复位：core 顶层双 `fusa_rst_sync` = `u_axi_rst` (`axi_rstn` → `axi_clk`，给 mon) + `u_axi_reg_rst` (`mbus_rstn` → `axi_clk`，给 regfile axi 域)，下层不再自行例化；axi 域单独复位仅重启 mon，regfile 配置影子与 sticky 故障保留，sticky 由 W1C 清。`mbus_rstn` 为 regfile 两域的全局复位，两域同清以保持 CDC toggle 握手对齐。

#### 3.4.2 寄存器总表（ia_bus_timeo_core）

11 个 32 位寄存器（0x00–0x28）+ ID 殿后 0xFC。house standard 布局：**STA_PAR 倒数第 3（0x24）、CFG_REGST 倒数第 2（0x28）、ID 殿后（0xFC）**。每实例固定两条流（bit0=RD、bit1=WR）。

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
| --- | --- | --- | --- | --- |
| 0x00 | SCMIAERR0STAT | W1C/R | 0x00000000 | [1:0] req2accept 超时状态（sticky，W1C）；bit0=读流，bit1=写流 |
| 0x04 | SCMIAERR1STAT | W1C/R | 0x00000000 | [1:0] req2resp 超时状态（sticky，W1C） |
| 0x08 | SCMIASTAT | R | — | [1:0] IA 活动（pending 事务），动态值 |
| 0x0C | SCMOTD | R | — | [2·OTD_W-1:0] 每流 outstanding 深度（低半=RD，高半=WR），动态值 |
| 0x10 | SCMCNTRL | W/R | 0x0000000F | [7:4] KEY=0xA；[3:0] ENA 编码使能；[8] TO_CLR / [9] SELFTEST / [10] FU_SELFTEST 脉冲 |
| 0x14 | SCMTHRESH0 | W/R | 0x0000000F | [15:0] REQ2ACCEPT_MAX（req2accept 阈值） |
| 0x18 | SCMTHRESH1 | W/R | 0x000000FF | [15:0] REQ2RESP_MAX（req2resp 阈值） |
| 0x1C | SCMIAFUSTAT | W1C/R | 0x00000000 | [0] FU_FAULT（W1C）；[1] FU_FAULT_N / [2] ERR_EVENT / [3] ERR_EVENT_N（RO 双轨）；[4] CFG_BUSY（RO）；[5] WR_DROPPED（W1C） |
| 0x20 | SCMIAFUSRC | W1C/R | 0x00000000 | [6:0] 完整性故障源（非零写同时清 FU_FAULT + FUSRC） |
| 0x24 | STA_PAR | W1C/R | 0x00000002 | 寄存器奇偶状态（house standard）：[0] PAR_FAULT（寄存器面，在途事件不进电平，2026-11-16 三轨统一）/ [1] PAR_FAULT_N / [12:2] PERR（bit = 2+组号）；静息读 0x2 |
| 0x28 | CFG_REGST | WO | — | 寄存器奇偶自检控制（house key [3:0]=1010）：[4] REG_SELFTEST + [11:8] REGSEL + [5] PAR_SELFTEST；读恒 0 |
| 0xFC | ID | R | 0x4941_0002 | "IA" v1.3 单口两流版（house standard 殿后；v1 多主端口向量版=0x4941_0001）；仅 `addr[7:0]==8'hFC` 精确译码，0x2C–0xFB 整段为保留空洞、读 0（2026-12-03 起） |

#### 3.4.3 位域详表

**SCMIAERR0STAT（0x00，W1C/R，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [1:0] | r2a_err | req2accept 超时状态（sticky）。bit0 = 读流，bit1 = 写流；写 1 清除 |
| [31:2] | — | 保留，读 0 |

**SCMIAERR1STAT（0x04，W1C/R，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [1:0] | r2r_err | req2resp 超时状态（sticky），位分配同 0x00；写 1 清除 |
| [31:2] | — | 保留，读 0 |

**SCMIASTAT（0x08，R，动态值）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [1:0] | ia_active | 各流 IA 活动（pending 事务），动态值；写被静默忽略（RO） |
| [31:2] | — | 保留，读 0 |

**SCMOTD（0x0C，R，动态值）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [2·OTD_W-1:0] | otd | 每流 outstanding 深度（每流 OTD_W bit，低半=RD，高半=WR），动态值；写被静默忽略（RO） |
| [31:2·OTD_W] | — | 保留，读 0 |

**SCMCNTRL（0x10，W/R，复位 0x0000000F）**

| 位 | 字段 | 属性 | 说明 |
| --- | --- | --- | --- |
| [7:4] | KEY | W | 必须为 `4'b1010`（0xA），否则整个写被忽略；只写不读（读 0） |
| [3:0] | ENA | W/R | 使能码字：`0xF` 开 / `0x0` 关；非法码字被拒绝（回读显示未变的码字，回读值为监视侧 ena_rd 有效码字） |
| [8] | TO_CLR | W（脉冲） | 1-aclk-拍脉冲，重启实时计数器；**动作写必须保 ENA=0xF**（典型值 0x1A0） |
| [9] | SELFTEST | W（脉冲） | 强制比较器触发，证明 esm_err 上报链路（含双轨） |
| [10] | FU_SELFTEST | W（脉冲） | 强制 esm_fault 但不锁存 fu_src，证明监控故障上报链路 |
| 其余 | — | — | 读 0 |

脉冲位只在写当拍起作用，读回恒 0。

**SCMTHRESH0（0x14，W/R，复位 0x0000000F）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [15:0] | REQ2ACCEPT_MAX | req2accept 超时阈值；写经 CDC 握手生效，任意阈值写重发完整 {ena, thr_a, thr_r} 三元组给监视器 |
| [31:16] | — | 保留，读 0 |

**SCMTHRESH1（0x18，W/R，复位 0x000000FF）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [15:0] | REQ2RESP_MAX | req2resp 超时阈值；生效机制同 SCMTHRESH0 |
| [31:16] | — | 保留，读 0 |

**SCMIAFUSTAT（0x1C，W1C/R，复位 0）**

| 位 | 字段 | 属性 | 说明 |
| --- | --- | --- | --- |
| [0] | FU_FAULT | W1C/R | 监控完整性故障（sticky），写 1 清除 |
| [1] | FU_FAULT_N | R | FU_FAULT 双轨补码，恒等 ~[0] |
| [2] | ERR_EVENT | R | 真实总线超时事件电平 |
| [3] | ERR_EVENT_N | R | ERR_EVENT 双轨补码，恒等 ~[2] |
| [4] | CFG_BUSY | R | 配置写 CDC 在途（req_t != ack_t_s2）；依赖前一次写的后续写必须先轮询此位为 0 |
| [5] | WR_DROPPED | W1C/R | CDC 忙时的写被丢弃（sticky，fail-visible）；写 bit5=1 清除；与置位互斥（置位优先） |

软件可用 [1]≠~[0] 或 [3]≠~[2] 判定传输/接线故障。

**SCMIAFUSRC（0x20，W1C/R，复位 0）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [0] | ENA | 使能码字完整性故障 |
| [1] | THRA | req2accept 阈值副本失配 |
| [2] | THRR | req2resp 阈值副本失配 |
| [3] | CNT | 计数器/深度副本失配 |
| [4] | CMP | 双比较器分歧 |
| [5] | STAT | 状态副本失配 |
| [6] | OTDSAT | outstanding 账本饱和丢递增（OTD_MAX 时同拍又来握手）→ 深度计数不可信；置位同时拉 FU_FAULT；SW 应 quiesce 主控 + TO_CLR 重启账本 |
| [31:7] | — | 保留，读 0 |

写入非零值同时清除 FU_FAULT 与全部故障源位；仍存活的故障源下一拍重新置位。

**STA_PAR（0x24，W1C/R，复位读 0x2，house standard 布局）**

| 位 | 字段 | 属性 | 说明 |
| --- | --- | --- | --- |
| [0] | PAR_FAULT | R（电平）/ W1C | 寄存器面奇偶故障 = 存储型 PERR 位与自检锁存的 OR（**组 9/10 在途事件不在电平，走 esm_fault**，2026-11-16 三轨统一）；直连 ESM 双轨 reg_par_fault/_n。写 [0] 仅清除自检锁存 |
| [1] | PAR_FAULT_N | R | PAR_FAULT 双轨补码 |
| [12:2] | PERR10..PERR0 | W1C/R | 每组奇偶错误，**bit = 2+组号**：组 k = 偏移 0x4·k 的寄存器（组 4..6 = mbus 镜像 + aclk 影子两处 sticky 汇总）；组 9 = 在途写锁存奇偶（latch lane，无注错目标）；组 10 = PERR_CMD mbus 命令奇偶（W=1 wrap，写 bit12 是一次 wrap 重写、重算奇偶）。坏奇偶写被阻断、坏奇偶读门控为 0。**组 9/10 在途事件本体不进 PAR_FAULT 电平与 reg_par_fault 轨，聚合走 esm_fault（2026-11-16 三轨统一；诊断位不变）** |
| [31:13] | — | 保留，读 0 | |

每个 PERR 位清除对应组在**两个域**的 sticky（mbus 镜像同拍、aclk 影子经握手 req_edge 拍）；故障仍存活时重新置位。

**CFG_REGST（0x28，WO，读恒 0，house standard）**

| 位 | 字段 | 属性 | 说明 |
| --- | --- | --- | --- |
| [3:0] | KEY | W | 必须为 `4'b1010`（house key，非 SCMCNTRL [7:4] 位置），否则整个写被静默丢弃（无副作用、无锁存） |
| [4] | REG_SELFTEST | W（脉冲） | 逐组奇偶注入：翻转 REGSEL 所选组的奇偶位（数据不动），经存储+比较器+sticky+ESM 完整链路上报 |
| [5] | PAR_SELFTEST | W（脉冲） | 强制 PAR_FAULT 但不置任何 PERR 位（"fault 无源" = ESM 服务程序的自检签名；典型写值 0x2A） |
| [11:8] | REGSEL | W | REG_SELFTEST 目标组号（0–10 = 偏移 0x4·k 的寄存器，10 = CMD wrap；9 = 在途锁存 lane、无注错目标、忽略），>10 时注入被忽略 |
| 其余 | — | — | 忽略 |

典型写值：组 k 注入 `0x1A | (k << 8)`，PAR_SELFTEST `0x2A`。

**ID（0xFC，R，复位 0x4941_0002）**

| 位 | 字段 | 说明 |
| --- | --- | --- |
| [31:0] | id | 0x4941_0002（"IA" v1.3 单口两流版，house standard 殿后）；只读 |

#### 3.4.4 ia_bus_timeo_top 聚合器寄存器（独立 mbus leaf, [NUM_CORE-1:0] 位图）

布局与 2.4.4 edc_top 完全同构（镜像轨校验版）：0x00 STA_ERR / 0x04 STA_FAULT（RW1C per-core sticky）, 0x08 STA_RAWERR / 0x0C STA_RAWFLT（RO 当前电平）, 0x10 STA_PARCORE / 0x14 STA_RAWPAR（per-core 寄存器奇偶）, 0x18 STA_PAR（[0]/[1]/[7:2] PERR5..0, 组 0=STA_ERR 1=STA_FAULT 2=命令在途（事件本体走 esm_fault，三轨统一） 3=STA_PARCORE 4=STA_RAIL 5=CFG_ESMTEST）, 0x1C CFG_REGST（REGSEL 0..5）, 0x20 STA_RAIL / 0x24 STA_RAWRAIL（输入轨互补违例）, 0x28 CFG_ESMTEST（PATH_SELFTEST keyed 掩码, 同 2.4.4）, 0xFC ID = `0x4941_2000 | IDX`（"IA" 聚合器版）。ESM 单端集成契约亦同 2.4.4。语义细节见 2.4.4。

### 3.5 信息来源

- `3.ia_bus_timeout/rtl/ia_bus_timeo_core.sv`：单口监视 leaf 的参数、端口、两级架构与复位约束（文件头注释）。
- `3.ia_bus_timeout/rtl/ia_bus_timeo_top.sv`：聚合器参数、端口、per-core sticky / PARCORE / rail 校验与寄存器地图（文件头注释）。
- `3.ia_bus_timeout/rtl/ia_bus_timeo_regfile.sv`：寄存器地图、位域、CDC 结构、寄存器奇偶分组与 key/W1C/忙丢写机制（文件头注释 + RTL 实现）。
- `3.ia_bus_timeout/rtl/ia_bus_timeo_mon.sv`：axi_clk 域监视核（计数/比较/FuSa 完整性层）。
- `3.ia_bus_timeout/doc/ia_bus_timeo_regfile.md`：寄存器逐条说明、CDC 设计、奇偶 FuSa 监测、软件使用指南与参数约束（参考 TI Hercules RM57Lx TRM SPNU562A ch.3 SCM 寄存器模型）。

---

## 4. 5.cmm — cmm (时钟监视器, N_DUT 通道窗口比值测量)

### 4.1 概述

cmm (Clock Monitor Module) 是多通道时钟监视器 (SIL2 取向): 用两路可选参考时钟之一 (refclk0/refclk1, 由 GCTRL.REFSEL 选择) 监视 N_DUT 路被测时钟; 测量机制为每通道预分频边沿在参考窗口内计数, 窗口边界比较带去抖 (FAIL_FREQ) 外加无边沿超时 (DEAD)。

**首边沿布防 (first-edge arming)**: 每通道带 `armed` 标志 (Q/Q_n 双轨), 在复位/解除 (disarm) 后**首个同步化 DUT 边沿**置位, 仅被 "EN 关闭 | TST_CLR" 清零 —— 时钟死亡**不**清 armed (DEAD 的契约就是"失去一个曾经存在的时钟")。未布防通道完全静默: 无边沿计数器冻结在 0 且 dead_lvl 被屏蔽 (无 DEAD), 窗口不参与判决 (无 FAIL_FREQ)。由此消灭启动竞态: refclk 先就绪而 DUT 时钟 (PLL/门控) 后到, 不产生任何假告警; 首个边沿一到即布防并加入正常窗口判决, 无需任何 W1C/TST_CLR。**NEVER_ARMED 看门狗** (FUSTAT[10], 标量): 使能通道在 FSM 进 RUN 后 ≈(N_DEB+1) 个窗口内始终未布防 → 完整性故障 (堵住"时钟门永远没开"这一 A1 单独留下的静默角落); 诊断读 ARMED (0x3C), 0 位即从未到来的通道。

测量原理 (窗口比值计数, 据 cmm_core 头注释): 每路 DUT 时钟在**各自时钟域**做自由运行 2^(PSC+1) 预分频 (无复位, 相位无关), 所得方波经 2FF 同步进 clk_ref 并做边沿检测; 在共享参考窗口 (N_WIN 个参考周期) 内按通道计数, 期望计数值 = N_WIN · f_dut / (f_ref · 2^(PSC_ch+1)); 每通道以各自的 [WIN_LO, WIN_HI] 窗口计数上下限做 min/max 频率监视。PSC 选取须满足 f_dut/2^(PSC+1) ≤ f_ref/4 (2FF + 边沿检测的 Nyquist 约束)。只有"窗口起点已布防且期间无 disarm"的窗口 (aw_hold) 才参与 FAIL_FREQ 去抖计数或刷新; 未判决窗口既不累加也不刷新, disarm 将去抖计数重装 N_DEB (每次 (重)布防都从全新去抖开始)。

总线接口: mbus 叶子节点 (零等待从机; ce 单拍脉冲, addr[15:8]=实例号 (== IDX), addr[7:0]=字节偏移; 每条命令带在途奇偶 par = ^{addr, wr, wdata})。配置经一次性 toggle 握手 CDC 送入 clk_ref 域。

顶层文件 `5.cmm/rtl/cmm_top.sv`, 模块名 `cmm_top`; 内部含测量核 `cmm_core` (单实例, 全部 N_DUT 通道向量化处理) 与寄存器面 `cmm_regfile` (mbus 域寄存器 + clk_ref 配置影子 wrap + 配置通路活性监视)。窗口发生器为双轨 16-bit 计数器, 生命周期 FSM 为 one-hot ARM/RUN/ERR; 全部状态锁存为"值 + 反相副本"双轨、heal-to-SET 自愈。

安全输出 (全部电平、双轨; 2026-11-13 三轨统一改名 cmm_err/cmm_fu → esm_err/esm_fault): `nerr_n` (→ PMIC, 低有效, 2FF 滤波, 任一告警/完整性故障锁存期间保持); `esm_err/_n` (任一通道告警 FAIL_FREQ/DEAD = 监控职责错误 → ESM); `esm_fault/_n` (监视器自身完整性故障: 计数器副本 (含 armed 标志副本对)/比较不一致/窗口副本/预分频副本/EN 码字/FSM 非法态/NEVER_ARMED/配置影子奇偶/key 违例/**在途命令奇偶 PERR11/PERR12 (经 2FF 同步折入)** → ESM); `reg_par_fault/_n` (寄存器面奇偶, mbus 域, **不含在途事件** → ESM); `cfg_hang/_n` (配置通路活性: ack 超时/参考窗停滞/写丢弃 → ESM)。

**门控 DUT 时钟集成 (EN_RST, TI DCC 式软使能)**: 处在上电时钟门控之后的通道以例化参数 EN_RST nibble = 4'h0 集成 —— 该通道**生而解除布防** (born disarmed), SW 开门前全程静默 (无启动竞态、无 NEVER_ARMED); 硬件与门控控制**零耦合** (无 gate_disarm 端口), 次序由软件契约保证: 开门 → 写 EN=1111 → 首边沿布防 (全新 N_DEB 去抖); 关门前先写 EN=0000 再关门。协议细节与时序见 `cmm_sil2_design.md` §7.1 / `cmm_timing_sw_guide.md` §6.6。

### 4.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
|------|--------|------|
| N_DUT | 16 | 被测通道数 (1..16); 决定寄存器打包 (FUSRC0/1 nibble, DUT_PSC 位宽) 与 ID[7:0] |
| N_WIN | 32768 | 参考窗口长度 [ref cycles]; 检测时间量子, 窗口时长 = N_WIN/f_ref (24 MHz 时 1.365 ms) |
| WIN_LO_RST | 12'd1621 | 每通道窗口计数下限 (CHi_LO) 复位值 [edges]; 按 dut=20 MHz/PSC=3 (E=1706.7, ±5%) 定 |
| WIN_HI_RST | 12'd1792 | 每通道窗口计数上限 (CHi_HI) 复位值 [edges] |
| NDEAD_RST | 12'd4095 | 每通道无边沿超时 (CHi_DEAD) 复位值 [ref cycles]; 故意取最大值 (宽松), 量产按 ≈2× 最慢合法边沿间隔编程 |
| N_DEB | 2'd3 | FAIL_FREQ 去抖 [windows]: 连续坏窗口数才报警; 2-bit 计数器, 最大 3; 以检测时间换瞬态容忍 (吸收 N_DEB−1 个孤立坏窗); **同时是 NEVER_ARMED 看门狗去抖** (FSM 进 RUN 后 ≈(N_DEB+1) 个窗口未布防即报 FUSTAT[10]) |
| WKEY | 4'h5 | 带 key 写寄存器的 key, 占 wdata[31:28]; 作用范围 GCTRL/FORCE/CH 空间 (见 4.4); 错 key → 整写拒绝 + REG_PROT |
| DUT_PSC | {N_DUT{4'd3}} | 每通道预分频档位, 向量宽 4·N_DUT bit, 布局 **[4·i +: 4] = 通道 i 的 PSC** (通道 0 占最低 nibble); 方波频率 = clk_dut / 2^(PSC+1); 规则: 满足 f_dut/2^(PSC+1) ≤ f_ref/4 的最小 PSC, 再校验 E·1.05 < 2^CNT_W |
| EN_RST | {16{4'hF}} | 每通道编码使能的**复位值** nibble, 布局 [4·i +: 4] = 通道 i: F = 复位即使能, **0 = 生而解除布防** (上电时钟门控后通道的集成方式, 见 4.1 门控集成段); ENLO 复位 = EN_RST[31:0], ENHI 复位 = EN_RST[63:32]; 超出 N_DUT 的 nibble 忽略 |
| HANG_TO | 1024 | 配置 CDC req/ack 握手看门狗超时 [mbus cycles] → CFG_HANG; 须 ≫ 握手最坏延迟 (约 6 个 ref 周期); 1024 @ 48 MHz ≈ 21 µs |
| WIN_ALIVE_MAX | 131072 | 窗口活性看门狗超时 [mbus cycles] → REF_STALE; 须大于一个窗口折成的 mbus 周期数; 131072 @ 48 MHz ≈ 2.7 ms ≈ 2 个窗口 @ 24 MHz ref |
| IDX | 0 | mbus 实例号; addr[15:8] == IDX 时本叶响应 |

注: `CNT_W = 12` 是 cmm_top 内 localparam (非 parameter, 不可例化覆盖), 是边沿/影子/无边沿计数器与 WIN_LO/HI/DEAD 寄存器字段位宽; 固定 12 以保持 16 通道 × 12-bit 的通道寄存器打包 (约束 E·1.05 < 4096)。

### 4.3 IO 接口 (Ports)

参考时钟与复位:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| refclk0 | input | 1 | 参考时钟 0 |
| refclk1 | input | 1 | 参考时钟 1; clk_ref = cfg_refsel ? refclk1 : refclk0 为纯组合选择, REFSEL 准静态 (带 key 寄存器); 切换协议: 禁所有 EN → 写 REFSEL → TST_CLR → 重使能 |

**复位方案 (规则 26)**: `rst_n`/`ref_rstn` 独立复位端口已删除；`cmm_top` 的 `u_ref_rst` 将 `mbus_rstn` 同步到所选 `clk_ref`，生成 `ref_rstn_s`，统一复位 core FSM 与 regfile clk_ref 域配置影子/sticky，下层不再自行例化 `fusa_rst_sync`；`scan_mode` 旁路此同步器。`mbus_rstn` 在 mbus 域裸用，是两域寄存器的全局复位；sticky 故障运行期按既有 W1C/TST_CLR 软件契约清除。

被测时钟:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| clk_dut | input | N_DUT | 被测时钟向量; 每通道是独立时钟域 (各自域内预分频) |

mbus 配置接口 (mbus_clk 域):

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| mbus_clk | input | 1 | mbus 时钟 |
| mbus_rstn | input | 1 | mbus 域复位 (低有效)，在 mbus 域裸用；同时经 `u_ref_rst` 同步到 `clk_ref`，是整个监视器的唯一复位源 |
| mbus_ce | input | 1 | 命令使能, 单拍脉冲 |
| mbus_wr | input | 1 | 写选通 |
| mbus_addr | input | 16 | [15:8]=实例号, [7:0]=字节偏移 ([1:0] 由上游 apb2mbus 桥保证为 00) |
| mbus_wdata | input | 32 | 写数据 |
| mbus_par | input | 1 | 命令在途奇偶 = ^{addr, wr, wdata}; ce 时检查, 所有实例都检查 |
| mbus_rdata | output | 32 | 读数据 (组合; 未选中或命令奇偶错时读 0) |
| mbus_rpar | output | 1 | 读回程偶校验 ^mbus_rdata, 无条件组合驱动 (mbus leaf 契约, 2026-11-08 增) |

安全输出:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| nerr_n | output | 1 | → PMIC; 低有效电平, 合并告警经 2FF 毛刺滤波, 任一告警/完整性故障锁存期间保持 |
| esm_err | output | 1 | 双轨正轨 → ESM: 任一通道告警 (FAIL_FREQ/DEAD) |
| esm_err_n | output | 1 | esm_err 反相轨 |
| esm_fault | output | 1 | 双轨正轨 → ESM: 监视器完整性故障 (计数器副本/比较不一致/窗口副本/预分频副本/EN 码字/FSM/配置影子奇偶/key 违例) |
| esm_fault_n | output | 1 | esm_fault 反相轨 |
| reg_par_fault | output | 1 | 双轨正轨 → ESM: 寄存器奇偶故障 (mbus 域, regfile) |
| reg_par_fault_n | output | 1 | reg_par_fault 反相轨 |
| cfg_hang | output | 1 | 双轨正轨 → ESM: 配置通路活性故障 (ack 超时 CFG_HANG / 参考窗停滞 REF_STALE / 写丢弃 WR_DROPPED) |
| cfg_hang_n | output | 1 | cfg_hang 反相轨 |
| cmm_active | output | 1 | 监视已布防且运行中 (FSM == RUN) |

### 4.4 寄存器 (Register Map)

**总线访问机制**

- **实例选择与命令奇偶**: addr[15:8] == IDX 时本叶选中; 主机每条命令驱动 par = ^{addr[15:0], wr, wdata}; 奇偶错 → 写被阻塞, 读回 0, PERR_CMD (STA_PAR[14]) 锁存。
- **写 key (WKEY)**: GCTRL / FORCE / CH 通道空间 (0x40+) 为 keyed 寄存器, 要求 wdata[31:28] == WKEY (默认 4'h5), 否则**整写拒绝** + REG_PROT (FUSTAT[6])。CFG_REGST (0x38) 使用 house key **wdata[3:0] = 4'b1010**, 不在 WKEY[31:28] 空间, 错 key 同样整写拒绝 + REG_PROT。
- **ENLO/ENHI 不属 keyed**, 但每 nibble 只接受 4'hF/4'h0, 其他值整写拒绝 + REG_PROT。
- **W1C**: ERRSTAT/SRCSTAT/FUSTAT/FUSRC0/FUSRC1/STA_PAR 为写 1 清, 写 0 无效; 故障源仍在时清除不粘 (电平约 1 个窗口内重新置位)。
- **CDC busy 纪律**: 转发写 (fwd) 经一次性 toggle 握手进 clk_ref 域; 每次转发写前轮询 GSTAT[6] CFG_BUSY == 0; busy 时写被**丢弃** + WR_DROPPED (FUSTAT[7]); 逃逸路径: FORCE 写且 bit16=0 总是接受 (清 force_hang, 不转发)。
- **RO 保护**: 写 ID/GSTAT/DBG0/DBG1 或未知地址 → REG_PROT 事件 (状态不变)。
- **静息读值**: ID = 0xC44D_0110 (N_DUT=16 默认; 通式 0xC44D_01NN, NN=N_DUT); GSTAT 复位后名义 0x0000_0288 (fsm=ARM, nerrn=1, any_en=1 —— EN 复位全使能 (EN_RST 全 F) 时, 首个窗口触发前); STA_PAR = 0x0000_0002 (仅 _n 轨位); ERRSTAT/SRCSTAT/FUSTAT/FUSRC0/FUSRC1/ARMED = 0; ENLO/ENHI = EN_RST 对应半字 (默认 0xFFFF_FFFF; 有 0 nibble 的集成按 nibble 为 0); CFG_REGST 读 0。
- **TST_CLR**: GCTRL[1] 一次性脉冲, 清全部粘滞状态 (含 armed 与 NEVER_ARMED 计数), FSM → ARM → 下一窗口进 RUN; TST_CLR 后须等 ≥1 窗口再信状态。注意 TST_CLR 是**软清除**: 时钟仍在跑的通道在下一边沿即重新布防 (对活通道透明, 这正是恢复流程所需); 与"停时钟"联用时须**先让停钟静默 (≥1 个 DUT 周期 + 2FF 同步) 再发 TST_CLR**, 否则清除后到达的边沿会合法地重新布防该通道 (把 NEVER_ARMED 场景变成 DEAD 场景)。
- **GCTRL RMW**: 每次 GCTRL 写都会重存 {DBGSEL, REFSEL} —— 软件须保持影子副本, 写时两位一并重供 (含发 TST_CLR 脉冲的写)。
- 放置规则 (house 标准): ID 在 0x00 页首; 固定段内 STA_PAR 倒数第 3、CFG_REGST 倒数第 2、ARMED 倒数第 1; 通道数组区 0x40+ 不参与倒数。

**寄存器总表** (字节偏移; Acc 中 fwd = 写经 CDC 握手转发到 clk_ref 域, keyed = 需 WKEY):

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
|------|--------|------|--------|------|
| 0x00 | ID | RO | 0xC44D_01NN | 模块标识 ("cM" v1), NN = N_DUT |
| 0x04 | GCTRL | RW fwd, keyed | 0 | [0]REFSEL [1]TST_CLR(一次性,读0) [3:2]保留 [7:4]DBGSEL |
| 0x08 | GSTAT | RO | 0x0000_0288 (名义) | 实时状态汇总 |
| 0x0C | ENLO | RW fwd | EN_RST[31:0] | ch0..7 编码使能 (每通道 1 nibble); 复位值 = EN_RST 参数 (默认全 F) |
| 0x10 | ENHI | RW fwd | EN_RST[63:32] | ch8..15 编码使能 (超出 N_DUT 的 nibble 读 0) |
| 0x14 | ERRSTAT | W1C fwd | 0 | 每通道告警 (FAIL_FREQ 或 DEAD) |
| 0x18 | SRCSTAT | W1C fwd | 0 | 告警分类: [2i]=fail, [2i+1]=dead |
| 0x1C | FUSTAT | W1C fwd | 0 | 完整性故障分类 + 配置通路活性 + NEVER_ARMED[10] |
| 0x20 | FUSRC0 | W1C fwd | 0 | ch0..7 故障源, 每通道 1 nibble {psc,cfgpar,cmp,cnt} |
| 0x24 | FUSRC1 | W1C fwd | 0 | ch8..15 故障源, 布局同 FUSRC0 |
| 0x28 | FORCE | RW fwd, keyed | 0 | 测试/诊断: 通道判决 force + 注错 + 活性自测 |
| 0x2C | DBG0 | RO | — | DBGSEL 选中通道: 上窗口计数 / 无边沿计数器 |
| 0x30 | DBG1 | RO | — | DBGSEL 选中通道: 实时边沿计数 / win_cnt |
| 0x34 | STA_PAR | W1C (本地) | 0x0000_0002 | 寄存器奇偶 + 保护事件状态 |
| 0x38 | CFG_REGST | WO fwd, key=1010 | 读 0 | 寄存器奇偶自测控制 |
| 0x3C | ARMED | RO | 0 | 每通道首边沿布防标志 [N_DUT-1:0]; 0 = 该通道自复位/disarm 起未见 DUT 边沿 (静默: 无 DEAD/FAIL_FREQ; EN 开启时受 NEVER_ARMED 看门狗监视) |
| 0x40+12·i | CHi_LO | RW fwd, keyed | WIN_LO_RST | 通道 i 窗口计数下限 [11:0] |
| 0x44+12·i | CHi_HI | RW fwd, keyed | WIN_HI_RST | 通道 i 窗口计数上限 [11:0] |
| 0x48+12·i | CHi_DEAD | RW fwd, keyed | NDEAD_RST | 通道 i 无边沿超时 [11:0], 单位 ref cycles |

**通道展开规则**: 通道 i (i = 0 .. N_DUT−1) 占三个连续字, 基址 0x40 + 12·i: +0x0 = CHi_LO, +0x4 = CHi_HI, +0x8 = CHi_DEAD; 各仅 [CNT_W−1:0] (CNT_W=12) 有效, 高 20 位读 0; 写须带 WKEY。地址 ≥ 0x40 且字序号 < 3·N_DUT 才命中; N_DUT=16 时通道区覆盖 0x40..0xFC。

**逐寄存器位域**

ID (0x00, RO):

| 位 | 字段 | 说明 |
|----|------|------|
| 31:0 | ID | 32'hC44D_0100 \| N_DUT; [7:0] = N_DUT |

GCTRL (0x04, RW fwd, keyed):

| 位 | 字段 | 说明 |
|----|------|------|
| 0 | REFSEL | 参考时钟选择: 0 = refclk0, 1 = refclk1; 每次 GCTRL 写都重存 (RMW) |
| 1 | TST_CLR | 一次性脉冲 (读 0): 清全部粘滞状态, FSM → ARM |
| 3:2 | — | 保留, 读 0 |
| 7:4 | DBGSEL | DBG0/DBG1 观测通道选择; 每次 GCTRL 写都重存 (RMW) |

GSTAT (0x08, RO):

| 位 | 字段 | 说明 |
|----|------|------|
| 0 | alarm | 任一通道告警 (esm_err 同源) |
| 1 | fu | 任一完整性故障 (esm_fault 同源) |
| 2 | active | FSM == RUN |
| 5:3 | fsm | 生命周期 FSM: 001=ARM 010=RUN 100=ERR |
| 6 | busy | CFG_BUSY: CDC 握手在途; 转发写前须轮询为 0 |
| 7 | nerrn | nerr_n 输出回读 |
| 8 | refsel | 当前 REFSEL 配置回读 |
| 9 | any_en | 任一通道使能 |
| 10 | reg_par_fault | 寄存器奇偶故障 (mbus 域, 实时) |
| 11 | cfg_hang | 配置通路活性故障 (mbus 域, 实时) |

ENLO (0x0C) / ENHI (0x10) (RW fwd):

| 位 | 字段 | 说明 |
|------|------|------|
| [4n+3:4n] | EN_n | 编码使能: 4'hF = 使能, 4'h0 = 关闭; 其他值整写拒绝 + REG_PROT。ENLO n=0..7 对应 ch0..7, ENHI n=0..7 对应 ch8..15; 超出 N_DUT 的 nibble 读 0。**复位值 = EN_RST 参数对应 nibble** (默认 F; 上电门控通道集成 0 = 生而解除布防)。监视器侧多数译码: ≥3 个 1 → 使能; ==2 → 使能 + HIERR (EN 码字故障), fail-safe 方向为使能; EN=0 同时是 SW 门控协议位 (写 0 → disarm → armed 清零, 全部判决静默) |

ERRSTAT (0x14, W1C fwd):

| 位 | 字段 | 说明 |
|----|------|------|
| [i] | ALRM_i | 通道 i 告警 (FAIL_FREQ 或 DEAD); 写 1 同时清该通道 fail 与 dead 粘滞位 |

SRCSTAT (0x18, W1C fwd):

| 位 | 字段 | 说明 |
|----|------|------|
| [2i] | FAIL_i | 通道 i FAIL_FREQ (频率越限), W1C 清 fail |
| [2i+1] | DEAD_i | 通道 i DEAD (无边沿超时), W1C 清 dead |

FUSTAT (0x1C, W1C fwd):

| 位 | 字段 | 说明 |
|----|------|------|
| 0 | cnt_any | 任一通道计数器/影子副本对断裂; W1C 清全部通道 cnt 类 |
| 1 | cmp_any | 任一通道双比较器不一致; W1C 清全部通道 cmp 类 |
| 2 | win | 窗口发生器完整性故障 (共享); W1C 清 |
| 3 | psc_any | 任一通道预分频器副本故障; W1C 清全部通道 psc 类 |
| 4 | hierr | EN 码字 2/2 平局告警 (共享); W1C 清 |
| 5 | fsm | FSM 非法态 (共享); W1C 清 |
| 6 | reg_prot | 寄存器保护事件 (坏 key / 写 RO / 非法 EN nibble / 未知地址); W1C 清 |
| 7 | wr_dropped | busy 时写被丢弃; W1C 清 |
| 8 | cfg_hang | CDC 握手停滞 > HANG_TO mbus 周期; W1C 清 |
| 9 | ref_stale | 窗口 toggle 停滞 > WIN_ALIVE_MAX mbus 周期 (有通道使能时); W1C 清 (恢复后约等 1 窗口再清) |
| 10 | never_armed | NEVER_ARMED (标量, 不分通道): 使能通道在 FSM 进 RUN 后 ≈(N_DEB+1) 个窗口内始终未布防 (时钟从未到来 —— 门没开/上游死钟); 诊断读 ARMED 找 0 位通道; W1C 清 (条件还在则 TST_CLR/重启后 ≈(N_DEB+1) 窗口再报); EN 关闭的通道不计入 |

FUSRC0 (0x20) / FUSRC1 (0x24) (W1C fwd): ch0..7 / ch8..15, 每通道 1 个 nibble。

| nibble 内位 | 字段 | 说明 |
|------|------|------|
| bit0 | cnt | 计数器副本对故障 |
| bit1 | cmp | 比较器不一致故障 |
| bit2 | cfgpar | clk_ref 域配置影子 wrap 奇偶故障 (W1C 此位同时清影子 wrap flt) |
| bit3 | psc | 预分频器副本故障 |

FORCE (0x28, RW fwd, keyed):

| 位 | 字段 | 说明 |
|----|------|------|
| [N_DUT-1:0] | force | 每通道判决 force: 异或进该通道去抖后的频率判决 (走完整 去抖→锁存→告警→nERR 路径, 不破坏存储) |
| 16 | hang | force_hang: 屏蔽 CDC ack (CFG_HANG 自测); **busy 时 bit16=0 的 FORCE 写总是接受**, 是 hang 恢复逃逸路径 (清 force_hang, 不转发, 不记 dropped) |
| 17 | stale | force_stale: 强制窗口活性判决为低 (REF_STALE 自测) |
| 18 | inj_psc | 预分频副本注错 (PSC 类; 目标通道由 DBGSEL 选) |
| 19 | inj_cmp | 比较器 B 注错 (CMP 类; 目标通道 DBGSEL) |
| 20 | inj_cnt | 影子副本对注错 (CNT 类; 目标通道 DBGSEL) |

DBG0 (0x2C, RO) / DBG1 (0x30, RO): 观测通道由 GCTRL.DBGSEL 选择 (DBGSEL < N_DUT 有效)。

| 寄存器 | 位 | 字段 | 说明 |
|--------|----|------|------|
| DBG0 | 11:0 | shadow | 上一窗口计数值 (影子) |
| DBG0 | 27:16 | noedge | 无边沿计数器 |
| DBG1 | 11:0 | edgecnt | 实时边沿计数 |
| DBG1 | 31:16 | win_cnt | 窗口计数器 (16 bit) |

STA_PAR (0x34, W1C 本地; 静息读 0x2):

| 位 | 字段 | 说明 |
|----|------|------|
| 0 | PAR_FAULT | 奇偶故障电平 (含自测锁存); W1C **只清自测锁存** |
| 1 | PAR_FAULT_N | 反相轨, RO; 静息读 1 (故静息读值 0x2) |
| 15:2 | PERR13..PERR0 | 组 k 在 bit (2+k), 共 14 组, W1C; 组 11 (bit13) 为在途 payload 锁存通道, 组 12 (bit14) 为命令在途奇偶 (PERR_CMD), 组 13 (bit15) 为 ARMED image |

CFG_REGST (0x38, WO fwd, 读 0; key 为 wdata[3:0]=4'b1010, 不在 WKEY 空间; 错 key 整写拒绝 + REG_PROT):

| 位 | 字段 | 说明 |
|----|------|------|
| 3:0 | key | 必须 4'b1010 |
| 4 | REG_SELFTEST | 脉冲: 向 REGSEL 选中的组注入奇偶错误 |
| 5 | PAR_SELFTEST | 脉冲: 只置自测锁存 ("无源故障" ESM 签名, STA_PAR[0]=1 而无 PERR 组位) |
| 12:8 | REGSEL | 目标组: 0..13 = mbus 域组 (见下表; 组 11 无注入目标, 静默忽略), 16+i = clk_ref 域通道 i 的 41-bit 配置影子 wrap |

ARMED (0x3C, RO; ref 域布防标志的同步 image, 每拍跟随):

| 位 | 字段 | 说明 |
|----|------|------|
| [N_DUT-1:0] | ARMED_i | 通道 i 首边沿布防标志: 1 = 已见 DUT 边沿 (参与正常判决); 0 = 未布防 (静默; EN 开启时计入 NEVER_ARMED 看门狗); 写 → REG_PROT |

CHi_LO / CHi_HI / CHi_DEAD (0x40+12·i 起, RW fwd, keyed):

| 位 | 字段 | 说明 |
|----|------|------|
| 11:0 | 阈值 | 窗口计数下限 / 上限 [edges] / 无边沿超时 [ref cycles]; 复位值 = WIN_LO_RST / WIN_HI_RST / NDEAD_RST |
| 31:12 | — | 读 0 (wdata[31:28] 须为 WKEY) |

**STA_PAR PERR 组表** (bit = 2 + 组号; 每个 SW 可见寄存器是一个 reg_wrap: 存储 + 偶校验 + 自测注入 + 自带粘滞 flt):

| 组 | 内容 |
|----|------|
| 0 | ENLO |
| 1 | ENHI |
| 2 | GCTRL ({dbgsel, refsel}) |
| 3 | FORCE |
| 4 | CLO (全部通道 WIN_LO 合并存储) |
| 5 | CHI (全部通道 WIN_HI) |
| 6 | CDEAD (全部通道 N_DEAD) |
| 7 | ERRSTAT image |
| 8 | SRCSTAT image |
| 9 | FUSRC image |
| 10 | FUSTAT image |
| 11 | 在途写 payload {wsel, wdata} 奇偶锁存 (粘滞; 无注入目标) |
| 12 | CMD 命令在途奇偶 (W=1 wrap; 其 W1C 写即 wrap 重写, 重算奇偶) |
| 13 | ARMED image (每拍刷新, 自恢复; W1C 即可) |

组 0..6 为配置类 (治愈 = 重写该寄存器, 存储与奇偶一并重装); 组 7..10 与 13 为每拍刷新的 image (注错下一拍自愈, W1C 即可); 组 11/12 为命令通路事件。clk_ref 域每通道另有一个 41-bit 配置影子 wrap ({en, force, ndead, winhi, winlo}), 其 flt 报在 FUSRC 该通道 nibble 的 bit2 (cfgpar), 自测经 REGSEL = 16+i 注入。

### 4.5 信息来源

- `5.cmm/rtl/cmm_top.sv` — 顶层参数、端口、安全输出、时钟/复位结构 (头注释)
- `5.cmm/rtl/cmm_regfile.sv` — 寄存器地图、位域、PERR 组、CDC 握手与活性看门狗 (头注释 + 译码逻辑)
- `5.cmm/rtl/cmm_core.sv` — 测量原理 (头注释)
- `5.cmm/doc/cmm_timing_sw_guide.md` — 参数表、寄存器地图与软件通用规则 (已与 RTL 交叉核对)

---

## 5. 6.apb2mbus — apb2mbus (APB↔mbus 桥)

### 5.1 概述

APB3 从端 (apb_clk) 到 mbus 主端 (mbus_clk = 24 MHz) 的 CDC 桥: CPU 侧 APB 读写经本桥跨域转发到 mbus 叶端 (叶端全部零等待: 组合读/单拍写), 读数据原路锁存返回。数据通路采用 MCP 直采 (addr/wdata/wr/par 直采 APB 域请求保持寄存器的静态电平, 不加同步 FF), 仅两个单 bit 控制 toggle (req_flag/ack_flag) 例化标准 sync 单元 (sync_2dff + sync_dff) 做同步; 直采安全性由 MCP 三不变量保证 (最多一笔在途 / ce 距 req 翻转 ≥3 个 mbus 拍 / rdat_cap 静止 ≥2 个 apb 拍才被采)。

drain 语义: hang 看门狗超时后被延误的 ack 可能迟到, 迟到 toggle 若被误认为下一笔的 ack 会造成 rdata 错位 → 桥进入 drain: 屏蔽新请求发起, 新访问立即 pready+pslverr 快速失败, 直到迟到 ack 到达被消化后链路自动恢复正常; mbus 侧永久死亡时 drain 保持, 后续访问全部快速 SLVERR, 不挂死。

总线接口: APB3 从端 ×1 (apb_clk 域) + mbus 主端 ×1 (mbus_clk 域, 地址 16b: [15:8]=实例号 / [7:0]=偏移, 数据 32b) + 双轨 hang/rpar 故障粘滞输出 (apb_clk 域, 电平双轨, 送 fchm) + 0xFF 本地诊断寄存器面 (apb_clk 域, 2026-11-10 增)。FuSa 机制: 命令在途偶校验 par (req_fire 同沿锁存, 叶端重组比对, 失配 = 在途 1bit 损坏) + APB 域 hang 看门狗 (计数器双轨 + 双比较 OR 触发, fail-visible) + 事件粘滞面 (hang/rpar 检出后置 sticky 电平双轨, W1C 清, 带注错)。

### 5.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
|------|--------|------|
| NP | 2 | mbus 实例数 (地址译码越界判断, paddr[15:8] ≥ NP 即越界; 0xFF 为桥本地诊断面保留, 不算实例); 合法范围 [1,255], 越界时 elaboration 期 $fatal (非综合) |
| HANG_TO | 64 | hang 看门狗阈值 [apb_clk 拍]; 必须 ≥ 2。正常往返 ≈ 3 拍 mbus (req 同步链) + 1 拍 ce + 3 拍 apb (ack 同步链), 按最慢 mbus / 最快 apb 折算后留 ≥4x 裕量; 默认 64 拍 (mbus 24MHz / apb_clk ≥ 50MHz 时约 5x) |

注: RTL 文件头明确不设 AW/DW 参数 (mbus 协议定宽: 地址 16b / 数据 32b, 参数化只会允许破坏译码的非法配置); doc §3.4 参数表残留 AW=16 / DW=32 两行, 以 RTL 为准。

### 5.3 IO 接口 (Ports)

时钟/复位:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| apb_clk | in | 1 | APB 域时钟 |
| apb_rstn | in | 1 | APB 域复位, 低有效 |
| mbus_clk | in | 1 | mbus 域时钟 (24 MHz) |
| mbus_rstn | in | 1 | mbus 域复位, 低有效。复位假设: apb/mbus 同块复位 (同时断言/释放); 单边复位会使 req/ack toggle 对错, 若系统需分域复位须额外加 toggle 重对齐机制 (当前架构不支持) |

APB 侧 (apb_clk 域, 标准 APB3 从端):

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| apb_paddr | in | 16 | APB 地址; [15:8]=实例号 (≥ NP 判越界; 0xFF = 桥本地诊断面), [7:0]=偏移 |
| apb_psel | in | 1 | APB 选择 |
| apb_penable | in | 1 | APB 使能; 访问有效 acc = psel & penable |
| apb_pwrite | in | 1 | 1=写 / 0=读 |
| apb_pwdata | in | 32 | 写数据 |
| apb_prdata | out | 32 | 读数据 (本地面组合读出 / 远端直采 rdat_cap; 超时/越界/drain 路径输出 0) |
| apb_pready | out | 1 | 完成: 正常 ack / 越界即回 / 本地面即回 (零等待, drain 中也可读) / timeout 强制完成 / drain 快速失败 |
| apb_pslverr | out | 1 | 错误: 越界实例 / timeout / drain 期间访问 / 未映射本地偏移 |

mbus 侧 (mbus_clk 域, 主端):

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| ce | out | 1 | 单拍使能 (零等待自完成), 叶端 ce 拍捕获 |
| wr | out | 1 | 写使能 (直采保持寄存器 pwrite_q) |
| addr | out | 16 | 地址 (直采保持寄存器 paddr_q) |
| wdata | out | 32 | 写数据 (直采保持寄存器 pwdata_q) |
| par | out | 1 | 命令负载偶校验 = ^{addr,wr,wdata}, req_fire 同沿锁存直采; 叶端比对失配 = 在途 1bit 损坏 (门掉写 + PERR) |
| rdata | in | 32 | 读数据, ce 当拍采样锁存进 rdat_cap |
| rpar | in | 1 | 读回程偶校验 ^rdata (叶端无条件组合驱动), 与 rdat_cap 同沿采样锁存 rpar_cap; 只查读 (pwrite_q=0), 完成拍比对 ^rdat_cap != rpar_cap → rpar_bad → 该笔 pslverr + rpar 粘滞置位 (2026-11-08 增; 输出 2026-11-10 改粘滞电平) |

FuSa/故障输出 (apb_clk 域, **粘滞电平双轨, 送 fchm**; 2026-11-10 由单拍脉冲改粘滞, W1C 清):

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| hang_flt | out | 1 | hang 超时粘滞 (置位优先, SW 写 STA_EVT[2] W1C 清) |
| hang_flt_n | out | 1 | hang_flt 双轨反相 (**独立寄存器**非组合取反; 存储单翻 = 两轨失配, fchm 侧轨校验可检) |
| rpar_flt | out | 1 | 读回程奇偶错粘滞 (读命令完成拍, 随 pslverr; W1C 清) |
| rpar_flt_n | out | 1 | rpar_flt 双轨反相 (独立寄存, fchm 侧校验) |

注: rpar_evt 等事件以粘滞电平 + 双轨送下游 fchm (fchm 本身不在本仓, 仅为集成侧消费者)。粘滞清除前的多笔事件合并 (无 per-event 边沿), 每笔 hang 本就伴随总线 SLVERR, SW 有逐笔证据。

### 5.4 寄存器 (Register Map)

桥本地诊断面 (2026-11-10 增, 从越界空间雕出): `paddr[15:8]==0xFF` 命中, 不发起 mbus 传输, 零等待 pready, **不受 drain 屏蔽** (mbus 半死诊断期间可读); 未映射本地偏移 (0x0C 及以上字偏移) pready+pslverr。全部 apb_clk 域, 零 CDC。

| 偏移 | 寄存器 | 访问 | 位定义 |
|------|--------|------|--------|
| 0x00 | ID | RO | 31:0 = 32'h0000_424D ("BM") |
| 0x04 | STA_EVT | RO / W1C | [0]FAULT = HANG\|RPAR (RO); [1]FAULT_N = ~FAULT (RO); [2]HANG (W1C); [3]RPAR (W1C); 静息读 0x2 |
| 0x08 | CFG_INJ | W(带key) | [3:0]key 必须为 4'b1010, 错 key 整写忽略; [4]HANG_INJ / [5]RPAR_INJ 写 1 单拍命令; 读回 0 |

粘滞语义: hang/rpar 检出 (to_fire / rpar_err 单拍) 后置 sticky, 次态 set 优先 (同拍事件压 W1C; 合法 APB 单事务串行下两者不同拍可达, 优先为防御式); W1C 连 fchm 端口一起清。注错 OR 在 set 项 (检测源侧), 与真实事件共用 寄存器→端口→W1C 同一通路 — 注错会真实抬 fchm 端口电平 (运行期注错窗口协调进 safety case), 但不假完成传输/不进 drain/不污染当笔 prdata/pslverr。寄存器存储 SEU (单翻一轨) 由 fchm 侧双轨校验检出; 2-bit 粘滞本身不配寄存器奇偶 (安全通道是 fchm 电平双轨, sticky 是 SW 事后可见性, 文档化残余)。

SW 诊断序列示例: 写 CFG_INJ=0x1A (key+HANG_INJ) → hang_flt 抬起 → 读 STA_EVT=0x5 → 写 STA_EVT=0x4 (W1C) → 回静息 0x2。真事件路径同理 (读到 0x5=hang / 0x9=rpar / 0xD=双路 后按位处理再 W1C; FAULT_N 与 FAULT 恒互补, 四低位最多三置位)。

对 SW 可见的行为边界: 越界实例访问 (NP ≤ paddr[15:8] < 0xFF) 不发起 mbus 传输, 立即 pready + pslverr; hang 超时 (ack 未在 HANG_TO 个 apb_clk 内返回) 当拍强制完成该笔 (pready=1, pslverr=1) 并置 hang 粘滞; drain 期间新访问立即快速 SLVERR (本地 0xFF 面除外)。超时 = 完成状态未知 (与 PCIe completion timeout 语义一致), SW 恢复流程: 收 SLVERR 后对目标寄存器重新读写确认。

### 5.5 信息来源

- RTL: `6.apb2mbus/rtl/apb2mbus.sv` (参数/端口/机制以文件头注释与端口声明为准)
- 设计文档: `6.apb2mbus/doc/apb2mbus_design.md`
- 不一致点: doc §3.4 参数表列有 AW=16 / DW=32, RTL 明确不设此二参数 — 本章以 RTL 为准。

---

## 6. 8.reset_checker — reset_checker (复位完整性检查)

### 6.1 概述

POR 复位双轨 (duplicated-rail) 检查器: 复位经差分对分发, 接收端恢复出同极性 (低有效) 的两个逻辑副本 reset_p / reset_m (双低 = 复位有效, 双高 = 释放, 正常时恒相等); 检查器监视两副本一致性, p != m 即分歧 (单根轨断/短路/卡死/翻转 → 部分电路看到的复位与其它部分不同, 危险)。分歧须持续超过滤波窗口 (32 个采样拍 + pair 2FF 释放) 才置位告警 esm_err, 短于窗口的毛刺 (轨间偏斜/亚稳态窗口/单拍毛刺) 被静默滤除且不累积 (恢复一致即异步清零去抖)。

结构 (reset_checker_top): mbus 叶端 regfile (ce/wr/addr/wdata/par, 协议同 apb2mbus; 每个 SW 可见寄存器均为 reg_wrap: 存储 + 偶校验 + 自检注入 + 反相冗余 sticky) + 检查引擎 reset_checker_core (fusa_rst_sync per rail → pair XOR → 32 拍滤波计数 → 双轨计数器 → err/事件粘滞)。单时钟域: 引擎与 regfile 同跑 mbus_clk (安全岛常开时钟, 其活性由 CMM 层负责), 无 CDC 握手。

复位域三层 (doc §1): 轨同步 FF 复位取轨自身 (监控器不随 mbus_rstn 静默, fail-visible); 计数器与 counter-expire 后的 err 寄存器异步复位 = 原始异或 rstn_pair 经一级 fusa_rst_sync 释放 (两轨一致即时异步清零, 分歧经 2FF 释放, 计数域复位释放时钟对齐); 事件粘滞 (EV) 在 mbus_rstn 域。esm_err 为活式输出 (恢复一致自动清 0), SW 取证记录由 EV 粘滞承担 (W1C)。

边界语义 (doc §1, 自释放态轨下落建立分歧、持续 N 拍): ≤32 拍静默滤除; 恰 33 拍计满但被恢复一致的异步清除淹没 (引脚/EV 均无变化); 恰 34 拍 EV 锁存取证但 err 引脚仅亚周期窄尖; ≥35 拍才在引脚可见 (最小可见触发)。

### 6.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
|------|--------|------|
| WKEY | 4'h5 | keyed 寄存器 (CTRL) 键值, 写在 wdata[31:28] |
| IDX | 0 | mbus 实例号 (addr[15:8] 译码选中) |

内部常量 (不导出为例化参数, 仅供参考): CTRL_RST = 4'b0001 (MODE=NORMAL, fail-safe, 由顶层固定传入 regfile); SAT_VAL = 5'h1F (计数全 1 饱和值, 滤波窗口 = 32 采样拍, 规格固定); fusa_rst_sync 例化单元固定 2 级 (一级亚稳吸收 + 一级解析), 复位期间输出 0 (低有效复位, 释放后为 1), 三处例化同构 (单元无参数)。

### 6.3 IO 接口 (Ports)

时钟/复位:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| mbus_clk | in | 1 | 常开采样时钟 (安全岛 always-on, 引擎与 regfile 同域) |
| mbus_rstn | in | 1 | 监控器自身复位, 低有效; 必须来自被监控轨上游的常开 POR, 绝不可从 reset_p/reset_m 下游分接 (否则轨卡死时检查器一起被复位, 无法报告) |

mbus 侧 (叶端, mbus_clk 域, 协议同 apb2mbus):

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| ce | in | 1 | 单拍使能 |
| wr | in | 1 | 写使能 |
| addr | in | 16 | [15:8]=实例号 (≠ IDX 则整体不选中, 读写忽略且不误报 REG_PROT), [7:0]=字节偏移, [1:0] 由上游 apb2mbus 桥保证 00 |
| wdata | in | 32 | 写数据 |
| par | in | 1 | 命令在途偶校验 = ^{addr,wr,wdata}, ce 拍检查 (所有命令, 不限选中); 坏奇偶: 写阻塞 / 读回 0 / 锁 PERR_CMD (CMD 组) |
| rdata | out | 32 | 组合读, 未选中 / 坏奇偶 / 未知偏移时读 0 |
| rpar | out | 1 | 读回程偶校验 ^rdata, 无条件组合驱动 (mbus leaf 契约, 2026-11-08 增) |

被监控复位轨 (异步, 同极性低有效):

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| reset_p | in | 1 | p 轨副本 (nRESET) |
| reset_m | in | 1 | m 轨副本 (正常须恒等于 p); p != m = 分歧故障 |

DFT:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| scan_mode | in | 1 | 1 = 监控器收拢到单一控制点 reset_p: fusa_rst_sync 单元输出 mux 选原始轨, m 副本强制随 p (分歧恒 0, 输出静默), pair XOR 重定义为 reset_p (viol 域复位主输入直接可控, 不经 2FF); 同步 FF 照常挂链; scan 下监控功能无定义 |

安全/功能输出:

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| esm_err | out | 1 | 轨对分歧告警, 高有效, 活式 (恢复一致自动清 0); 送 ESM |
| esm_err_n | out | 1 | esm_err 反相轨 (house 双轨惯例) |
| reg_par_fault | out | 1 | 寄存器奇偶/完整性事件 (wrap flt ∨ PERR_CMD ∨ PAR_SELFTEST 锁存); REG_PROT 为写保护协议事件, 不上此轨 |
| reg_par_fault_n | out | 1 | reg_par_fault 反相轨 |
| rst_sync | out | 1 | p 轨经 fusa_rst_sync (异步断言 / 2FF 释放, FF 复位取轨自身) 的输出, 即标准复位入口单元, 释放沿 recovery-clean, 下游复位入口直接使用; 监控滤波只作用于告警判定, 不在该路径上 |

### 6.4 寄存器 (Register Map)

总表 (字节偏移; addr[15:8]=IDX 实例号, addr[7:0]=字节偏移):

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
|------|--------|------|--------|------|
| 0x04 | CTRL | RW+key | 0x1 | [3:0] MODE one-hot (key = wdata[31:28] == WKEY) |
| 0x08 | STAT | RO | 跟随实时态, 空闲 0x200 | 实时状态镜像 |
| 0x0C | EV | W1C | 0x0 | 事件粘滞: [0]DA [1]DB [2]ERR |
| 0x10 | STA_PAR | RO/W1C | 0x2 | 寄存器奇偶 + 写保护状态 (doc 称 REGPAR) |
| 0x14 | CFG_REGST | WO+key, 读恒 0 | — | 寄存器奇偶自测控制 (key = wdata[3:0] == 4'b1010; doc 称 REGST) |
| 0xFC | ID | RO | 0x5243_0001 | 标识 "RC" v1 (house 布局: ID 在尾) |

注: 寄存器名以 RTL (reset_checker_regfile.sv) 的 STA_PAR / CFG_REGST 为准, doc 与顶层头注释称 REGPAR / REGST; ID 偏移 RTL 为 0xFC, doc §5.2 表写 0x00 — 均以 RTL 为准。

CTRL (0x04, RW+key):

| 位 | 字段 | 说明 |
|----|------|------|
| 3:0 | MODE | EN/FI 配置为 4bit one-hot (非两个独立 bit, 危险组合 EN=0/FI=1 结构上不可表达; 单 bit 翻转必落非法码, 译码级可检): 4'b0001 NORMAL = EN=1 FI=0 (监视在岗, 复位值, fail-safe); 4'b0010 INJECT = EN=1 FI=1 (m 轨副本异或翻转制造分歧, 检查链路潜伏故障自检, 应在复位保持窗脉冲); 4'b0100 OFF = EN=0 FI=0 (掩判定与 DA/DB 事件, 计数器仍由轨 XOR 释放/清零); 其它非法值 → 写整体拒绝 + 锁 REG_PROT; 存储不可达码的译码后备 = fail-safe NORMAL (绝不注错) |
| 31:4 | — | 保留; 其中 [31:28] 为写 key 位 (须 == WKEY), 其余位写时不影响 (仅 wdata[3:0] 参与存储) |

STAT (0x08, RO 实时镜像, wrap 每拍跟随故滞后一拍):

| 位 | 字段 | 说明 |
|----|------|------|
| 0 | viol | 实时分歧 p_s ^ m_s (2FF 同步后视图) |
| 1 | div_a | 仅 p 轨拉低 (m 副本漏复位) |
| 2 | div_b | 仅 m 轨拉低 (非对称部分复位) |
| 3 | cnt_full | 滤波计数饱和 (cnt == 5'h1F), 裸指示, 不受 EN 门控 |
| 8:4 | cnt | 分歧持续计数; 两轨恢复一致即经 rstn_pair_s 异步清零 (短毛刺不累积) |
| 9 | EN | MODE 译码镜像 (NORMAL/INJECT=1, OFF=0) |
| 10 | FI | MODE 译码镜像 (仅 INJECT=1) |
| 31:11 | — | 保留, 读 0 |

EV (0x0C, W1C):

| 位 | 字段 | 说明 |
|----|------|------|
| 0 | DIV_A | 粘滞: div_a 类分歧事件 (诊断哪根轨) |
| 1 | DIV_B | 粘滞: div_b 类分歧事件 |
| 2 | ERR | 判定粘滞: 滤波触发即锁存 (err 引脚是活式的, 本位是 SW 侧取证记录); W1C 清, 分歧仍在 (计满) 则下一拍重置 |
| 31:3 | — | 保留, 读 0 |

STA_PAR (0x10, RO/W1C, 静息读 0x2):

| 位 | 字段 | 访问 | 说明 |
|----|------|------|------|
| 0 | PAR_FAULT | RO + W1C (仅清自检锁存) | 完整性事件电平 = wrap flt / PERR_CMD / PAR_SELFTEST 任一 |
| 1 | PAR_FAULT_N | RO | PAR_FAULT 反相轨; 干净时读 2'b10 |
| 5:2 | PERR3..PERR0 | W1C | 每位清对应组 wrap sticky; 组号 = 位号 − 2: 组0 CTRL wrap (配置保持型, 注入后恢复 = 重写 CTRL) / 组1 EV 镜像 wrap / 组2 STAT 镜像 wrap (镜像组 wr≡1, 注入下拍自愈) / 组3 CMD wrap (命令在途奇偶粘滞体, 自身 W1C 即 wrap 重写自愈) |
| 6 | REG_PROT | W1C | 写保护粘滞: 写 RO (ID/STAT) / 写未知偏移 / keyed 寄存器无键写 / CTRL 非法 MODE 值 |
| 31:7 | — | — | 保留, 读 0 |

CFG_REGST (0x14, WO+key, 读恒 0):

| 位 | 字段 | 说明 |
|----|------|------|
| 3:0 | key | 须 == 4'b1010, 否则整笔写拒绝并锁 REG_PROT |
| 4 | REG_SELFTEST | 1 = 对 REGSEL 选中组发单拍奇偶注入 (翻转 wrap par_q; data 永不损坏) |
| 5 | PAR_SELFTEST | 1 = 无源注入: 仅锁自检锁存并上 PAR_FAULT 轨 ("fault without a source" ESM 签名, 证明锁存+上报链路) |
| 11:8 | REGSEL | 注入目标组: 0=CTRL / 1=EV 镜像 / 2=STAT 镜像 / 3=CMD; >3 静默忽略 |
| 其余 | — | 忽略 |

写 key / W1C 机制:

- keyed 写: CTRL 键 = wdata[31:28] == WKEY (默认 4'h5); CFG_REGST 键 = wdata[3:0] == 4'b1010。任一无键/错键写整体拒绝并锁 REG_PROT (STA_PAR[6], W1C)。
- W1C (EV / STA_PAR): 写 1 清对应粘滞, 清除当拍 CPU 优先; 活源仍在则下一拍重置 — W1C 永远无法掩蔽物理上仍存在的故障源 (EV.ERR 活源 = 分歧仍在且计满; wrap 位活源 = 存储 parity 仍坏)。
- 命令在途奇偶 par = ^{addr,wr,wdata}, ce 拍检查 (所有命令一律校验, 不限选中); 坏命令写阻塞 + 读回 0 + 锁 PERR3 (CMD 组), 在 keyed 检查之前拦截, 不连带 REG_PROT。
- 配置组 (组0 CTRL) 奇偶自检顺序硬性 = 先修复后 W1C: 先带键重写 CTRL 恢复 parity, 后 W1C STA_PAR[2] (先 W1C 无效: 活源下一拍重置); 镜像组 (组1/2) 无此约束, 注入下拍自愈后直接 W1C。

注: 本节 STA_PAR / CFG_REGST 位域按 RTL (reset_checker_regfile.sv) 转录; doc §5.7/§5.8 位号 (PERR_CMD 在 [16]、PAR_SELFTEST 在 [17]、REG_PROT 在 [18]; REGST [4:0]TGT/[8]INJ/[9]PASS) 与 doc §5.9 自检流程所用位号均与 RTL 不符, 以 RTL 为准 (RTL: PERR 在 [5:2]、REG_PROT 在 [6]; CFG_REGST [3:0]key/[4]REG_SELFTEST/[5]PAR_SELFTEST/[11:8]REGSEL; 注入目标组 0..3 含 CMD, >3 忽略)。

### 6.5 信息来源

- RTL: `8.reset_checker/rtl/reset_checker_top.sv` (参数/端口/顶层结构), `8.reset_checker/rtl/reset_checker_regfile.sv` (寄存器面/位域/键控/W1C), `8.reset_checker/rtl/reset_checker_core.sv` (引擎头注释: 复位域/滤波/DFT)
- 设计文档: `8.reset_checker/doc/design.md`
- 不一致点 (均以 RTL 为准): ① ID 偏移 doc 0x00 vs RTL 0xFC; ② STA_PAR (doc 名 REGPAR) 位域: doc [4]/[5]/[6]=三个 wrap flt、[16]=PERR_CMD、[17]=PAR_SELFTEST、[18]=REG_PROT vs RTL [5:2]=PERR3..0、[6]=REG_PROT (PAR_SELFTEST 锁存经 [0] PAR_FAULT 体现, 无独立读出位); ③ CFG_REGST (doc 名 REGST) 位域: doc [4:0]TGT/[8]INJ/[9]PASS vs RTL [3:0]key/[4]REG_SELFTEST/[5]PAR_SELFTEST/[11:8]REGSEL; ④ 注入目标组 doc 0..2 (>2 忽略) vs RTL 0..3 (组3=CMD, >3 忽略)。

---

## 7. 9.int_prot — int_prot (中断路径保护)

### 7.1 概述

int_prot 监视 NUM_INT 对互补中断信号 (spi[i] / spi_chk[i]) 的一致性, 由 Horizon 参考设计 `int_prot.v` 转换而来, 检测协议与原设计逐 bit 一致 (阈值/超时公式/复位空闲电平均不变), FuSa 加固只做加法。

机制一句话: 协议约定空闲电平 spi=0 / spi_chk=1, 一次"事件"= spi 上升沿 (POSEDGE 模式) 且必须由 spi_chk 下降沿配对; 逐通道独立检测数量失配 (3bit 加减计数 change_cnt, 阈值 3'h3 / 绕回 3'h5) 与时间失配 (diff_cnt, 失配超过 FUSA_STA_INT_TIMEOUT 拍未配对), 失配产生 1 拍 `spi_err` 脉冲, 由寄存器文件粘滞并经 ESM 双轨电平上报。

总线接口: mbus (ce/wr/addr/wdata/par), ce 单拍, 组合 rdata 零等待; `addr[15:8]` = 实例号 IDX, `addr[7:0]` = 寄存器偏移; `par` = `^{addr,wr,wdata}` 命令在途偶校验 (apb2mbus 同深度同步广播)。

顶层文件与模块: `9.int_prot/rtl/int_prot_top.sv`, 模块名 `int_prot_top`。单时钟域: 监视器 (int_prot_core) 与寄存器文件 (int_prot_regfile) 共 clk/rstn (mbus 域); 被监视信号 spi/spi_chk 为异步输入, 由 int_prot_core 内部按 SYNC_MODE 逐通道同步 (sync_2dff 单元例化)。

### 7.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| IDX | 0 | mbus 实例号, 与 addr[15:8] 匹配 |
| NUM_INT | 20 | 监视通道数; 约束 1..31 (INJ/STA 按 32bit 字内位图; bit31 = STA_FAULT 自测位) |
| INT_INV | {NUM_INT{1'b0}} | 逐通道 spi 输入取反掩码 (位宽 NUM_INT) |
| INT_CHK_INV | {NUM_INT{1'b0}} | 逐通道 spi_chk 输入取反掩码 (位宽 NUM_INT) |
| SYNC_MODE | {NUM_INT{1'b1}} | 逐通道同步方式: 1 = 2/3 级同步链, 0 = 单级寄存; 复位值保持互补空闲电平 (spi 侧 0 / chk 侧 1) |
| SYNC_STAGE | 3 | 同步链级数, 支持 2 或 3 |
| FUSA_STA_INT_TIMEOUT | 16 | diff_cnt 超时阈值 (比较点 TIMEOUT-1); **必须为 2 的幂** |
| POSEDGE_DETECT_ONLY | 1'b1 | 1 = 只测上升沿 (spi)/下降沿 (chk) 配对; 0 = 全沿模式 |

### 7.3 IO 接口 (Ports)

时钟/复位:

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| clk | input | 1 | 时钟 (mbus 域, 监视器与寄存器文件共域) |
| rstn | input | 1 | 复位, 异步低有效 |

总线 (mbus):

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| ce | input | 1 | 片选/命令有效, 单拍 |
| wr | input | 1 | 写使能 (1=写, 0=读) |
| addr | input | 16 | 地址: [15:8]=实例号 IDX, [7:0]=寄存器偏移 |
| wdata | input | 32 | 写数据 |
| par | input | 1 | 命令负载偶校验 `^{addr,wr,wdata}` (apb2mbus 同深度同步广播) |
| rdata | output | 32 | 读数据, 组合读出零等待; 坏命令 (par 失配) 读驱 0 |
| rpar | output | 1 | 读回程偶校验 ^rdata, 无条件组合驱动 (mbus leaf 契约, 2026-11-08 增) |

中断/功能输入 (异步):

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| spi | input | NUM_INT | 被监视中断信号 (异步, 内部按 SYNC_MODE 同步) |
| spi_chk | input | NUM_INT | 互补校验信号 (异步, 内部按 SYNC_MODE 同步) |

功能输出:

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| spi_sync | output | NUM_INT | 同步后的 spi 转出 (供下游复用) |

FuSa/ESM 输出 (双轨, 2026-11-13 三轨统一):

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| esm_err | output | 1 | 监控职责错误 (= \|STA_ERR, 电平, 不可屏蔽) |
| esm_err_n | output | 1 | esm_err 反轨 |
| esm_fault | output | 1 | 监视器自身故障 (= \|STA_FAULT \| PERR5 在途粘滞: 计数器 Q/Q_n 失配 / 在途命令奇偶 / 自测位) |
| esm_fault_n | output | 1 | esm_fault 反轨 |
| reg_par_fault | output | 1 | 寄存器面奇偶错误 (存储型 PERR 组 + 自测锁存) |
| reg_par_fault_n | output | 1 | reg_par_fault 反轨 |

双轨互补校验由 ESM 侧负责 (本 IP 只输出互补轨, 不自带校验)。

### 7.4 寄存器 (Register Map)

**总线访问机制:**

- mbus 单拍协议: ce 单拍有效, rdata 组合读出零等待; `addr[15:8]` = 实例号 IDX, `addr[7:0]` = 偏移。错实例访问与未映射地址读写均静默 (读回 0)。
- 命令在途奇偶: 每个 ce 拍用收到的 {addr, wr, wdata} 重组偶校验并与 par 比对, 失配 = APB→mbus 通路在途 1bit 损坏。fail-safe 动作: **写不落任何寄存器** (wr_ok 由 par_ok 门控) + **读 rdata 驱 0** + 置 PERR5 粘滞。全实例检查 (不 gate sel): 公共通路损坏全实例置位, fanout 后局部损坏仅该实例置位。
- 写 key (WKEY): CFG_INJ_EN 写必须带 `wdata[7:4] = 4'b1010`, CFG_REGST 写必须带 `wdata[3:0] = 4'b1010`, 否则整写忽略。
- 4bit 编码使能 (CFG_EN / CFG_INJ_EN): 写侧仅接受 1111/0000, 其余 12 种非法码整写拒绝; 读出侧按 d=4 最近邻纠 1bit 并写回存储 (popcount=3 纠回开, popcount=1 纠回关), popcount=2 平局不可纠按默认方向解码不写回 (CFG_EN 默认开 fail-visible / CFG_INJ_EN 默认关 fail-safe)。
- W1C: STA_ERR 与 STA_PAR[PERR] 为写 1 清除; STA_ERR **置位优先于 W1C** (spi_err 源为 1 拍脉冲, 并发拍 W1C 不吞脉冲, 软件多写一次即可)。
- 静息读值: STA_PAR 静息 (无 fault) 读 `0x2` (PAR_FAULT=0, PAR_FAULT_N=1)。

**寄存器总表:**

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
| --- | --- | --- | --- | --- |
| 0x00 | CFG_EN | RW | 0x0000_000F | 监测使能, 4bit 编码 (非法不可纠时默认开) |
| 0x04 | CFG_INJ_EN | RW+key | 0x0000_0000 | 注错使能, 4bit 编码 (默认关); 写需 [7:4]=1010 |
| 0x08 | CFG_INJ_SPI | RW | 0x0000_0000 | 虚拟 spi 事件图样, 写拍产生 1 拍虚拟事件, 受 CFG_INJ_EN 门控 |
| 0x0C | CFG_INJ_CHK | RW | 0x0000_0000 | 虚拟 chk 事件图样, 同上 |
| 0x10 | STA_ERR | RW1C | 0x0000_0000 | spi_err 粘滞 (监控职责错误), 置位优先于 W1C |
| 0x14 | STA_PAR | RW1C/R | 静息读 0x2 | 寄存器奇偶校验状态 (组合读出面) |
| 0x18 | CFG_REGST | W+key | — (读回 0) | 寄存器奇偶自测控制, 写需 [3:0]=1010 |
| 0x1C | STA_FAULT | RW1C | 0x0000_0000 | 监视器自身故障源: [NUM_INT-1:0] cnt_par_err 粘滞 + [31] FLT_SELFTEST 自测位 |
| 0xFC | ID | RO | 32'h5AFE_1000 \| IDX | 实例识别 |

**CFG_EN (0x00):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [3:0] | EN | RW | 监测使能 4bit 编码: 1111=开, 0000=关, 其余整写拒绝; 复位 1111 (上电即监控) |
| [31:4] | — | — | 保留, 写 0 |

**CFG_INJ_EN (0x04):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [3:0] | INJ_EN | RW | 注错使能 4bit 编码: 1111=开, 0000=关, 其余整写拒绝; 复位 0000; 注错动作仅在解码为开时生效 |
| [7:4] | WKEY | W | 写 keyword, 必须为 4'b1010, 否则整写忽略 |
| [31:8] | — | — | 保留, 写 0 |

**CFG_INJ_SPI (0x08) / CFG_INJ_CHK (0x0C):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [NUM_INT-1:0] | INJ 图样 | RW | 虚拟 spi/chk 事件图样: 写拍产生 1 拍虚拟事件 (每写一次 = 每选中通道 1 个事件), 读回为最近一次写入图样 (无电平关联, 不持续注入); 受 CFG_INJ_EN 门控 |
| [31:NUM_INT] | — | — | 高位据信号名按字内位图处理, 存储面为整字 |

**STA_ERR (0x10):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [NUM_INT-1:0] | STA_ERR | RW1C | spi_err 逐通道粘滞; 源为 1 拍脉冲, 置位优先于 W1C |
| [31:NUM_INT] | — | — | 高位为字内保留 |

**STA_PAR (0x14, 组合读出面):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [0] | PAR_FAULT | RW1C | 电平 = 寄存器面 PERR 源或 + 自测锁存 (在途命令奇偶 PERR5 事件不在此电平, 走 esm_fault); 写 1 只清自测锁存 (源仍置位时保持) |
| [1] | PAR_FAULT_N | RO | PAR_FAULT 反轨 |
| [2] | PERR0 | W1C | 组 0 = CFG_EN 校验错粘滞, 写 1 清 |
| [3] | PERR1 | W1C | 组 1 = CFG_INJ_EN |
| [4] | PERR2 | W1C | 组 2 = CFG_INJ_SPI |
| [5] | PERR3 | W1C | 组 3 = CFG_INJ_CHK |
| [6] | PERR4 | W1C | 组 4 = STA_ERR |
| [7] | PERR5 | W1C | 组 5 = 命令在途奇偶粘滞 (读出 = flt 或粘滞本体, W1C 同时清两者; 事件本体走 esm_fault 轨) |
| [8] | PERR6 | W1C | 组 6 = STA_FAULT (2026-11-13 新增) |
| [31:9] | — | — | 保留, 读 0 |

**STA_FAULT (0x1C, 2026-11-13 三轨统一新增):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [NUM_INT-1:0] | CNT | RW1C | cnt_par_err 逐通道粘滞 (计数器 Q/Q_n 失配 = 监视器自身故障, 1 拍脉冲置位优先于 W1C) |
| [31] | FLT_TEST | RW1C | FLT_SELFTEST keyed 自测位 (源级注入出 esm_fault 轨) |
| [30:NUM_INT] | — | — | 保留, 读 0 |

**CFG_REGST (0x18, 读回 0):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [3:0] | WKEY | W | 写 keyword, 必须为 4'b1010, 否则整写忽略 |
| [4] | REG_SELFTEST | W | 脉冲: 对 [11:8] REGSEL 选中的组注入校验错 (组号 0..6, >6 忽略; 注错只翻 parity, 数据不动, 重写该寄存器即治愈) |
| [5] | PAR_SELFTEST | W | 脉冲: 只置自测锁存 ("有 fault 无源", ESM 服务程序自检签名; 锁存双副本自愈, W1C 走 STA_PAR bit0) |
| [6] | FLT_SELFTEST | W | 脉冲: 置 STA_FAULT[31] 自测位 (keyed 源级注入, W1C STA_FAULT bit31 清) |
| [7] | — | — | 未用 |
| [11:8] | REGSEL | W | 自测组号选择 (0..6 对应 PERR 组 0..6) |
| [31:12] | — | — | 未用 |

**ID (0xFC):** RO, `32'h5AFE_1000 | IDX` (IDX 取低 8 位)。

### 7.5 信息来源

- `9.int_prot/rtl/int_prot_top.sv` (顶层参数/端口/集成结构)
- `9.int_prot/rtl/int_prot_regfile.sv` 文件头注释与实现 (寄存器地图/4bit 编码/PERR 组号/读出面)
- `9.int_prot/rtl/int_prot_core.sv` 文件头注释 (检测协议/参数约束)
- `9.int_prot/doc/design_spec.md` (机制/加固/集成约束交叉核对)

---

## 8. 10.dup_ctrl — dup_ctrl (DCLS 双核锁步比较控制)

### 8.1 概述

dup_ctrl 是 DCLS (双核锁步) 生成物 (dcls_auto.py 产出的 test_dcls.v 一类顶层) 与 mbus/ESM 之间的控制面, 补生成物的两个交付缺口: (1) `err_fusadcls_<mod>` 是比较器 err 的打拍电平、失配消失即回 0 (非 sticky) —— 本模块在 **dup 模块时钟 (mod_clk) 域**用粘滞捕获 wrap 逐功能拍**捕获粘滞**, 状态像同步回 mbus 寄存器面 (STA_ERR), 由软件 W1C 清除 (W1C 经命令握手跨域执行); (2) `dcls_fault_injection[1:0]` 是裸端口, 本模块提供 CFG_FI (模式) + CFG_INJ_EN (4bit 编码 + 写 key 双保险) 的寄存器化 FI 控制, 影子落 mod 域后组合直出。

**v3 钦定架构 (2026-11-08, 规则 23 双域 regfile 标准; 方法采 ia_bus_timeo regfile, 同构先例 edc_regfile)**: 每实例只服务**单个 dup wrapper** (一路 err_fusadcls_<mod>), 多 wrapper 各配一个 dup_ctrl 实例。`dup_ctrl_regfile` 是**唯一双域模块** (mbus + mod_clk, 全部 CDC/寄存器/err 粘滞收编在内), `dup_ctrl_top` 只剩端口壳 + mod 域复位同步。**每个寄存器都是所在域的 reg_wrap** (存储+偶校验+自测注错+自有 flt 粘滞): SW 直写面 = mbus 域 image (u_w_en/u_w_ien/u_w_fi/u_w_cmd + sta 像 u_err_s2/u_raw_s2 = sync_dff s1 + wrap s2), 功能消费面 = mod 域影子 (u_c_ena/u_c_ien/u_c_fi) + err 粘滞捕获 (u_err_st, 跟随型, 置位优先)。**一次合法写两域同施** (image 当拍 + 影子经握手); 在途保护两件 (PERR5 写锁存奇偶 + PERR6 命令奇偶); 忙丢显性化 (STA_CDC); 影子侧 key/码字复检 (双门)。v2 的裸准静态同步 (en_on/fi/sta_w1c 三条 sync_2dff) 与 Q/Q_n 捕获单元全部撤销; **FI 01↔10 直切允许** (握手原子交付 2bit payload, 00 中转协议作废)。

命令跨域 = ia 握手: `wr_fire` 拍锁存 `{wsel_q, wdata_q, wpar_q}` + 翻转 req_t (锁存后飞行窗口内静止 —— busy 门控阻止下一次 wr_fire, 无亚稳不需再打拍); mod 侧 STAGES 2FF + 边沿检出 req_edge 译码; 每 req_edge 翻 ack_t 应答 (含无操作译码); `cdc_busy = req_t != ack_s2`; **忙时到达的合法写 = 丢弃 + WR_DROPPED** (mbus 零等待不停等)。

机制一句话: err_i 在 mod_clk 域同域直入 u_err_st 置位 sticky (单功能拍必捕获), 像同步回 mbus 为 STA_ERR 并经 ESM 双轨上报; 一切配置/W1C/REGST 写经握手跨域、两域同施; fi_o = INJ_EN 解码开 ? FI 影子 : 00 (mod 域组合, 直连 dcls_fault_injection)。

总线接口: mbus (ce/wr/addr/wdata/par/rpar), ce 单拍, 组合 rdata 零等待; `addr[15:8]` = 实例号 IDX, `addr[7:0]` = 偏移; `par` = `^{addr,wr,wdata}` 命令在途偶校验。

顶层文件与模块: `10.dup_ctrl/rtl/dup_ctrl_top.sv`, 模块名 `dup_ctrl_top`。

**SW 契约 (v3)**: (a) 一切配置/W1C 写经握手跨域, **依赖性写前 poll STA_CDC[0] CFG_BUSY 到 0** (或按跨域往返 ~2×STAGES+2 拍两域间隔开); (b) mod_clk 停摆期间一切写被丢弃且 busy=1 可见 (隐性约束显性化); (c) 跨域生效以 poll 读到为准; (d) W1C 置位优先, 源在线清不掉, 撤源后写一次即可。`icg_mode` 不入寄存器, 由集成者接 DFT 信号或 tie 0。

### 8.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| IDX | 0 | mbus 实例号, 与 addr[15:8] 匹配 |
| ERR_SYNC_STAGE | 3 | 全部 CDC 同步链级数 (req/ack/err 像/影子 flt 回程统一): 2 或 3 |

### 8.3 IO 接口 (Ports)

时钟/复位:

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| clk | input | 1 | 时钟 (mbus 域, 寄存器面) |
| rstn | input | 1 | mbus 域复位，异步低有效，在 mbus 域裸用；独立 `mod_rstn` 端口已删除，`rstn` 同时是 mod 域唯一复位源 |
| mod_clk | input | 1 | dup wrapper 比较时钟 (DCLS 主时钟), err 捕获/命令生效域 |
| scan_mode | input | 1 | DFT: 旁路顶层 `u_mod_rst` 复位同步器 |

**复位方案 (规则 26)**: top 的 `u_mod_rst` 将 `rstn`（即 mbus 域复位）同步到 `mod_clk`，生成 `mod_rstn_s`，统一复位 regfile mod 域配置影子与 err sticky；下层不再自行例化 `fusa_rst_sync`。sticky 正常由 W1C 清除，`rstn` 全局复位时两域同清、CDC 握手对齐。

总线 (mbus):

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| ce | input | 1 | 片选/命令有效, 单拍 |
| wr | input | 1 | 写使能 (1=写, 0=读) |
| addr | input | 16 | 地址: [15:8]=实例号 IDX, [7:0]=寄存器偏移 |
| wdata | input | 32 | 写数据 |
| par | input | 1 | 命令负载偶校验 `^{addr,wr,wdata}` (apb2mbus 同深度同步广播) |
| rdata | output | 32 | 读数据, 组合读出零等待; 坏命令 (par 失配) 读驱 0 |
| rpar | output | 1 | 读回程偶校验 ^rdata, 无条件组合驱动 (mbus leaf 契约, 2026-11-08 增) |

DCLS 侧:

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| err_i | input | 1 | 单 dup wrapper 的 err_fusadcls_<mod> (mod_clk 域电平, 生成物已打拍), 同域直入 u_err_st (每功能拍必捕获) |
| fi_o | output | 2 | FI 模式 (mod_clk 域组合 = INJ_EN 解码开 ? FI 影子 : 00, 复位 00 fail-safe) -> **直连** dcls_fault_injection (影子已在 mod 域, 双方均无需再同步; 01↔10 直切允许) |

FuSa/ESM 输出 (双轨):

| 端口 | 方向 | 位宽 | 说明 |
| --- | --- | --- | --- |
| esm_err | output | 1 | DCLS 检错 = 监控职责错误 (= STA_ERR 寄存器面, 电平, 不可屏蔽) |
| esm_err_n | output | 1 | esm_err 反轨 |
| esm_fault | output | 1 | 监视器自身故障 (= 在途命令奇偶 PERR6 \| 在途写锁存奇偶 PERR5 \| 忙丢 WR_DROPPED \| 自测位, 查询面 STA_FAULT 0x20) |
| esm_fault_n | output | 1 | esm_fault 反轨 |
| reg_par_fault | output | 1 | 寄存器面奇偶错误 (存储型 PERR 组, PAR_FAULT 电平) |
| reg_par_fault_n | output | 1 | reg_par_fault 反轨 |

双轨互补校验由 ESM 侧负责 (本 IP 只输出互补轨)。

### 8.4 寄存器 (Register Map)

**总线访问机制:**

- mbus 单拍协议: ce 单拍有效, rdata 组合读出零等待; `addr[15:8]` = 实例号 IDX, `addr[7:0]` = 偏移。错实例访问与未映射地址读写均静默 (读回 0)。**合法偏移只有 0x00–0x20 与 0xFC (ID); 0x24–0xFB 整段为保留空洞** (读 0 / 写忽略 / 不发起 CDC 命令; 2026-12-03 修复: `range_ok` 改比 `addr[7:2]`, 此前 `addr[7:6]` 不参与译码、0x40/0x80/0xC0 起的偏移镜像到 0x00–0x20)。
- **一次合法写两域同施**: mbus image 当拍落地, mod 影子经握手 (~2×STAGES+2 拍两域); 忙时到达的合法写被**丢弃** (WR_DROPPED 置位, 两域都不动)。
- 命令在途奇偶 (PERR6): ce 拍用 {addr, wr, wdata} 重组比对 par, 失配 = APB→mbus 通路在途 1bit 损坏。fail-safe: **坏命令写不落任何寄存器 (含不翻 req_t)** + **读 rdata 驱 0** + PERR6 粘滞 (W=1 wrap, W1C 即重写重算)。全实例检查不 gate sel。
- 写 key (WKEY): CFG_INJ_EN 写必须带 `wdata[7:4] = 4'b1010`, CFG_REGST 写必须带 `wdata[3:0] = 4'b1010`, 否则整写忽略; **mbus image 与 mod 影子各自复检 key/码字 (双门)** —— 在途被扰的非法值进不了影子 (PERR5 已在 mbus 报)。
- 4bit 编码使能 (CFG_EN / CFG_INJ_EN): 与 int_prot 同规则 (d=4 纠 1bit 并**写回 image** / 平局默认方向: CFG_EN 开 fail-visible, CFG_INJ_EN 关 fail-safe; 写侧仅接受 1111/0000; 影子不纠正, 下次配置写经命令重载即愈)。
- W1C (经握手跨域): 写 STA_ERR bit0 = mod 域清除事件; **置位优先于清除** (源在线时清不掉, 撤源后可清); 清除生效延迟 ≈ 2×同步级数+2 拍 (两域), 软件 **poll 读到 0** 为准。**v3: PERR3 W1C 与 STA_ERR W1C 不再等价** —— PERR 位只清奇偶粘滞 (两域), 状态值由 STA_ERR bit0 清。
- 静息读值: STA_PAR 静息 (无 fault) 读 `0x2` (PAR_FAULT=0, PAR_FAULT_N=1); STA_CDC 静息读 0。

**寄存器总表:**

| 偏移 | 寄存器 | 访问 | 复位值 | 说明 |
| --- | --- | --- | --- | --- |
| 0x00 | CFG_EN | RW | 0x0000_000F | 监测使能 (err 粘滞置位门控), 4bit 编码; 门控在 mod 域影子解码处生效; 只门控 STA_ERR 新置位, STA_RAW 读出永不受门控 |
| 0x04 | CFG_INJ_EN | RW+key | 0x0000_0000 | 注错 (FI) 使能, 4bit 编码 (默认关); 写需 [7:4]=1010 |
| 0x08 | CFG_FI | RW | 0x0000_0000 | FI 模式 (00/01/10), 存储面自由读写; 输出 fi_o = INJ_EN 解码开 ? FI 影子 : 00 (mod 域组合) |
| 0x0C | STA_CDC | RW1C/RO | 0x0000_0000 | **v3 新增** 命令握手状态: [0] CFG_BUSY (RO) 跨域命令在途; [1] WR_DROPPED (W1C) 忙时到达的合法写被丢弃 (粘滞) |
| 0x10 | STA_ERR | W1C/RO | 0x0000_0000 | [0] DCLS err 粘滞 = mod 域 u_err_st 的同步像 (RO); 写 1 = mod 域清除事件 (经握手); 置位优先于清除, 撤源后跨域往返清 0 (poll 至 0) |
| 0x14 | STA_RAW | RO | 0x0000_0000 | [0] err 当前电平同步像 (区分"正在报"与"报过已粘滞")。诊断面, **允许漏拍** —— 保证捕获在 u_err_st |
| 0x18 | STA_PAR | RW1C/R | 静息读 0x2 | 寄存器奇偶校验状态 (组合读出面, house 标准布局) |
| 0x1C | CFG_REGST | W+key | — (读回 0) | 寄存器奇偶自测控制, 写需 [3:0]=1010 |
| 0x20 | STA_FAULT | RW1C/R | 0x0 | 监视器自身故障源查询面 (esm_fault 之源, 2026-11-13 三轨统一新增) |
| 0xFC | ID | RO | 32'h5AFE_2002 \| IDX | 实例识别 (v3 双域 regfile 改版标识; v2=2001, v1=2000) |

**CFG_EN (0x00):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [3:0] | EN | RW | 监测使能 4bit 编码: 1111=开, 0000=关, 其余整写拒绝 (mbus+mod 双门); 1bit 错最近邻纠回并写回 image; 复位 1111; 门控只作用于 STA_ERR 新置位 |
| [31:4] | — | — | 保留, 写 0 |

**CFG_INJ_EN (0x04):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [3:0] | INJ_EN | RW | 注错 (FI) 使能 4bit 编码: 1111=开, 0000=关, 其余整写拒绝 (双门); 复位 0000 |
| [7:4] | WKEY | W | 写 keyword, 必须为 4'b1010, 否则整写忽略 |
| [31:8] | — | — | 保留, 写 0 |

**CFG_FI (0x08):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [1:0] | FI | RW | FI 模式: 00 无 / 01 / 10; 存储面自由写, 输出侧受 INJ_EN 解码门控 (key+编码双保险下模式值本身不再加 key); **01↔10 直切允许** (握手原子交付 2bit payload, v2 的 00 中转协议作废) |
| [31:2] | — | — | 保留, 写 0 |

**STA_CDC (0x0C, v3 新增):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [0] | CFG_BUSY | RO | 跨域命令握手在途 (req_t != ack_s2); SW 契约: 依赖性写前 poll 此位到 0 |
| [1] | WR_DROPPED | W1C | CDC 忙时到达的合法写被丢弃 (sticky, fail-visible) |
| [31:2] | — | — | 保留, 读 0 |

**STA_ERR (0x10):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [0] | STA_ERR | W1C/RO | DCLS err 粘滞 (mod 域 u_err_st 跟随型 wrap 的同步像; 置位受 CFG_EN 影子门控)。读出 RO; 写 1 = mod 域清除事件 (经握手往返), 置位优先于清除: 源在线清不掉, 撤源后跨域往返清 0 (poll 至 0) |
| [31:1] | — | — | 读 0 |

**STA_RAW (0x14):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [0] | STA_RAW | RO | err 当前电平同步像, 用于区分"正在报"与"报过已被粘滞"; 不受 CFG_EN 门控; 诊断面, 允许漏拍 |
| [31:1] | — | — | 读 0 |

**STA_PAR (0x18, 组合读出面):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [0] | PAR_FAULT | RW1C | 电平 = 寄存器面 PERR 源或 + 自测锁存 (在途事件 PERR5/PERR6 本体与 WR_DROPPED 不在此电平, 走 esm_fault 轨); 写 1 只清自测锁存 (源仍置位时保持) |
| [1] | PAR_FAULT_N | RO | PAR_FAULT 反轨 |
| [8:2] | PERR6..PERR0 | W1C | bit = 2+组号, 清对应组**两域**粘滞 (mod 域组经握手 req_edge 清)。组: 0=CFG_EN / 1=CFG_INJ_EN / 2=CFG_FI (image+shadow 同组) / 3=STA_ERR (image + mod 粘滞捕获) / 4=STA_RAW (仅 image, mod 域无存储) / 5=**在途写锁存奇偶** ({wsel_q,wdata_q} 飞行窗口内 mbus 域检查, Q/Q_n 锁存 lane, 无注错目标, REGSEL=5 忽略) / 6=**命令在途奇偶** (W=1 wrap, W1C 即重写重算) |
| [31:9] | — | — | 保留, 读 0 |

**STA_FAULT (0x20, 2026-11-13 三轨统一新增):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [0] | CMD_PAR | RO | PERR6 命令在途奇偶粘滞电平 (W1C 在 STA_PAR[8]) |
| [1] | WLT_PAR | RO | PERR5 在途写锁存奇偶 lane 电平 (W1C 在 STA_PAR[7]) |
| [2] | WR_DROP | RO | WR_DROPPED 粘滞 (W1C 在 STA_CDC[1]) |
| [31] | FLT_TEST | RW1C | CFG_REGST[6] keyed 自测位 (源级注入出 esm_fault 轨) |
| [30:3] | — | — | 保留, 读 0 |

**CFG_REGST (0x1C, 读回 0):**

| 位 | 名称 | 访问 | 说明 |
| --- | --- | --- | --- |
| [3:0] | WKEY | W | 写 keyword, 必须为 4'b1010, 否则整写忽略 |
| [4] | REG_SELFTEST | W | 脉冲: 对 [11:8] REGSEL 选中的组注入校验错 (组 0/1/2 注 image+shadow 两域, 组 3 注 image+sticky, 组 4 注 image, 组 6 注 cmd wrap; 组 5 无目标忽略; >6 忽略; 注错只翻 parity, 数据不动 —— **治愈 = 重写该寄存器**; W1C/REGST 解码随同一命令跨域, 两域 flt 同施同清) |
| [5] | PAR_SELFTEST | W | 脉冲: 只置自测锁存 ("有 fault 无源", ESM 服务程序自检签名; 锁存双副本自愈, W1C 走 STA_PAR bit0) |
| [6] | FLT_SELFTEST | W | 脉冲: 置 STA_FAULT[31] 自测位 (keyed 源级注入, W1C STA_FAULT bit31 清) |
| [7] | — | — | 未用 |
| [11:8] | REGSEL | W | 自测组号选择 (0..6) |
| [31:12] | — | — | 未用 |

**ID (0xFC):** RO, `32'h5AFE_2002 | IDX` (IDX 取低 8 位; v3 双域 regfile 改版标识)。

### 8.5 信息来源

- `10.dup_ctrl/rtl/dup_ctrl_top.sv` (端口壳: 参数/端口透传)
- `10.dup_ctrl/rtl/dup_ctrl_regfile.sv` 文件头注释与实现 (双域架构/寄存器地图/PERR 组号/握手与忙丢/加固规格)
- `10.dup_ctrl/doc/design_spec.md` v3.0 (背景/CDC 策略/加固规格/集成约束/T1–T17 验证计划, 2026-11-08)
- 规格全文: fusa 根 `.claude/skills/rtl-coding-style/SKILL.md` 规则 23 (跨域寄存器面标准)

---

## 9. common_modules — 公共基础单元

### 9.1 概述

`common_modules/` 是全仓 FuSa 设计共用的标准单元**单一源**目录 (2026-11-05 收编, 各设计从此引用, 禁止再留本地副本): 2 个同步器 + 1 个复位同步器 + 1 个寄存器保护 wrap, 共 4 个单元。全部为无编程寄存器面的纯 RTL 叶单元。

### 9.2 sync_2dff — 多位电平同步器

用途: 电平信号跨时钟域同步的标准单元 (CDC 第 1/2 级, 亚稳态吸收); 全仓信号同步一律例化本单元 (编码规则)。脉冲信号不可直通 (须源域 toggle 化)。**复位值固定 0** (2026-12-02: `RST_VAL` 复位电平参数退役): 需要非 0 复位值的信号 (如互补轨的 `_n` 位) 在本单元前后各取反一次 —— 移位链对取反线性, 逐拍等价 (样板: 9.int_prot `u_chk_sync` 的 chk 侧, 复位期间仍得互补空闲电平 0/1)。

| 参数 | 默认值 | 说明 |
|------|--------|------|
| WIDTH | 1 | 数据位宽 |
| STAGES | 2 | 同步级数: 2 (默认) 或 3 |

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| clk | input | 1 | 目的域时钟 |
| rstn | input | 1 | 复位, 异步低有效 |
| d | input | WIDTH | 源域来的电平输入 |
| q | output | WIDTH | 同步后输出 |

两个实现分支 (`define` 选择): `+define+DG_SIM` 仿真分支 = 行为 RTL (各设计 run 脚本同时带 `+define+DG_SIM` 和 `+define+HW_VP`); 都不定义 = ASIC 后端分支, 每 bit 例化工艺库 2FF 同步宏 `macro_dsync` (异步低有效复位 `clb`), STAGES=3 时在宏后再例化一级 `sync_dff` cell (同样用 cell 表征)。

### 9.3 sync_dff — 单级打拍器

用途: 同域/已同步信号的追加一拍延迟 (如 apb2mbus 中 toggle 同步链的第 3 拍)。**不吸收亚稳态**: CDC 第一/第二级必须用 sync_2dff, 本单元只作其后的补充拍。复位值固定 0; 需要非 0 复位值时在本单元前后各异或一次空闲值 (样板: 3.ia_bus_timeout `u_rail_sync` 前后异或 `RAIL_IDLE`, 复位期间 rail 镜像仍为空闲互补值 1010)。

| 参数 | 默认值 | 说明 |
|------|--------|------|
| WIDTH | 1 | 数据位宽 |

端口与 sync_2dff 相同 (clk / rstn / d / q)。

两个实现分支 (`define` 选择): `+define+HW_VP` 仿真分支 = 行为 RTL (本单元的仿真宏是 HW_VP, 与 sync_2dff / fusa_rst_sync 的 DG_SIM 不同); 都不定义 = ASIC 后端分支, 按 `+define+SAMSUNG_4LPP_6P25T` / `+define+SAMSUNG_4LPP_7P94T` 例化工艺库带异步复位的 DFF cell (复位经反相器由低有效转高有效)。

### 9.4 fusa_rst_sync — 复位同步器

用途: 复位入口标准单元: **异步断言 / 同步释放**——复位进来立即生效 (零延迟, 复位入口语义), 释放经固定 2 级同步对齐 clk (首级吸收亚稳, 第二级一整拍解析), 消除释放沿的 recovery/removal 违例。复位期间输出 0 (低有效), 释放后为 1。2026-12-02 由 `rst_sync` 更名, 同日收编工艺复位同步宏: 无参数 (原 `SYNC_LVL_NUM` / `DEF_VAL` 退役), 原 3 级例化 (1.hang_prot、3.ia_bus_timeout) 随之改为 2 级。

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| clk | input | 1 | 目的域时钟 |
| rstn | input | 1 | 原始异步低有效复位 (断言立即透传) |
| scan_mode | input | 1 | DFT: 1 = 输出 mux 直选原始 rstn (旁路同步链, 复位作为 ATPG 控制信号经主输入可控; 同步 FF 照常挂链) |
| rstn_s | output | 1 | 同步释放后的复位输出 |

两个实现分支 (`define` 选择): `+define+DG_SIM` 仿真分支 = 行为 RTL; 都不定义 = ASIC 后端分支, 例化工艺库带 scan 旁路的复位同步宏 `reset_sync_w_bypass`。

### 9.5 reg_wrap — 偶校验寄存器 wrap (SIL2)

用途: 每个 SW 可见寄存器一个实例: 存储 + 偶校验 FuSa 监视 (各 IP regfile 的标准件, PERR 组的组粒度即一个 wrap)。寄存器语义 (W1C / sticky / follow) 由 parent 编码——parent 算好下一拍值经 wdata/wr 写入, wrap 本身语义无关。

| 参数 | 默认值 | 说明 |
|------|--------|------|
| W | 32 | 寄存器位宽 |
| RESET | '0 | 复位值 |

| 端口 | 方向 | 位宽 | 说明 |
|------|------|------|------|
| clk | input | 1 | 寄存器所在域时钟 (wrap 域无关, parent 决定挂哪个域) |
| rst_n | input | 1 | 复位, 异步低有效 (释放对齐由顶层复位同步器保证) |
| wdata | input | W | 写数据 |
| wr | input | 1 | 写使能 |
| rdata | output | W | 读出 (存储本体) |
| selftest_key | input | 1 | 1 拍脉冲: 奇偶注错 (见下) |
| flt | output | 1 | 粘滞故障位 (电平, parent 聚合进 STA_PAR/ESM) |
| flt_w1c | input | 1 | W1C 清除, CPU 优先 |

机制: data_q 与偶校验 par_q **同拍整体装载**——数据位或校验位任一单 bit 翻转都失配 (`^data_q != par_q`, 双向 fail-visible); flt 粘滞带反相副本 (SEU 清 0 自愈回置位, 永不静默丢失); flt W1C CPU 优先, 活源下一拍重置; selftest_key 注错只动校验位**永不损坏 data_q** (随写注错 = 新数据奇偶存反; 单独注错 = 翻已存奇偶, 恢复 = 重写该寄存器)。

**验证现状（2026-12-05，VM VCS）**：单元 TB `common_modules/sim/tb_common_cells.sv`（`bash run_vcs.sh`，编译后先过 `tools/lint` 门禁）—— reg_wrap（W=8：复位 / 读写 / 注错 / 双轨自愈）、sync_2dff（2 级、3 级）与 sync_dff（图案打拍对齐）、fusa_rst_sync（释放 / `scan_mode` 旁路 / 功能返回），**83 checks 全过，五项覆盖率 100.00**（排除表为空）。该 TB 由 `tb_reg_wrap_secded` 演变而来：`reg_wrap_secded` 单元已于 2026-11-27 有意删除，其专用用例随之移除，其余四个单元的用例不变。

### 9.6 信息来源

- `common_modules/rtl/sync_2dff.sv` / `sync_dff.sv` / `fusa_rst_sync.sv` / `reg_wrap.sv` — 各文件头注释 (用途/参数/分支/机制) 与实现, 逐文件转录。
- `common_modules/sim/tb_common_cells.sv` — 单元 TB (用例清单见文件头)。

---

## 10. 11.audio_sram — audio_sram (音频 32bit SRAM 奇偶包封)

### 10.1 概述

audio_sram 是音频子系统共享 32bit SRAM 的 FuSa 数据面加固 IP：每次访问都是整 32bit 字（无 partial），在 RAM 接口处做奇偶拼位（写）与重算比较（读）。检错码为 **(33,32) 单校验位 parity —— 只检不纠**（v3，用户钦定 "不做 ECC 只做 parity"）：写侧 `p = ^{addr, data}`（**地址折入**，v3.1 零存储/零周期新增读侧错行 wrong-row 检出），读侧重算并与存储校验位比较，失配即置粘滞 `esm_err`，数据**原样交付**（raw delivery，标记坏而不再生）。单比特（数据位/校验位）100% 检出；同字双比特为文档化盲区，强制 bit interleave 摊物理 MBU。宏 33b（32+1 标准编译器字宽）。数据面/事件面在 sram_clk 域，配置面为 mbus leaf；规则 23 双域 regfile 收编全部 CDC。ID `5AFE_A002`。

主要子模块（各一句话）：

- `audio_sram_core`：SRAM 前端（音频主设备口）+ 奇偶生成/比较引擎（只检不纠，`si_rvalid` 命令拍后 1 拍）。
- `audio_sram_macro`：行为宏（33b；上电内容全 0 为合法奇偶码字，真实宏上电随机 → 初始化契约升级为强制）。
- `audio_sram_regfile`：双域寄存器文件（mbus + sram_clk），镜像/影子/粘滞/快照全 reg_wrap。

### 10.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
|---|---|---|
| `IDX` | 0 | mbus 实例号（`addr[15:8]`） |
| `DEPTH` | 1024 | SRAM 字数（2 的幂） |
| `SYNC_STAGE` | 3 | 跨域同步链级数（2\|3） |
| `AW` | `$clog2(DEPTH)` | SRAM 地址位宽（约束 AW ≤ 24） |

### 10.3 IO 接口 (Ports)

时钟 / 复位 / DFT：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `mbus_clk` | input | 1 | mbus 寄存器面时钟 |
| `mbus_rstn` | input | 1 | 异步低有效（mbus 域裸复位，不做同步） |
| `sram_rstn` | input | 1 | 异步低有效（sram 域裸复位，top 同步） |
| `scan_mode` | input | 1 | DFT：sram 域复位同步器旁路 |

mbus leaf（配置面）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `ce` / `wr` | input | 1 | 单拍命令使能 / 写 |
| `addr` | input | 16 | `[15:8]`=IDX 实例号，`[7:0]`=字节偏移 |
| `wdata` | input | 32 | 写数据 |
| `par` | input | 1 | `^{addr,wr,wdata}` 命令在途偶校验 |
| `rdata` | output | 32 | 组合读（零等待） |
| `rpar` | output | 1 | `^rdata` 读回程偶校验 |

SRAM 前端（sram_clk 域，音频主设备）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `sram_clk` | input | 1 | SRAM 独立时钟 |
| `si_csn` | input | 1 | 片选，低有效 |
| `si_wen` | input | 1 | 1=写 0=读 |
| `si_addr` | input | AW | 地址 |
| `si_wdata` | input | 32 | 写数据 |
| `si_rdata` | output | 32 | 读数据（原样交付，只检不纠） |
| `si_rvalid` | output | 1 | 读数据有效（命令拍后 1 拍） |

ESM 双轨：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `esm_err` / `esm_err_n` | output | 1 | 监控职责错误（奇偶失配检出，\|STA_ERR 同步像） |
| `esm_fault` / `esm_fault_n` | output | 1 | 监视器自身故障（CNT_DUP \| 在途奇偶 PERR5/PERR6 \| 忙丢 \| 自测位） |
| `reg_par_fault` / `reg_par_fault_n` | output | 1 | 寄存器面奇偶错误 |

### 10.4 寄存器 (Register Map)

mbus leaf，`[15:8]`=IDX，`[7:0]`=偏移，32bit。**合法偏移只有 0x00–0x20 与 0xFC (ID); 0x24–0xFB 整段为保留空洞** (读 0 / 写忽略 / 不发起 CDC 命令; 2026-12-03 修复: `range_ok` 改比 `addr[7:2]`, 此前 `addr[7:6]` 不参与译码、0x40/0x80/0xC0 起的偏移镜像到 0x00–0x20)：

| 偏移 | 名称 | 类型 | 字段 |
|---|---|---|---|
| 0x00 | `CFG_EN` | RW | `[3:0]` 监控使能 4bit 码（1111/0000；非法整写拒，1bit 错解码纠正写回，平局默认开 fail-visible；复位 1111）。门控在 sram 域影子解码处生效（经握手），数据交付永不受门控 |
| 0x04 | `CFG_INJ` | RW | `[7:4]` 写 key=1010（两域双门复检）；`[3:0]` 注错使能 4bit 码（平局默认关 fail-safe，复位 0000）；`[14:8]` pos = 存储位号+1（1..32=数据位 0..31，33=校验位，0/>33 不翻）；`[31:15]` 保留写 0 |
| 0x08 | `STA_ERR` | RW1C | `[0]` PERR_DET 奇偶失配检出（含注错）；`[1]` PERR_ORG 有机检出（注错期间屏蔽）。sram 域粘滞捕获，置位优先于 W1C |
| 0x0C | `STA_FAULT` | RW1C/R | 监视器自身故障源查询面（esm_fault 之源）：`[0]` CNT_DUP（计数器 Q/Q_n 失配，sram 域粘滞）；`[1]` CMD_PAR（RO，PERR5 在途命令奇偶）；`[2]` WLT_PAR（RO，PERR6 在途写锁存奇偶）；`[3]` WR_DROP（RO，W1C 在 STA_CDC[1]）；`[31]` FLT_TEST（RW1C，CFG_REGST[6] keyed 自测位） |
| 0x10 | `STA_PAR` | RW1C/R | 家族标准布局：`[0]` PAR_FAULT 电平（全 PERR 或 + 自测锁存）；`[1]` PAR_FAULT_N（RO 反轨）；`[8:2]` PERR6..PERR0（W1C，bit=2+组号，两域同清） |
| 0x14 | `CFG_REGST` | W(key) | `[3:0]` key=1010；`[4]` REG_SELFTEST（+`[11:8]` REGSEL 选组注入）；`[5]` PAR_SELFTEST（"有 fault 无源"）；`[6]` FLT_SELFTEST（源级注入 STA_FAULT[31]，出 esm_fault 轨）；读回 0 |
| 0x18 | `STA_LAT` | RO | 最近一次检出事件快照：`[8+AW-1:8]` ADDR（AW≤24）；`[7:0]` 保留 0（v2 SYN 字段随 syndrome 语义退役）。sram 域跟随型捕获，读出为准静态同步像 |
| 0x1C | `CNT_ERR` | RW | `[15:0]` 检出事件计数（饱和；sram 域 Q/Q_n 自检，失配→STA_ERR[1]+清 0 自愈+副本回贴；SW 写仅无事件拍生效，经握手）。读出为 sync_2dff 诊断副本 |
| 0x20 | `STA_CDC` | RW1C/R | `[0]` CFG_BUSY（RO，跨域命令在途）；`[1]` WR_DROPPED（W1C，忙时到达的合法写被丢弃，粘滞） |
| 0xFC | `ID` | RO | `32'h5AFE_A002 \| IDX` |

PERR 组号（STA_PAR bit = 2+组号）：0=CFG_EN / 1=CFG_INJ / 2=STA_ERR / 3=STA_FAULT / 4=STA_LAT / 5=命令在途奇偶 / 6=在途写锁存奇偶。PAR_FAULT = 全组或 + 自测锁存。

### 10.5 信息来源

- `11.audio_sram/rtl/audio_sram_top.sv` / `audio_sram_regfile.sv` / `audio_sram_core.sv` / `audio_sram_macro.sv` — 头注释（寄存器表/架构）与端口声明。
- `11.audio_sram/doc/design_spec.md` — 设计规格（背景/论证/顶层结构/寄存器/验证）。

---

## 11. 12.axi2sram_ctrl — axi2sram_ctrl (AXI4 256bit 从端 SRAM 控制器, ECC + FuSa)

### 11.1 概述

axi2sram_ctrl 是系统 NIC 从端 → 1MB SRAM 宏的 FuSa 控制器：AXI4 256bit 从口 + **(266,256) 单码字 SECDED 数据面**（256 数据 + 10 校验位：9 汉明 + 1 总偶 p；v4.1 用户钦定省面积 + 常规 SRAM 免 interleave，ECC 18→10b/行 −44%，并发纠 2→1，hpos≤127 与旧 (137,128) 码一致）+ 双域寄存器面（规则 23）+ 初始化引擎（v4.5 起**只由软件触发**，上电不自动扫片）+ 独占访问监视器 + **运行时 ECC/BYPASS 模式**（同一颗 IP 双用途：上电默认 bypass，ECC 开关为 4bit 码字、写入即生效，扫片只由软件的 INIT_REQ 触发；FuSa 工业用 ECC+RMW / 消费电子全旁路，软件规程见下）。v3.9 数据面防护（FSM one-hot 合法性 + cmdq/wskip 头词存储奇偶）补上 FMEDA 最大 DC 空洞。数据面/引擎在 axi_clk 域，配置面为 mbus leaf。ID `5AFE_A201`。

**AXI4 协议支持范围**（2026-11-26 验证 + 修复 BUG-1，见 `12.axi2sram_ctrl/doc/test_plan.md`）：
burst 支持 FIXED（每拍同址）/ INCR（起始地址可非对齐，非首拍对齐到 size）/ WRAP（len 1/3/7/15，起始按规范须对齐，非对齐时本 IP 容错按 size 下对齐）；size 0..5（≤ 总线 32B）、任意 WSTRB（字节粒度合并）；独占访问（监视器粒度 = {id, 首拍所在 32B 行}，单项）；id/user 原样回传；AW/AR 同拍竞争由 rac 严格轮询（RR）仲裁（v4.2，持续有效的一侧不会饿死另一侧），主设备不得依赖跨通道执行次序。性能（周期精确，`12.axi2sram_ctrl/doc/perf_report.md`）：AR→首 R 3 拍、AW→B 2 拍（WLAST→B 恒 2 拍）；读/写稳态各 1 行/拍（19.2 GB/s @600MHz，读写共用单口）；FuSa 部分写 RMW 2 拍/笔（BYPASS 1 拍）；ECC 单比特纠正不占周期；8B 窄拍每拍占一次行访问（有效载荷 25%，需 NIC upsizer 打包）。不支持/未定义：burst=11、size>5、地址越出 DEPTH×32B（高位截断别名，NIC 译码保证不发）、AWCACHE/PROT/QOS/REGION（无端口）；均无 SLVERR 防御（v3.6 退役）。

主要子模块（各一句话）：

- `axi2sram_ctrl_core`：AXI4 从端 → 标准 SRAM 口桥（引擎 5 状态 IDLE/RD/WR/RMWW/INIT，读交付 rs_pend 解耦，AW/AR 换向零气泡）。
- `mcu_sram_wrapper`：`ecc_enc`/`ecc_dec` (266,256) 编/译码 + 注错 + CERR/DERR 事件与快照 + 行宏（core 对宏侧只出标准 SRAM 口）。
- `axi2sram_ctrl_macro`：行为宏。
- `axi2sram_ctrl_regfile`：双域寄存器文件（mbus + axi_clk），镜像/影子/粘滞/快照全 reg_wrap。
- `fifo_sync`：同步 FIFO（命令/读跳过/写跳过/B 响应缓冲 bskip）。

**初始化与 ECC/BYPASS 的软件规程（v4.5，用户钦定）**：硬件**从不自动扫片** —— 复位释放后 AXI 接受立即放开，默认 bypass（ECC 关），非 FuSa 场景零配置直接使用；FuSa 场景由 RV 在 TCM/BROM 中执行初始化软件：

| 场景 | 软件动作 |
|---|---|
| 非 FuSa 上电 | 零配置，直接使用 |
| FuSa 上电 | 写 `CFG_CTRL=0x1AF`（key + 码字 1111 + INIT_REQ）→ 轮询 `STA_INIT[1] INIT_DONE`=1（全片扫零码字完成）→ 读回 `CFG_CTRL[3:0]`=1111 → 使用 |
| FuSa → 非 FuSa | 跳到非 SRAM 区执行 → 写 `0x00A0`（切 bypass，不扫片，数据保留；要干净数据写 `0x01A0` 扫零）→ 使用 |
| 非 FuSa → FuSa | 跳到非 SRAM 区执行 → 写 `0x1AF` → 轮询 INIT_DONE → 使用（整片清零重建 ECC） |
| 切换通用约束 | 切换 / 扫片窗口内软件保证无其它总线主机访问本 SRAM（硬件不做访问隔离：扫片只暂停新的 AXI 接受，队列中已接受的命令按序完成） |

`STA_INIT[1] INIT_DONE` = "最近一次软件扫片已完成"（INIT_REQ 接受拍清 0、扫完置 1、复位 0），上电后为 0。漏使能 ECC = 全程无 ECC 且事件面静默，上述序列与读回确认须列入 safety manual。

### 11.2 参数 (Parameters)

`axi2sram_ctrl_top` 全部 parameter（`LAW` 已移入 body `localparam`，2026-11-25 为 Verdi 源码解析合规）：

| 参数 | 默认值 | 说明 |
|---|---|---|
| `IDX` | 0 | mbus 实例号（`addr[15:8]`） |
| `DEPTH` | 32768 | 行数（2 的幂；32768×32B = 1MB） |
| `SIDW` | 4 | AXI ID 位宽 |
| `PAW` | 20 | AXI 地址端口位宽（≥ LAW+5） |
| `USERW` | 4 | AXI USER 位宽（aw/ar 入，b/r 回传） |
| `SYNC_STAGE` | 3 | 跨域同步链级数（2\|3） |
| `LAW` | `$clog2(DEPTH)` | 行地址位宽（body localparam，约束 LAW ≤ 21） |

### 11.3 IO 接口 (Ports)

时钟 / 复位 / DFT：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `mbus_clk` | input | 1 | mbus 寄存器面时钟 |
| `mbus_rstn` | input | 1 | 异步低有效（mbus 域裸复位，不做同步） |
| `axi_rstn` | input | 1 | 异步低有效（axi 域裸复位，top 同步） |
| `scan_mode` | input | 1 | DFT：axi 域复位同步器旁路 |

mbus leaf（配置面）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `ce` / `wr` | input | 1 | 单拍命令使能 / 写 |
| `addr` | input | 16 | `[15:8]`=IDX，`[7:0]`=偏移 |
| `wdata` | input | 32 | 写数据 |
| `par` | input | 1 | `^{addr,wr,wdata}` 命令在途偶校验 |
| `rdata` | output | 32 | 组合读 |
| `rpar` | output | 1 | `^rdata` 读回程偶校验 |

AXI4 从端（256bit，axi_clk 域）：

| 通道 | 端口 | 方向 |
|---|---|---|
| AW | `axi_awvalid`/`axi_awready` | in / out |
| | `axi_awid`[SIDW] / `axi_awaddr`[PAW] / `axi_awlen`[8] / `axi_awsize`[3] / `axi_awburst`[2] / `axi_awlock` / `axi_awuser`[USERW] | in |
| W | `axi_wvalid`/`axi_wready` / `axi_wdata`[256] / `axi_wstrb`[32] / `axi_wlast` | in/out/in/in/in |
| B | `axi_bvalid`/`axi_bready` / `axi_bid`[SIDW] / `axi_bresp`[2] / `axi_buser`[USERW] | out/in/out/out/out |
| AR | `axi_arvalid`/`axi_arready` / `axi_arid`[SIDW] / `axi_araddr`[PAW] / `axi_arlen`[8] / `axi_arsize`[3] / `axi_arburst`[2] / `axi_arlock` / `axi_aruser`[USERW] | in/out/in/in/in/in/in/in/in |
| R | `axi_rvalid`/`axi_rready` / `axi_rid`[SIDW] / `axi_rdata`[256] / `axi_rresp`[2] / `axi_rlast` / `axi_ruser`[USERW] | out/in/out/out/out/out/out |

SRAM 可访问指示（axi_clk 域，v4.5）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `oc_sram_rdy_o` | output | 1 | 电平 = `!(扫片挂起 \|\| 扫片中 \|\| 数据面冻结)`，core 寄存输出无毛刺。复位释放后下一拍即为 1；软件触发 INIT_REQ 的扫片期间为 0，扫完回 1；dp_fault 冻结期间为 0。**不得再用作 RV 复位释放门控**（扫片由 RV 自己的软件触发，门控会在扫片时复位 RV 自身）；供其它总线主机作访问放行条件或状态观测 |

ESM 双轨（mbus 域）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `esm_err` / `esm_err_n` | output | 1 | 监控职责错误（\|STA_ERR 同步像，含 DERR_ORG） |
| `esm_fault` / `esm_fault_n` | output | 1 | 监视器自身故障（CNT_DUP \| DP_FSM \| 在途奇偶 PERR6/PERR7 \| 忙丢 \| 自测位） |
| `reg_par_fault` / `reg_par_fault_n` | output | 1 | 寄存器面奇偶错误 |

### 11.4 寄存器 (Register Map)

mbus leaf，`[15:8]`=IDX，`[7:0]`=偏移，32bit。**合法偏移只有 0x00–0x3C 与 0xFC (ID); 0x40–0xFB 整段为保留空洞** (读 0 / 写忽略 / 不发起 CDC 命令; 2026-12-03 修复: `range_ok` 改比 `addr[7:2]`, 此前 `addr[7]` 不参与译码、0x80–0xBC 别名到 0x00–0x3C)：

| 偏移 | 名称 | 类型 | 字段 |
|---|---|---|---|
| 0x00 | `CFG_EN` | RW | `[3:0]` 监控使能 4bit 码（复位 1111 默认开） |
| 0x04 | `CFG_INJ1` | RW | `[7:4]` key=1010；`[3:0]` 注错使能 4bit 码（复位 0000 默认关）；`[19:11]` pos = 汉明位置 1..266（9bit，266=总偶 p）；`[10:8]` 保留写 0。读回 `[19:0]` = 上次合法写入值（key 原值，码字段经 SEC 纠正），`[31:20]` 读 0（v4.6 修复：此前 image 只存 `[18:0]`，pos≥256 读回丢 pos[8]） |
| 0x08 | `CFG_INJ2` | RW | 同构第二注错通道（同字两位 = 双比特注入） |
| 0x0C | `STA_ERR` | RW1C | `[0]` CERR 可纠；`[1]` DERR 不可纠；`[2]` DERR_ORG 有机不可纠（注错期间屏蔽）；`[4]` DP_FSM；`[5]` DP_CMDQ；`[6]` DP_WSKIP；`[7]` DP_RSKIP；`[8]` DP_BSKIP（v3.9/v4.0 数据面防护事件面：FSM=critical 冻结，fifo 词=毒化完成不冻结） |
| 0x10 | `STA_FAULT` | RW1C/R | 监视器自身故障源查询面（esm_fault 之源）：`[0]` CNT_DUP；`[1]` DP_FSM（FSM critical 冻结→SoC 复位级）；`[2]` CMD_PAR（RO，PERR6）；`[3]` WLT_PAR（RO，PERR7）；`[4]` WR_DROP（RO）；`[31]` FLT_TEST（RW1C，CFG_REGST[7]） |
| 0x14 | `STA_PAR` | RW1C/R | 家族标准布局：`[0]` PAR_FAULT；`[1]` 反轨；`[11:2]` PERR9..PERR0（W1C，两域同清） |
| 0x18 | `CFG_REGST` | W(key) | key=1010；`[4]` REG_SELFTEST + `[11:8]` REGSEL 0..9（组 7 无注错目标忽略）；`[5]` PAR_SELFTEST；`[6]` DP_SELFTEST（非侵入，五事件面同亮不冻结）；`[7]` FLT_SELFTEST |
| 0x1C | `STA_LAT` | RO | `[8:0]` SYN（9bit fail_syn）；`[10:9]` WORD（v4.1 恒 0）；`[25:11]` LINE |
| 0x20 | `CNT_CERR` | RW | `[15:0]` 可纠事件计数（饱和，Q/Q_n 自检） |
| 0x24 | `CNT_DERR` | RW | `[15:0]` 不可纠事件计数 |
| 0x28 | `STA_CDC` | RW1C/R | `[0]` CFG_BUSY（RO）；`[1]` WR_DROPPED（W1C） |
| 0x2C | `STA_INIT` | RO | `[0]` INIT_BUSY 扫片中；`[1]` INIT_DONE = **最近一次软件扫片已完成**（INIT_REQ 接受拍清 0、扫完置 1、复位 0；v4.5 起上电不扫片，复位后读 0） |
| 0x30 | `CFG_CTRL` | RW(key) | `[7:4]` key=1010；`[3:0]` **ECC 使能 4bit 码字**（0000 = ECC 关 = bypass，**复位默认**；1111 = ECC 开；写入即生效；单 bit 错最近邻纠正写回，平局按"保护使能"侧解码 = ECC 开；非法码整写拒绝，连 INIT_REQ 一并丢弃）；`[8]` INIT_REQ 扫片请求脉冲（全片写零，按当前模式编码；**唯一的扫片触发源**；读回 0）。读回 `[3:0]` = 生效码字，其余位读 0 |
| 0x34 | `STA_EXC` | RO | `[0]` EXCL_SET 独占监视器有效 |
| 0x38 | `SNAP_CMD` | RO | `[31:0]` 毒命令词低 32b（cmdq 头词奇偶失配消费拍锁存，复位清，诊断证据） |
| 0x3C | `SNAP_W` | RO | `[15:0]` {wlast, 毒拍行地址}（wskip 头词奇偶失配；LAW≤15） |
| 0xFC | `ID` | RO | `32'h5AFE_A201 \| IDX` |

PERR 组号（STA_PAR bit = 2+组号）：0=CFG_EN / 1=CFG_INJ1 / 2=CFG_INJ2 / 3=STA_ERR / 4=STA_FAULT / 5=STA_LAT / 6=命令在途奇偶 / 7=在途写锁存奇偶 / 8=CFG_CTRL image + ECC 使能码字影子（同组） / 9=STA_INIT/STA_EXC。

**回归与待办（2026-12-04，VM VCS，工作区真实公共单元）**：主 TB 4324 checks / proto 5 配置 / perf 45036 全 PASS。**综合注意（2026-12-04）**：`mcu_sram_wrapper` 注错掩码的"2 的幂位置 → 汉明位序号"原写 `$clog2(pos)`，参数为运行期变量，SoC 物理综合报 "non constant math functions is not supported for synthesis"；已改为常量边界 for + 常量下标（v4.1 引入，本地流程无综合环节故未暴露）。接口与寄存器不变；**GitHub 上已提交的版本仍是旧写法，需合入本次修改后重新综合**。**2026-12-05（`tools/lint` 门禁查出，见"通用约定·可综合性"）**：WRAP 拍地址的 `% c` 改为按位与（除数是运行期变量，会综合出除法器；规范下 c 恒为 2 的幂故等价，穷举 196 万组零差异）；组合块 `row_a` 补默认值（推演锁存告警）。回归同上全 PASS，且带门禁。待办：① 覆盖率排除文件在 v4.2–v4.6 后待重生成（其中 ECC 使能码字尚无单比特纠正注错用例，明细见 `design_spec.md` 覆盖率现状注记）；② 2026-12-01 评审项未改 —— 毒读按坏 len 出拍 / 跨行独占仍 EXOKAY / WSTRB=0 的成功独占写不清监视器 / FSM `st_bad` 为奇偶非 one-hot（多热漏检）。

### 11.5 信息来源

- `12.axi2sram_ctrl/rtl/axi2sram_ctrl_top.sv` / `axi2sram_ctrl_regfile.sv` / `axi2sram_ctrl_core.sv` / `axi2sram_ctrl_macro.sv` / `mcu_sram_wrapper.sv` / `fifo_sync.v` — 头注释与端口声明。
- `12.axi2sram_ctrl/doc/design_spec.md` — 设计规格（需求/架构/ECC/验证矩阵；v4.6）。
- `12.axi2sram_ctrl/doc/test_plan.md` / `perf_report.md` — AXI 协议完备性验证计划与性能基线。

---

## 12. 13.aon_ctrl — aon_ctrl (AON 域 L1/L2 FCHM 错误码捕获)

### 12.1 概述

aon_ctrl 是 AON (Always-On) 域的 **L1/L2 FCHM (Fault Channel Monitor) 错误码捕获 IP**：单 `apb_clk` 时钟域的 APB3 从端寄存器面，**纯捕获状态面**（无配置寄存器）。L1/L2 FCHM 在 `cf_wr` 有效拍把 `err_code` 锁存进各自只读状态寄存器，SW 经 APB3 读回；捕获事件同时置粘滞 `STA_CAP` 供 SW 轮询（W1C 清）。每个存储寄存器都是 `reg_wrap` 实例（存储 + 偶校验 + 自带粘滞 flt），奇偶故障聚合为 `reg_par_fault/_n` 双轨送 ESM。单域无 CDC；复位同步在 top（`npor` → `u_apb_rst` → `apb_rstn`）。合法地址 0x00–0x10 与 0xFC，其余读 0、写忽略。ID `A0C0_1000`。

主要子模块（各一句话）：

- `aon_ctrl_top`：集成顶层（薄壳）——APB3 从端 + FCHM 捕获输入 + ESM 双轨；复位同步 `u_apb_rst`（`fusa_rst_sync`）+ regfile 例化。
- `aon_ctrl_regfile`：寄存器文件——APB3 译码 + 捕获 + 奇偶保护（reg_wrap）+ ID。

### 12.2 参数 (Parameters)

| 参数 | 默认值 | 说明 |
|---|---|---|
| `ECW` | 8 | err_code 位宽（l1/l2 同宽） |
| `IDX` | 0 | 实例号（ID 低字节） |

### 12.3 IO 接口 (Ports)

时钟 / 复位：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `apb_clk` | input | 1 | APB 时钟（单域） |
| `npor` | input | 1 | AON 上电复位，异步低有效；不在 IP 内直接使用 —— top 的 `u_apb_rst`（`fusa_rst_sync`）同步到 `apb_clk` 后以 `apb_rstn` 给 regfile |
| `scan_mode` | input | 1 | DFT：复位同步器旁路（`npor` 原样直通，断言/释放立即生效）；2026-12-04 新增 |

APB3 从端：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `apb_paddr` | input | 8 | 字节偏移 |
| `apb_psel` / `apb_penable` | input | 1 | 选通 / 使能 |
| `apb_pwrite` | input | 1 | 写 |
| `apb_pwdata` | input | 32 | 写数据 |
| `apb_prdata` | output | 32 | 读数据 |
| `apb_pready` | output | 1 | 零等待（恒 1） |

L1/L2 FCHM 捕获输入（apb_clk 域）：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `l1_fchm_cf_wr` / `l2_fchm_cf_wr` | input | 1 | 写使能：vld 拍锁存 err_code |
| `l1_fchm_err_code` / `l2_fchm_err_code` | input | ECW | 捕获错误码 |

ESM 双轨：

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `reg_par_fault` / `reg_par_fault_n` | output | 1 | 寄存器面奇偶错误（本 IP 无 esm_err/esm_fault 轨） |

### 12.4 寄存器 (Register Map)

APB3，`paddr[7:0]`，32bit，零等待（`pready=1`）：

| 偏移 | 名称 | 类型 | 字段 |
|---|---|---|---|
| 0x00 | `L1_ERR_CODE` | RO | `[ECW-1:0]` L1 FCHM 捕获错误码（`cf_wr` 拍锁存） |
| 0x04 | `L2_ERR_CODE` | RO | `[ECW-1:0]` L2 FCHM 捕获错误码 |
| 0x08 | `STA_CAP` | RW1C | `[0]` L1_CAP / `[1]` L2_CAP 捕获粘滞（置位优先于 W1C） |
| 0x0C | `STA_PAR` | RW1C/R | `[0]` PAR_FAULT 电平（全 PERR 源或 + 自测锁存；写 1 只清自测锁存）；`[1]` PAR_FAULT_N（RO 反轨）；`[4:2]` PERR2..PERR0（W1C，bit=2+组号） |
| 0x10 | `CFG_REGST` | W(key) | `[3:0]` key=1010（否则整写忽略）；`[4]` REG_SELFTEST（对 `[11:8]` REGSEL 选中组注入；组 0/1/2=L1/L2/STA_CAP，>2 忽略）；`[5]` PAR_SELFTEST（只置自测锁存，"有 fault 无源"）；读回 0 |
| 0xFC | `ID` | RO | `32'hA0C0_1000 \| IDX` |

PERR 组号（STA_PAR bit = 2+组号）：0=L1_ERR_CODE / 1=L2_ERR_CODE / 2=STA_CAP。PAR_FAULT = PERR0\|PERR1\|PERR2\|自测锁存。

**偏移译码（2026-12-05 修）**：合法地址 = 0x00–0x10 与 0xFC；范围检查 `range_ok = (paddr[7:2] <= 4) || id_sel` 连 `paddr[7:5]` 一起看，其余偏移（0x14–0xF8，含 0x20 起的各 +0x20 / +0x40 / +0x80 / +0xC0 别名）**读 0、写忽略**。此前只取 `paddr[4:2]`（与 2026-12-03 修复前的五个 mbus 叶端同类），别名写能清 `STA_CAP`、清 PERR / 自测锁存、带 key 触发注错。TB 的 T8 覆盖别名读与四条写通路，并经变异检查（读译码 / `STA_CAP` W1C / `STA_PAR` W1C / `CFG_REGST` 四处守卫逐个拆掉均有用例失败）。

### 12.5 信息来源

- `13.aon_ctrl/rtl/aon_ctrl_top.sv` / `aon_ctrl_regfile.sv` — 头注释（寄存器表/架构）与端口声明。
- `13.aon_ctrl/doc/design_spec.md` — 设计规格（概述/架构/寄存器/捕获语义/奇偶保护/复位/验证）。
- `13.aon_ctrl/sim/tb_aon_ctrl.sv` — 集成 TB（T0–T8：复位与 `scan_mode` 旁路 / ID / 捕获 / `STA_CAP` W1C / 奇偶注错 / keyed 自测 / 地址范围守卫）。

**验证现状（2026-12-05，VM VCS）**：`bash run_vcs.sh` —— 编译后过 `tools/lint` 三道门禁，TB **61 checks 全过**，ESM 双轨全程互补。

---

## 附录 A. 仓库内非交付 RTL 的目录与工具

| 目录 | 内容 | 入口 |
|------|------|------|
| `4.fusa_ips[资料]/1.duplication` | DCLS 双核锁步自动复制工具 (单核 RTL → test_dcls.v 类锁步顶层) | `gen_dcls.sh` 一条命令 run/regress/clean; 权威实现 `script/dcls_auto_py3.py`, 规格见 `doc/SPEC.md`, demo `fusa_comparator.v` |
| `4.fusa_ips[资料]/2.sram_wrap_w.ecc` | SRAM ECC 包装 (SECDED 编解码 + 存储封装) | `ecc_secded.v` / `ecc_secded_tab.vh` + mem wrap |
| `4.fusa_ips[资料]/3.reg_gen_parity` | 寄存器面生成工具 (xlsx → SystemRDL + RTL + C 头) | `gen_regfile.sh`; 权威规格 `reg_gen_py/SPEC.md` |
| `14.sysctrl` | 系统控制寄存器 (mcusys_ciu) 的 reg_gen_parity 加固试验: `1.orig/mcusys_ciu.v` 原始寄存器文件 + `3.reg_gen_parity/` (工具副本, 含 `formal/` 原件↔生成件等价 miter), 暂无交付 FuSa RTL | `3.reg_gen_parity/gen_regfile.sh` |
| 仓库根 | 需求/分析输入: `FuSa_设计分析(参考TI_RM5xx).xlsx`, `X7A_MCUSys_功能安全设计方案.docx`, `SFF计算框架.xlsx`; 评审记录 `doc/rtl_review_2026-11-24.md` | — |

## 附录 B. 本次汇总发现的 RTL/文档不一致清单

以下 16 处为本次逐 IP 转录时与 RTL 交叉核对发现并修正的过期点 (正文均已按 RTL 列写; 修复源文档时按此清单逐条对齐即可):

| # | 设计 | 位置 | doc 侧写法 | RTL 实际 (正文采用) | 章 |
|---|------|------|-----------|---------------------|-----|
| 1 | hang_prot | regfile 头注释寄存器表 | CFG_REGST (0x28) 访问标 "W/R" | 读通路恒返回 0, design.md §7.1 亦标 WO → 按 WO (读恒 0) | 1.4 |
| 2 | hang_prot | design.md §10.2 | "presetn 与 rst 同源同步释放" | RTL 端口名为 `mbus_rstn` (无 presetn) | 1.4 |
| 3 | parity | edc_regfile.md §3.4 | STA_PAR 位域 [3:2] 保留 / [17:4]=PERR13..0 / [18]=PERR14 (位号 = 4+n), 访问示例期望值 (0x11/0x801/0x40001) 亦按旧布局 | RTL 读回 {15'b0, perr[14:0], _n, FAULT}: PERR bit = 2+组号, PERR14 在 bit16; design_spec.md §8.6 与 RTL 一致, md 为过期布局 | 2.4 |
| 4 | parity | edc_regfile.md 全文 | 0xAC 寄存器称 STA_REGPAR | RTL 注释与 design_spec 均称 STA_PAR | 2.4 |
| 5 | ia_bus_timeo | ia_bus_timeo_regfile.md 总表 | SCMTHRESH1 复位写 0x00000000FF (9 个十六进制位, 笔误) | RTL 头注释与参数均为 16'h00FF (0x0000_00FF) | 3.4 |
| 6 | ia_bus_timeo | regfile 头注释表 / md | STA_PAR (0x24) 复位写 0x00000000 (头注释) / 0x00000002 (md) | 静息读回实为 0x2 (bit1 = ~PAR_FAULT 恒 1) | 3.4 |
| 7 | ia_bus_timeo | ia_bus_timeo_regfile.md 首行标题 | "ia_timeo_gen_regfile 寄存器说明" | 现模块名 `ia_bus_timeo_regfile` | 3.5 |
| 8 | cmm | doc §6.4 流程文字 | STA_PAR 位号 "[17] PAR_SELFTEST / [15:4] group k / W1C bit 4+k" (与同文件 §6.0 表亦矛盾) | RTL: [0] PAR_FAULT / [1] _n / [14:2] PERR (bit = 2+组号; 组 11→bit13, 组 12/CMD→bit14) | 4.4 |
| 9 | cmm | doc §6.1 第 7 步 | ERRSTAT/SRCSTAT/FUSTAT 与 STA_PAR 并列 "expect 0x2" | 前三者静息为 0, 仅 STA_PAR = 0x2 | 4.4 |
| 10 | apb2mbus | doc §3.4 参数表 | 列有 AW=16 / DW=32 两个参数 | RTL 文件头明确不设 (mbus 协议定宽 16b 地址/32b 数据) | 5.2 |
| 11 | reset_checker | doc §5.2 表 | ID 偏移 0x00 | RTL OFF_ID = 0xFC (house 布局 ID 在尾) | 6.4 |
| 12 | reset_checker | doc §5.7 (REGPAR) | [4]/[5]/[6]=wrap flt, [16]=PERR_CMD, [17]=PAR_SELFTEST, [18]=REG_PROT | RTL: [5:2]=PERR3..0, [6]=REG_PROT; PAR_SELFTEST 锁存无独立读出位 (经 [0] PAR_FAULT 体现) | 6.4 |
| 13 | reset_checker | doc §5.8 (REGST) | [4:0]TGT / [8]INJ / [9]PASS (§5.9 自检流程位号随之失效) | RTL: [3:0]key=1010 / [4]REG_SELFTEST / [5]PAR_SELFTEST / [11:8]REGSEL | 6.4 |
| 14 | reset_checker | doc §5.8 | 注入目标组 0..2 (>2 忽略) | RTL: 0..3 (组 3 = CMD wrap), >3 忽略 | 6.4 |
| 15 | int_prot | design_spec.md §3 文件表 | rtl/int_prot.sv / module int_prot | 实际 rtl/int_prot_core.sv / module int_prot_core (top 内例化名 u_int_prot) | 7.1 |
| 16 | dup_ctrl | design_spec.md §3 表 | STA_PAR 复位值 0x0 | RTL 组合读出面 bit1 = ~par_fault 静息 1, 静息读值 0x2 (v2 规格表已改标 "静息读 0x2", 已一致; **v3 规格已于 2026-11-08 全文重写**, 本条为历史记录) | 8.4 |

**2026-11-08 复核刷新记录** (RTL 演进导致的正文更新, 非源文档缺陷): 第 8 章按 dup_ctrl v3 (双域 regfile, 规则 23) 重写 —— 新增 STA_CDC 0x0C / ID 改 5AFE_2002 / PERR 扩 7 组 (在途锁存+命令奇偶) / scan_mode 新端口 / FI 01↔10 直切允许 / STA_ERR W1C 与 PERR3 W1C 分离; 第 2 章按两级架构重写 —— edc_top 改为独立聚合器 leaf (STA_PARCORE/STA_RAIL 等, ID EDC0_2000), edc_core 为单 AXI 口旁路 IP (SIDE 角色), edc_regfile 增 STA_MISC 0xB4 busy/drop 面; 第 3 章同构重写 —— ia_bus_timeo_core (单口两流, ID 4941_0002) + ia_bus_timeo_top 聚合器 (ID 4941_2000); 第 1/3 章复位极性改 rstn (2026-11-07 全仓清仓); 全仓 mbus leaf 增 rpar 读回程奇偶契约 (第 1/2/3/4/6/7/8 章 + 第 5 章桥 rpar 检查与 rpar_evt)。

**2026-12-04 刷新记录** (RTL 演进导致的正文更新, 非源文档缺陷): ① "通用约定"新增"偏移译码"条, 第 1 / 3 / 8 / 10 / 11 章寄存器节补合法偏移与空洞范围 —— 五个 regfile 的 `range_ok` 由只比 `wsel` 改为比较 `addr[7:2]` (2026-12-03); ② 第 11 章 axi2sram_ctrl 按 RTL v4.3~v4.6 更新 (v4.2 轮询仲裁此前已录入): v4.3 上电默认 bypass、v4.4 ECC 使能 4bit 码字 + INIT_REQ 移 [8]、v4.5 硬件不再自动扫片 (全软件规程) + 新端口 `oc_sram_rdy_o` (SRAM 可访问指示, 不作 RV 复位门控)、v4.6 CFG_INJ image 保 pos[8] (读回修复) + 偏移译码修复; ③ 第 12 章 aon_ctrl 补译码现状注记 (同类问题, 未改); ④ 2026-12-04 综合可移植性: axi2sram `mcu_sram_wrapper` 的 `inj_mask` 由 `$clog2(pos)` (运行期变量, SoC 物理综合报错 "non constant math functions") 改为常量循环, 第 11 章补"综合注意"注记 (接口/寄存器不变); ⑤ 全仓综合 lint 清理: `edc_top.sv` / `ia_bus_timeo_top.sv` 的 `sta_*_w` 声明宽度 (SoC 综合报端口位宽不匹配) / `fifo_sync.v`、`cmm_regfile.sv` 的无位宽常数 / `int_prot_core.sv`、`hang_prot_bdry_in.sv` 的重复端口声明 / `mcu_sram_wrapper.sv` 的 `hpos` 返回 9 位向量 —— 逻辑函数、接口、寄存器均不变, "通用约定"新增"可综合性"条。校验手段: 18 个模块的端口/参数名与 10 个 regfile 头注释寄存器表已脚本按名称对照 RTL, 除 `oc_sram_rdy_o` 外无漂移 (位宽/位域未逐项核对)。

**2026-12-05 刷新记录** (RTL 演进导致的正文更新, 非源文档缺陷): ① 第 12 章 aon_ctrl: 复位同步在 top 落实 (`u_apb_rst`, 新端口 `scan_mode`, 12.1 / 12.3 / 12.5 随之更新) + 偏移译码修复 (范围检查连 `paddr[7:5]`, 越界读 0 写忽略, 12.4 由"未修复"注记改为现状描述; TB 新增 T8, 61 checks); ② 第 11 章 axi2sram_ctrl: WRAP 拍地址 `% c` 改按位与、组合块 `row_a` 补默认值 (可综合性门禁查出, 功能等价, 接口/寄存器不变); ③ "通用约定·可综合性"补 `tools/lint` 三道门禁 (已接入全部 13 个 `run_vcs.sh`, 全仓回归全绿); ④ 第 9 章 common_modules: `reg_wrap_secded` 已有意删除 (11-27), 单元 TB 去掉 secded 用例并改名 `tb_common_cells.sv` (其余四个单元的用例不变)。校验手段同上 (名称级对照, 位宽/位域未逐项核对)。

---

*全文完。生成于 2026-11-07; 2026-11-08 复核刷新 (dup_ctrl v3 / parity 与 ia 两级架构 / rpar 契约); 2026-11-30 删除仓内已不存在的设计并重排章号; 2026-12-04 五个叶端偏移译码修复 + axi2sram_ctrl v4.2~v4.6。RTL 演进后请以各章"信息来源"所列源文件复核更新。*

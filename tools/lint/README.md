# tools/lint — 编译期 lint 与可综合性门禁

> 2026-12-04 建立（起因：SoC 物理综合两次报错）；2026-12-05 全仓 12 仓 + common_modules 接线并回归。

## 1. 为什么有它

2026-12-04 SoC 物理综合连续报了两类错，**都是回归能拦、却没人拦的**：

| 报错 | 根因 | 为什么回归没发现 |
| --- | --- | --- |
| `mcu_sram_wrapper.sv(104)` non constant math functions is not supported for synthesis | `$clog2(pos)` 用了运行期变量做实参 | VCS 正常编译仿真；Verilator 的 `--lint-only` 也不报（5.032 实测） |
| `edc_top.sv` Incompatible width for port `wdata`（32 vs 12） | 内部线声明成 `[NUM_CORE-1:0]`，连到 W=32 的 `reg_wrap` 端口 | VCS 从 11 月起每次编译都在 `compile.log` 里报 `Warning-[PCWM-W]`，但各仓 `run_vcs.sh` 只自检**仿真**日志，**编译日志没人看** |

本目录把这两类问题变成回归里的硬门禁：每次 vcs 编译之后自动检查，失败即停，不会进仿真、更不会打印 TB PASS。

## 2. 三道门禁

| # | 脚本 | 查什么 | 依赖 |
| --- | --- | --- | --- |
| 1 | `lint_gate.py` | **VCS 编译日志**里的 RTL 侧诊断：`PCWM` 端口连接位宽 / `CAWM` 连续赋值位宽 / `WMIA` 过程赋值位宽 / `IPDW` 端口重复声明 / `IWU` 隐式线 / `TFIPC` 实例端口未连全，以及任何 `Error-[...]` | VCS + 编译选项 `+lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L` |
| 2 | `syn_lint.py` | **规则型**可综合性检查（纯文本，不依赖工具）：`SYN01` 非常量实参的数学系统函数（`$clog2(pos)` 那一类）/ `SYN02` 延时、wait、forever、fork、force / `SYN03` real、time、`$random` 等 / `SYN04` initial / `SYN05` `===` / `SYN06` translate_off 不配对 / `SYN07` 端口重复声明。WARN 级：`SYN10` 系统任务、`SYN11` x/z 字面量与 inout、`SYN12` 变量除数 | python3 |
| 3 | `syn_check.py` | **Verilator** `--lint-only -Wall`（它本身就是一个把 RTL 综合成 C++ 的工具，对会综合出意外结构的写法比仿真器严格）：端口位宽、赋值截断、组合块推演出锁存（LATCH）、复位网络混用、多驱动等 elaboration 级问题。跑两个分支：仿真分支（与 `run_vcs.sh` 编的代码相同）+ 两套工艺角（公共单元的 ASIC 分支，工艺单元用空壳顶替） | Verilator 5.032 |

三道互补，谁也不覆盖谁：

- 第 1 道是**仿真器视角**，抓声明/连接类错误最准（有完整的类型信息）；
- 第 2 道专治"仿真器接受、综合器拒绝"的写法，Verilator 对 `$clog2(变量)` 不报，只有规则能兜住；
- 第 3 道是**综合器视角**，抓推演锁存、隐式位宽扩展这类仿真器只给告警甚至不给的 structural 问题。

## 3. 怎么跑

**回归里自动做（推荐，日常不用管）**。各仓 `sim/run_vcs.sh` 在每条 `vcs` 编译命令之后调用：

```bash
run_gate <设计关键字> <compile.log> || exit 1
```

日志里会看到：

```
== gate 1/3 VCS compile lint (axi2sram_ctrl) ==
== lint_gate [PASS] .../compile.log: 0 finding(s) (unlisted: ENUMASSIGN=1, ...)
== gate 2/3 syn_lint (axi2sram_ctrl) ==
   == syn_lint: PASS (ERROR=0, WARN=0; clean) ==
== gate 3/3 syn_check / Verilator (axi2sram_ctrl) ==
   == syn_check: PASS ==
   == syn_check: PASS ==
== gate: PASS (axi2sram_ctrl) ==
```

任一道失败会打印 `GATE FAILED (n/3)`，脚本以非 0 退出。

**手动全量**（不编译不仿真，十几秒；改了 RTL 还没跑回归时用）：

```bash
bash tools/lint/run_all.sh              # 全部设计: 规则门禁 + Verilator 两分支 + 门禁自测
bash tools/lint/run_all.sh axi2sram_ctrl cmm
```

**改了本目录的脚本、或改了 run_vcs.sh 的接线之后**：

```bash
python3 tools/lint/selftest.py          # 门禁自身的回归 (84 项)
```

门禁脚本也会有 bug，而门禁的 bug 是"静默放行"：写这三道门禁时标定抓出了 6 个检查器缺陷（正则漏了标签后缀、把结构体成员当端口重声明、拿 `vcs --version` 当环境探测、接线时把 helper 改成无限递归……），自测把它们逐条固化成用例。B 段要现场调 vcs 编译小用例，**要在登录 shell 里跑**（PATH 上有 vcs）。

## 4. 环境变量

| 变量 | 作用 |
| --- | --- |
| `FUSA_LINT=0` | 跳过全部三道。**仅供临时调试**，提交前必须去掉 |
| `FUSA_SYN_CHECK=0` | 只跳第 3 道（Verilator）。`12.axi2sram_ctrl/sim/run_proto_regress.sh` 里用了：6 路并行回归不重复跑同一个设计 |
| `FUSA_LINT_STRICT=1` | 没装 Verilator 时第 3 道判失败（默认打印 SKIP 并放行） |
| `VERILATOR_BIN` | verilator 可执行文件。默认 PATH 上的 `verilator`，其次 `~/tools/verilator-src/bin/verilator` |
| `VERILATOR_ROOT` | 不必手工 export：没设时由可执行文件位置推导 |
| `FUSA_DIR` | fusa 根目录（默认：本目录的上两级） |
| `FUSA_TMPDIR` | Verilator 的工作目录（默认 `/tmp`） |

## 5. 部署位置（必须知道）

门禁目录与各仓是**平级**的，`run_vcs.sh` 按 `../../tools/lint` 找它：

```
<fusa 根>/tools/lint/                  ← 本目录
<fusa 根>/1.hang_prot/sim/run_vcs.sh
<fusa 根>/12.axi2sram_ctrl/sim/run_vcs.sh
...
```

VM 上对应 `~/work/tools/lint`（2026-12-05 已部署）。**同步各仓到 VM 时要把 `tools/` 一起带上**；没带的话 `run_vcs.sh` 会在编译前明确报错停下：

```
ERROR: tools/lint/gate.sh 不存在 —— 门禁脚本缺失。把 fusa 根的 tools/ 目录一并同步过来 ...
```

这是有意的：缺门禁脚本 = 失败，不悄悄跳过。

## 6. 豁免

**自动豁免**：位置落在 `// synopsys translate_off ... translate_on` 区域内的发现（仿真专用代码，综合流程会先剔掉），`syn_check` 自动豁免并在输出里列为 `waived(translate_off)`，不需要登记。

**登记豁免**（`waivers.tsv`，tab 分隔 5 列）：`设计关键字 | Verilator 标签 | 文件路径正则 | 告警消息正则 | 理由`。

- 四项全部命中才放过，**一条只放过一个具体位置**，不是关掉整类检查；
- 按**消息**而不是行号登记（行号会随编辑漂移）；
- 理由必须写清楚为什么综合不受影响；能用等价改写消掉的就不要豁免；
- 长期不命中的豁免应当删除——`syn_check` 会打印 `NOTE waiver never matched` 提醒。

现有 2 条（都在 hang_prot）：`SYNCASYNCNET`（同步用法在 `translate_off` 仿真监视块里，可综合代码中该复位全是异步用法）、`WIDTHTRUNC`（`ridx` 节拍计数器索引截位——截位不等价，故保留原写法并豁免）。

**只统计不拦的标签**（合法且普遍，`info=` 里给个数供参考）：`WIDTHEXPAND`、`UNUSEDSIGNAL`、`UNUSEDPARAM`、`PINCONNECTEMPTY`、`DECLFILENAME`、`TIMESCALEMOD`、`VARHIDDEN` 等。例外：**端口连接位宽不匹配在 Verilator 里也归 WIDTHEXPAND/WIDTHTRUNC，但消息含 "port connection"，这类一律拦截**。

## 7. 新设计怎么接入 / 遇到新的综合报错

**新设计接入**（三步）：

1. `designs.tsv` 加一行：`关键字<TAB>仓目录<TAB>顶层模块`（多个顶层用 `|`；仓目录下必须有 `rtl/filelist.f`，公共单元通过它嵌套引用）；
2. 该仓 `sim/run_vcs.sh` 的 `vcs` 命令加 `+lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L`——**这串开关不能省**：同一段端口位宽不匹配的代码，不带开关时 VCS 只报 `PCWM-W`，开关补上了 `CAWM`/`WMIA`/`TFIPC`/`IWU`；
3. 复制 `run_gate` 小函数到脚本顶部（照任何一个已接线的脚本抄，10 行），编译后调用 `run_gate <关键字> <compile.log> || exit 1`。接完跑一遍 `selftest.py`，E 段会逐个脚本核对。

**遇到新的综合报错类别**：在 `syn_lint.py` 加一条规则，并在 `selftest.py` 里加对应用例（一个必报 + 一个不该报），让这个坑只踩一次。

行为宏模型（`rtl/*_macro.sv`）由 `syn_check.py` 自动换成 `stubs/` 里的同端口空壳；新增带行为宏的设计时要在 `stubs/` 下补一个。

## 8. Verilator 安装

VM 上已装（无 root，源码树内构建）：`~/tools/verilator-src/bin/verilator`，5.032（2025-01-01），构建日志 `~/tools/verilator_build.log`。

```bash
git clone https://gitee.com/mirrors/verilator.git verilator-src && cd verilator-src
git checkout v5.032
autoconf && ./configure --prefix=$HOME/tools/verilator && make -j8
# 直接用 bin/verilator，不必 make install
```

## 9. 局限（必读）

- **不是综合器**。不做工艺映射、时序、DFT、CDC、物理实现检查；**SoC 顶层集成处的问题（SoC 例化 IP 时的端口位宽、跨模块的参数不匹配）只有在 SoC 环境才查得到**。签核仍然是 SoC 综合流程，这里只负责把已知的坑挡在回归里。
- Verilator 不查非常量实参的 `$clog2`（5.032 实测），由 `syn_lint` 的 `SYN01` 兜底；`syn_lint` 是文本规则，没写过规则的新写法它不认识。
- 第 1 道只覆盖**本次真正重新编译的模块**——VCS 增量编译不会重报未变模块的诊断。首次启用、或想全量复查时先 clean build。
- 工艺角只验证 ASIC 分支能 elaboration，不验证工艺单元本身（空壳顶替）。
- 第 1 道只拦 RTL 文件：`sim/` 目录下的文件和 `tb_*` 文件一律不拦（TB 的同类写法是常规用法）；其余路径一律按 RTL 处理（宁可误拦，不可漏拦）。

## 10. 目录内容

| 文件 | 说明 |
| --- | --- |
| `gate.sh` | 回归脚本的入口：依次跑三道，任一失败返回非 0 |
| `lint_gate.py` | 第 1 道：扫 VCS 编译日志 |
| `syn_lint.py` | 第 2 道：规则型；`--files a.sv` 可直接给文件，`--list` 列设计 |
| `syn_check.py` | 第 3 道：Verilator；`--mode=sim\|asic`，`--list` |
| `run_all.sh` | 一键全量 + 自测 |
| `selftest.py` | 门禁自身的回归（A 规则 / B VCS 日志 / C Verilator / D 真实设计 / E 各仓接线） |
| `designs.tsv` | 设计清单：关键字 / 仓目录 / 可综合顶层 |
| `waivers.tsv` | 登记豁免 |
| `stubs/` | 行为宏空壳（`axi2sram_ctrl_macro` / `audio_sram_macro`）、工艺单元空壳（`tech_cells_lint.sv`） |

## 11. 当前状态（2026-12-05）

全仓 12 仓 + common_modules，门禁生效、全新编译：**三道门禁在所有仓全部 PASS**，回归结果见各仓文档。规则门禁 45 个 RTL 文件 0 报警；Verilator 仿真分支 18 个顶层 + 两套工艺角 32 个顶层全过，登记豁免 2 条。

门禁建立当天查出的真实问题（均已修）：

| 问题 | 被哪道查出 |
| --- | --- |
| `mcu_sram_wrapper.sv` 的 `$clog2(pos)`（SoC 综合报错） | 规则 `SYN01` |
| `edc_top.sv` / `ia_bus_timeo_top.sv` 的 `sta_*_w` 位宽（SoC 综合报错） | VCS 日志 `PCWM`+`CAWM` |
| `axi2sram_ctrl_core.sv` WRAP 地址的 `% c`（可变除数 → 地址通路上综合出除法器） | 规则 `SYN12` |
| `axi2sram_ctrl_core.sv` 组合块 `row_a` 未在所有路径赋值（推演锁存告警） | Verilator `LATCH` |
| `int_prot_core.sv` / `hang_prot_bdry_in.sv` 端口重复声明 | VCS 日志 `IPDW` |
| `hang_prot` 两个 top 的隐式空连接、多处隐式位宽截断/扩展 | VCS 日志 `IWU` / `CAWM` / `WMIA` |

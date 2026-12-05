#!/bin/bash
# gate.sh — 回归脚本用的门禁入口 (fusa 根 tools/lint/, 2026-12-04)
#
# 用法 (各仓 sim/run_vcs.sh 在每条 vcs 编译命令之后, 经脚本内的 run_gate 小函数调用):
#     bash "$LINT/gate.sh" <设计关键字> <compile.log> [compile.log ...]
#   run_gate 负责"tools/ 目录没同步过来时明确报错", 本脚本被调用时它一定存在。
#   设计关键字见 designs.tsv (hang_prot / parity / ia / cmm / apb2mbus /
#   reset_checker / int_prot / dup_ctrl / audio_sram / axi2sram_ctrl /
#   aon_ctrl / common)。
#
# 三道门禁, 任一失败即返回非 0 —— run_vcs.sh 都带 set -e, 会就此停下, 不进入
# 仿真, 更不会打印 TB PASS:
#   1. lint_gate.py  VCS 编译日志: 端口/赋值位宽不匹配、端口重复声明、隐式线、
#                    实例端口未连全。前端的 vcs 命令必须带
#                    +lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L (否则 VCS 只报默认子集)。
#                    只覆盖"本次真正重新编译过"的模块 (VCS 增量编译不会重报
#                    未变模块的诊断)。
#   2. syn_lint.py   规则型可综合性检查 (不依赖工具): 非常量实参的数学系统
#                    函数 ($clog2(pos) 这类, SoC 综合报错而仿真正常)、延时、
#                    initial、实数类型、全等比较 ...
#   3. syn_check.py  Verilator 综合视角 lint: 端口位宽 / 赋值截断 / 推演锁存 /
#                    复位混用。仿真分支 + 两套工艺角 (公共单元的 ASIC 分支)。
#                    未安装 Verilator 时打印 SKIP 并放行。
# 环境变量:
#   FUSA_SYN_CHECK=0  只跳过第 3 道 (并行回归里避免重复跑)
#   FUSA_LINT=0       三道全跳过 —— 仅供临时调试, 提交前必须去掉
set -u
LINT="$(cd "$(dirname "$0")" && pwd)"
KEY="${1:?usage: gate.sh <design-key> <compile.log> ...}"
shift

if [ "${FUSA_LINT:-1}" = "0" ]; then
   echo "== gate: SKIPPED (FUSA_LINT=0) =="
   exit 0
fi

echo "== gate 1/3 VCS compile lint ($KEY) =="
python3 "$LINT/lint_gate.py" "$@"
rc=$?
if [ $rc -ne 0 ]; then
   echo "GATE FAILED (1/3): 编译日志里有 RTL 侧的位宽/声明类问题, 见上"
   exit 1
fi

echo "== gate 2/3 syn_lint ($KEY) =="
out=$(python3 "$LINT/syn_lint.py" "$KEY" 2>&1)
rc=$?
if [ $rc -ne 0 ]; then
   echo "$out"
   echo "GATE FAILED (2/3): 不可综合的写法, 见上 (tools/lint/syn_lint.py)"
   exit 1
fi
echo "$out" | grep -E "^(== syn_lint: .*ERROR=|WARN)" | sed 's/^/   /'

echo "== gate 3/3 syn_check / Verilator ($KEY) =="
if [ "${FUSA_SYN_CHECK:-1}" = "0" ]; then
   echo "   SKIP (FUSA_SYN_CHECK=0)"
else
   for mode in "--mode=sim" "--mode=asic"; do
      out=$(python3 "$LINT/syn_check.py" "$KEY" "$mode" 2>&1)
      rc=$?
      if [ $rc -ne 0 ]; then
         echo "$out" | grep -vE "^(PASS|waived\(table\))" | sed 's/^/   /'
         echo "GATE FAILED (3/3): Verilator 综合视角 lint ($mode) 有未豁免的发现"
         exit 1
      fi
      echo "$out" | grep -E "^(== syn_check:|SKIP)" | tail -1 | sed 's/^/   /'
   done
fi
echo "== gate: PASS ($KEY) =="

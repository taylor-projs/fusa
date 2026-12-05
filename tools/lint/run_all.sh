#!/bin/bash
# run_all.sh — 一次性对全部设计跑可综合性门禁 (tools/lint, 2026-12-04)
#
#   bash tools/lint/run_all.sh              # 全部设计
#   bash tools/lint/run_all.sh axi2sram_ctrl cmm
#
# 做什么: syn_lint (规则型) + syn_check (Verilator: 仿真分支 + 两套工艺角),
#         对 designs.tsv 里的每个设计。不编译、不仿真, 几秒到十几秒。
#         第一道门禁 (VCS 编译日志) 不在这里 —— 它需要编译日志, 已内建在
#         各仓 sim/run_vcs.sh 里, 每次编译自动做。
# 环境变量: FUSA_DIR, VERILATOR_BIN (见 README.md); 找不到 Verilator 时
#         syn_check 打印 SKIP 并放行 (FUSA_LINT_STRICT=1 可改成失败)。
# 退出码: 0 = 全部通过; 1 = 任一设计有未豁免的发现。
set -u
cd "$(dirname "$0")" || exit 1
export FUSA_DIR="${FUSA_DIR:-$(cd ../.. && pwd)}"

rc_all=0
echo "######## syn_lint (规则型可综合性检查) ########"
python3 syn_lint.py "$@" || rc_all=1

for mode in "--mode=sim" "--mode=asic"; do
   echo "######## syn_check (Verilator $mode) ########"
   if [ $# -gt 0 ]; then
      out=$(python3 syn_check.py "$mode" "$@" 2>&1)
   else
      out=$(python3 syn_check.py "$mode" 2>&1)
   fi
   rc=$?
   echo "$out" | grep -E "^(PASS|FAIL|ERROR|SKIP|NOTE)" | sed -E 's/  +info=.*//'
   echo "$out" | grep -E "^(   (Warning|Error)|   waived)" | head -60
   tail1=$(echo "$out" | grep -E "^== syn_check:" | tail -1)
   echo "$tail1"
   if [ "$tail1" != "== syn_check: PASS ==" ]; then rc_all=1; fi
done

echo "######## 门禁自测 (selftest.py: 门禁脚本自身的回归) ########"
python3 selftest.py > /tmp/lint_selftest.log 2>&1
rc=$?
grep -E "^(BAD|SKIP|== selftest)" /tmp/lint_selftest.log
[ $rc -ne 0 ] && rc_all=1

echo "######## run_all: $([ $rc_all -eq 0 ] && echo PASS || echo FAIL) ########"
exit $rc_all

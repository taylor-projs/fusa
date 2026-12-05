#!/bin/bash
# axi2sram_ctrl — VCS 编译仿真 + Verdi 查看 (在 Linux VM 内运行)
# 前提: 已 source Synopsys 环境变量 (VCS/Verdi 在 PATH 上, NOVAS_HOME 已设)
# 用法: bash run_vcs.sh          # 编译 + 仿真 (fsdb + 覆盖率 vdb) + 结果自检
#       bash run_vcs.sh verdi    # 只起 Verdi 打开已有 fsdb
#       bash run_vcs.sh cov      # 起 Verdi coverage GUI 查看覆盖率
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# 编译期门禁 (fusa 根 tools/lint/): 位宽/声明类 lint + 可综合性检查, 见 tools/lint/README.md
# 每次 vcs 编译后 run_gate <设计关键字> <compile.log>; tools/ 没同步过来时明确报错, 不悄悄跳过
LINT="$(cd "$(dirname "$0")/../../tools/lint" 2>/dev/null && pwd)" || LINT=""
run_gate () {
   [ "${FUSA_LINT:-1}" = "0" ] && return 0
   if [ ! -f "$LINT/gate.sh" ]; then
      echo "ERROR: tools/lint/gate.sh 不存在 —— 门禁脚本缺失。把 fusa 根的 tools/ 目录一并同步过来 "
           "(见 tools/lint/README.md); 临时跳过: FUSA_LINT=0"
      return 1
   fi
   bash "$LINT/gate.sh" "$@"
}
RTL="$ROOT/rtl"
SIM="$ROOT/sim"
# 产物在 sim/obj_vcs (要求 12.axi2sram_ctrl 位于 VM 本地文件系统).
# 若从 VMware 共享目录(hgfs)直接跑, hgfs 不支持符号链接,
# 用 VCS_OUT=/本地路径 覆盖
OUT="${VCS_OUT:-$SIM/obj_vcs}"
TOP=tb_axi2sram_ctrl
mkdir -p "$OUT"

# filelist (公共单元走 fusa 根 common_modules/ 单一源)
cat > "$OUT/filelist.f" <<EOF
$ROOT/../common_modules/rtl/reg_wrap.sv
$ROOT/../common_modules/rtl/sync_2dff.sv
$ROOT/../common_modules/rtl/sync_dff.sv
$ROOT/../common_modules/rtl/fusa_rst_sync.sv
$RTL/axi2sram_ctrl_macro.sv
$RTL/fifo_sync.v
$RTL/mcu_sram_wrapper.sv
$RTL/axi2sram_ctrl_core.sv
$RTL/axi2sram_ctrl_regfile.sv
$RTL/axi2sram_ctrl_top.sv
$SIM/tb_axi2sram_ctrl.sv
EOF

# 覆盖率只统计 DUT (tb_axi2sram_ctrl.dut), 排除测试台
cat > "$OUT/cov.cfg" <<EOF
-tree $TOP
+tree $TOP.dut
EOF

# 五指标全收; cond 的向量裁剪/残余洞由 raw+excluded 双报告审计, 不再关闭.
CM="-cm line+cond+fsm+tgl+branch"

if [ "$1" = "verdi" ]; then
   if [ ! -f "$OUT/$TOP.fsdb" ]; then echo "no $OUT/$TOP.fsdb, run sim first"; exit 1; fi
   shift
   # 优先载 KDB (VCS -kdb 生成, 与仿真二进制同源): Verdi 源码解析器不支持
   # 参数口列表里的 localparam (macro/wrapper/top 三处 LAW=$clog2(DEPTH)),
   # 自行 elaboration 会塌模块头 -> 层次无 linkage. KDB 载入无此问题.
   if [ -f "$OUT/simv.daidir/simv.kdb" ]; then
      exec verdi -kdb "$OUT/simv.daidir/simv.kdb" -ssf "$OUT/$TOP.fsdb" "$@"
   else
      echo "NOTE: no simv.kdb -- fallback to source elaboration (localparam-in-#() modules lose linkage)"
      exec verdi -sverilog +define+DG_SIM +define+HW_VP -f "$OUT/filelist.f" -top $TOP -ssf "$OUT/$TOP.fsdb" "$@"
   fi
fi

if [ "$1" = "cov" ]; then
   if ! ls "$OUT/simv.vdb/snps/coverage/db/testdata"/* >/dev/null 2>&1; then
      echo "no coverage testdata in $OUT/simv.vdb -- run 'bash run_vcs.sh' first"
      exit 1
   fi
   shift
   exec verdi -cov -covdir "$OUT/simv.vdb" "$@"
fi

# ---------------------------------------------------------------------------
# proto 模式: tb_axi2sram_proto (AXI 协议 / 随机并发 / 边界 补充验证)
#   bash run_vcs.sh proto                      # 基线 DEPTH=256
#   PROTO_TAG=d32k PROTO_PV="DEPTH=32768" bash run_vcs.sh proto
#   PROTO_TAG=fast PROTO_PV="AXI_HP=2" bash run_vcs.sh proto      # axi 快于 mbus
#   PROTO_TAG=slow PROTO_PV="AXI_HP=60" bash run_vcs.sh proto     # axi 慢于 mbus
#   bash run_vcs.sh perf                       # 性能测试 (tb_axi2sram_perf, 输出 PERF 行)
#   PROTO_PV 为空格分隔的顶层参数覆盖 (DEPTH/AXI_HP/MBUS_HP/NTX/SEED); WAVES=1 带 fsdb
# ---------------------------------------------------------------------------
if [ "$1" = "proto" ] || [ "$1" = "perf" ]; then
   PMODE="$1"
   PTAG="${PROTO_TAG:-base}"
   PTOP=tb_axi2sram_$PMODE
   PUP=$(echo "$PMODE" | tr a-z A-Z)
   POUT="$SIM/obj_vcs/${PMODE}_$PTAG"
   mkdir -p "$POUT"
   sed "s#tb_axi2sram_ctrl.sv#tb_axi2sram_$PMODE.sv#" "$OUT/filelist.f" > "$POUT/filelist.f"
   printf -- "-tree %s\n+tree %s.dut\n" "$PTOP" "$PTOP" > "$POUT/cov.cfg"
   PV=""
   for kv in ${PROTO_PV:-}; do
      PV="$PV -pvalue+$PTOP.$kv"
   done
   WDEF=""
   if [ "${WAVES:-0}" = "1" ]; then WDEF="+define+FSDB"; fi
   echo "== [$PMODE:$PTAG] vcs compile (params: ${PROTO_PV:-default}) =="
   rm -rf "$POUT/simv.vdb"
   vcs -full64 -sverilog +define+DG_SIM +define+HW_VP +lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L +v2k \
       -timescale=1ns/1ps \
       -debug_access+all -kdb -lca \
       $CM -cm_hier "$POUT/cov.cfg" -cm_dir "$POUT/simv.vdb" \
       $WDEF $PV \
       -f "$POUT/filelist.f" -top $PTOP \
       -o "$POUT/simv" -Mdir="$POUT/csrc" \
       -l "$POUT/compile.log"
   # ---- 编译期门禁 (tools/lint): 位宽/声明类 lint + 可综合性检查, 失败即停 ----
   run_gate axi2sram_ctrl "$POUT/compile.log" || exit 1
   echo "== [$PMODE:$PTAG] simulate =="
   cd "$POUT"
   ./simv $CM -cm_name ${PMODE}_$PTAG -l sim.log
   if grep -qE "FAIL|failed at|Error-" sim.log; then
      echo "ERROR: [$PMODE:$PTAG] failures in sim.log:"
      grep -nE "FAIL|failed at|Error-" sim.log | head -60
      exit 1
   fi
   if ! grep -q "^$PUP PASS" sim.log; then
      echo "ERROR: [$PMODE:$PTAG] $PUP PASS line not found (hang/crash?)"
      tail -30 sim.log || true
      exit 1
   fi
   grep "^$PUP PASS" sim.log
   grep -E "INFO|^PERF PF" sim.log | head -200
   urg -dir simv.vdb -report urg_report -format both > /dev/null 2>&1 || true
   grep -A 6 "Total Coverage" urg_report/dashboard.txt 2>/dev/null || true
   exit 0
fi

echo "== vcs compile (with coverage) =="
rm -rf "$OUT/simv.vdb"
vcs -full64 -sverilog +define+DG_SIM +define+HW_VP +lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L +v2k \
    -timescale=1ns/1ps \
    -debug_access+all -kdb -lca \
    $CM -cm_hier "$OUT/cov.cfg" -cm_dir "$OUT/simv.vdb" \
    +define+FSDB ${EXTRA_DEFINE:-} \
    -f "$OUT/filelist.f" -top $TOP \
    -o "$OUT/simv" -Mdir="$OUT/csrc" \
    -l "$OUT/compile.log"

# ---- 编译期门禁 (tools/lint): 位宽/声明类 lint + 可综合性检查, 失败即停 ----
run_gate axi2sram_ctrl "$OUT/compile.log" || exit 1

echo "== simulate (collect coverage) =="
cd "$OUT"
./simv $CM -cm_name run1 -l sim.log

# ---- 结果自检 (SVA/TB $display 不进退出码, 必须查文本) ----
if grep -qE "FAIL|RAIL-FAIL|failed at|Error-" sim.log; then
   echo "ERROR: failures found in sim.log:"
   grep -nE "FAIL|RAIL-FAIL|failed at|Error-" sim.log | head -40
   exit 1
fi
# T25h 故意打四个 SEU 背门非法目标; 数量必须精确为 4, 其他用例误打会失败.
seu_illegal_n=$(grep -c "SEU-FI illegal target" sim.log || true)
if [ "$seu_illegal_n" -ne 4 ]; then
   echo "ERROR: expected 4 intentional SEU illegal-target diagnostics, got $seu_illegal_n"
   exit 1
fi
if ! grep -q "^TB PASS: all checks passed" sim.log; then
   echo "ERROR: TB PASS line not found -- TB likely hung or crashed."
   echo "check: tail -40 $OUT/sim.log"
   tail -40 sim.log || true
   exit 1
fi
echo "== self-check OK: $(grep -c '^  PASS' sim.log) checks passed =="

if ! ls simv.vdb/snps/coverage/db/testdata/* >/dev/null 2>&1; then
   echo "ERROR: simv finished but no coverage testdata was written."
   exit 1
fi

echo "== coverage summary (raw) =="
urg -dir simv.vdb -report urg_report -format both > /dev/null 2>&1 || true
grep -A 20 "Total Coverage" urg_report/dashboard.txt 2>/dev/null || \
   echo "(summary in $OUT/urg_report/, or view in GUI)"

echo "== done =="
echo "   波形:   bash run_vcs.sh verdi   ($OUT/$TOP.fsdb)"
echo "   覆盖率: bash run_vcs.sh cov     ($OUT/simv.vdb)"

#!/bin/bash
# ia_bus_timeout (mbus leaf 版) — VCS 编译仿真 + Verdi 查看 (在 Linux VM 内运行)
# 前提: 已 source Synopsys 环境变量 (VCS/Verdi 在 PATH 上, VERDI_HOME 已设)
# 用法: bash run_vcs.sh          # 编译 + 仿真 (fsdb + 覆盖率 vdb)
#       bash run_vcs.sh verdi    # 只起 Verdi 打开已有 fsdb
#       bash run_vcs.sh cov      # 起 Verdi coverage GUI 查看覆盖率
set -e

ROOT="$(cd "$(dirname "$0")" && pwd)"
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
# 产物在 ./obj_vcs (要求位于 VM 本地文件系统).
# 注意: 若从 VMware 共享目录(hgfs)直接跑, hgfs 不支持符号链接,
# VCS 链接会报 "ln: Operation not supported"; 那种场景用 VCS_OUT=/本地路径 覆盖
OUT="${VCS_OUT:-$ROOT/obj_vcs}"
TOP=tb_ia_timeo_gen_wrap
mkdir -p "$OUT"

cat > "$OUT/filelist.f" <<EOF
$ROOT/../../common_modules/rtl/sync_dff.sv
$ROOT/../../common_modules/rtl/sync_2dff.sv
$ROOT/../../common_modules/rtl/fusa_rst_sync.sv
$ROOT/../../common_modules/rtl/reg_wrap.sv
$ROOT/../rtl/ia_bus_timeo_mon.sv
$ROOT/../rtl/ia_bus_timeo_regfile.sv
$ROOT/../rtl/ia_bus_timeo_core.sv
$ROOT/../rtl/ia_bus_timeo_top.sv
$ROOT/tb_ia_timeo_gen_wrap.sv
EOF

# 覆盖率只统计 dut0 (全激励叶端) + u_agg 聚合器, 排除测试台自身。
# dut1 是同一叶端模块的第二实例: 星型译码/OR 合并/per-core sticky 的
# 功能行为由 P2b/P9/P12/P16 测到, 但其实例域 bin 需整套 P3-P14 镜像
# 激励才有意义 —— 不重复采集, 模块定义域由 dut0+agg 全覆盖。
cat > "$OUT/cov.cfg" <<EOF
-tree tb_ia_timeo_gen_wrap
+tree tb_ia_timeo_gen_wrap.dut0
+tree tb_ia_timeo_gen_wrap.u_agg
EOF

# 五指标覆盖率; cond 与 line/fsm/tgl/branch 共用同一 vdb.
CM="-cm line+cond+fsm+tgl+branch"

if [ "$1" = "verdi" ]; then
   if [ ! -f "$OUT/$TOP.fsdb" ]; then echo "no $OUT/$TOP.fsdb, run sim first"; exit 1; fi
   shift
   exec verdi -sverilog +define+DG_SIM +define+HW_VP -f "$OUT/filelist.f" -top $TOP -ssf "$OUT/$TOP.fsdb" "$@"
fi

if [ "$1" = "cov" ]; then
   # vdb 骨架在编译期就会生成, 必须有 testdata 才算仿真真正收集了覆盖率
   # (V-2023.12 起 testdata 下按 -cm_name 建子目录, 不再是 *.test 平铺)
   if ! ls "$OUT/simv.vdb/snps/coverage/db/testdata"/* >/dev/null 2>&1; then
      echo "no coverage testdata in $OUT/simv.vdb -- run 'bash run_vcs.sh' first"
      exit 1
   fi
   shift
   # coverage 模式不认 -f/-top; 源码注解由编译期 -kdb 生成的 kdb 提供
   exec verdi -cov -covdir "$OUT/simv.vdb" "$@"
fi

echo "== vcs compile (with coverage) =="
rm -rf "$OUT/simv.vdb"   # 清旧库; 编译期重建 design/shape, 运行期追加 testdata
# -P ... 链接 Verdi FSDB dumper PLI ($fsdbDumpvars 需要)
vcs -full64 -sverilog +define+DG_SIM +define+HW_VP +lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L +v2k \
    -timescale=1ns/1ps \
    -debug_access+all -kdb -lca \
    $CM -cm_hier "$OUT/cov.cfg" -cm_dir "$OUT/simv.vdb" \
    +define+FSDB \
    -P "$VERDI_HOME/share/PLI/VCS/LINUX64/novas.tab" \
       "$VERDI_HOME/share/PLI/VCS/LINUX64/pli.a" \
    -f "$OUT/filelist.f" -top $TOP \
    -o "$OUT/simv" -Mdir="$OUT/csrc" \
    -l "$OUT/compile.log"

# ---- 编译期门禁 (tools/lint): 位宽/声明类 lint + 可综合性检查, 失败即停 ----
run_gate ia "$OUT/compile.log" || exit 1

echo "== simulate (collect coverage) =="
cd "$OUT"
./simv $CM -cm_name run1 -l sim.log

if ! ls simv.vdb/snps/coverage/db/testdata/* >/dev/null 2>&1; then
   echo "ERROR: simv finished but no coverage testdata was written."
   echo "check: tail -40 $OUT/sim.log"
   exit 1
fi

# TB 自检结果: "ERR:" 行 / SVA 断言失败行 (" failed at ") / 缺最终
# TB PASS 行都算失败 (此前脚本完全不查 TB 结果, 盲区)
if grep -q "ERR:" sim.log; then
   echo "ERROR: TB reported errors:"; grep "ERR:" sim.log | head -20
   cd "$ROOT"; exit 1
fi
if grep -q " failed at " sim.log; then
   echo "ERROR: SVA failures:"; grep " failed at " sim.log | head -20
   cd "$ROOT"; exit 1
fi
if ! grep -q "TB PASS" sim.log; then
   echo "ERROR: TB did not print its final PASS line"
   cd "$ROOT"; exit 1
fi

echo "== coverage summary (raw) =="
urg -dir simv.vdb -report urg_report -format both > urg_raw.log 2>&1
grep -A 20 "Total Coverage" urg_report/dashboard.txt 2>/dev/null || \
   echo "(summary in $OUT/urg_report/, or view in GUI)"

# 五指标结构排除: tgl_struct_excl.el + misc_struct_excl.el (line/cond/branch).
# 仅包含常量/零扩展/标量化死位及 reg_wrap 端口绑定造成的不可达臂.
# 多文件必须用 -elfilelist; 单 vdb 用 -excl_strict, 已覆盖旧项会直接报错.
EXCL="$ROOT/tgl_struct_excl.el"
MISC_EXCL="$ROOT/misc_struct_excl.el"
EXCL_LIST="$OUT/excl_files.lst"
if [ ! -f "$EXCL" ] || [ ! -f "$MISC_EXCL" ]; then
   echo "ERROR: missing structural exclusion file(s)"
   cd "$ROOT"; exit 1
fi
printf "%s\n" "$EXCL" "$MISC_EXCL" > "$EXCL_LIST"
echo "== coverage summary (structural exclusions applied) =="
urg -dir simv.vdb -elfilelist "$EXCL_LIST" -excl_strict \
    -report urg_report_excl -format both > urg_excl.log 2>&1
grep -A 20 "Total Coverage" urg_report_excl/dashboard.txt 2>/dev/null || \
   echo "(summary in $OUT/urg_report_excl/)"

echo "== done =="
echo "   波形:   bash run_vcs.sh verdi   ($OUT/$TOP.fsdb)"
echo "   覆盖率: bash run_vcs.sh cov     ($OUT/simv.vdb)"

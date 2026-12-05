#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
selftest.py — 门禁自身的回归 (tools/lint, 2026-12-04)

门禁脚本也会有 bug, 而门禁的 bug 是"静默放行": 2026-12-04 写这三道门禁时,
标定抓出了 6 个检查器缺陷 (正则漏了标签后缀、把结构体成员当端口重声明、
求值顺序拿到 None 的退出码、vcs --version 被当成环境探测、给回归脚本接线时
把 helper 函数改成了无限递归 ...) —— 每一个都会让门禁空转、挂死或照样打印
PASS。所以修改 tools/lint 下任何脚本、或改各仓 sim/run_vcs.sh 的门禁接线
之后, 先跑本自测:

  python3 tools/lint/selftest.py        (B 段需要 PATH 上有可用的 vcs, 即登录 shell)

用例 = "已知会出问题的写法" 与 "合法写法" 各一组, 逐条核对判定:
  A. syn_lint (规则型): 纯文本, 不依赖工具
  B. lint_gate (VCS 编译日志): 现场用 vcs 编译小用例; 环境不可用则 SKIP
  C. Verilator 的能力边界 + syn_check 对全部真实设计
  D. syn_lint 对全部真实设计
  E. 各仓 run_vcs.sh 里的 run_gate 接线 (缺 tools/ 时报错、FUSA_LINT=0 放行、不递归)
退出码: 0 = 全部符合预期; 1 = 有不符合; SKIP 不算失败, 但会明确列出。
"""
from __future__ import print_function

import os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.realpath(__file__))
FUSA = os.environ.get("FUSA_DIR") or os.path.dirname(os.path.dirname(HERE))
CM = os.path.join(FUSA, "common_modules", "rtl")
PY = sys.executable
LINTFLAGS = ["+lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L", "+define+DG_SIM", "+define+HW_VP"]
SCRIPTS = ["1.hang_prot", "2.parity", "3.ia_bus_timeout", "5.cmm", "6.apb2mbus", "8.reset_checker",
           "9.int_prot", "10.dup_ctrl", "11.audio_sram", "12.axi2sram_ctrl", "13.aon_ctrl",
           "common_modules"]

n_ok = n_bad = 0
skipped = []


def run(cmd, cwd=None, timeout=None):
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=cwd)
    try:
        out = p.communicate(timeout=timeout)[0]
    except subprocess.TimeoutExpired:
        p.kill()
        out = p.communicate()[0]
        return -9, out.decode("utf-8", "replace") + "\n<TIMEOUT: killed>"
    # 先 communicate() 再取 returncode (元组从左到右求值, 反序会拿到 None)
    return p.returncode, out.decode("utf-8", "replace")


def verdict(name, good, detail=""):
    global n_ok, n_bad
    print("%s %s" % ("ok   " if good else "BAD  ", name))
    if good:
        n_ok += 1
    else:
        n_bad += 1
        for l in detail.splitlines()[:12]:
            print("        | " + l[:200])


def read_tsv(path):
    rows = []
    with open(path) as f:
        for ln in f:
            ln = ln.split("#", 1)[0].strip()
            if ln and not ln.startswith("key\t"):
                rows.append([c.strip() for c in ln.split("\t")])
    return rows


W = tempfile.mkdtemp(prefix="lint_selftest_")


def w(rel, txt):
    p = os.path.join(W, rel)
    d = os.path.dirname(p)
    if not os.path.isdir(d):
        os.makedirs(d)
    with open(p, "w") as f:
        f.write(txt)
    return p


# ===========================================================================
print("== A. syn_lint (规则型可综合性检查) ==")
BAD = [
    ("#延时", "module a(input logic c, r, output logic q);\n always_ff @(posedge c or negedge r)\n"
              " if (!r) q <= 1'b0; else q <= #2 ~q;\nendmodule\n", ["SYN02"]),
    ("#(expr) 延时 + initial", "module b; logic q; initial q = #(3) 1'b1; endmodule\n", ["SYN02", "SYN04"]),
    ("initial", "module c; logic q; initial q = 1'b1; endmodule\n", ["SYN04"]),
    ("real 类型", "module d; real x; endmodule\n", ["SYN03"]),
    ("time 类型", "module d2(input logic c); time t; always_ff @(posedge c) t <= 0; endmodule\n", ["SYN03"]),
    ("$random", "module e(output logic [7:0] q); assign q = $random; endmodule\n", ["SYN03"]),
    ("$isunknown", "module e2(input logic [3:0] a, output logic y); assign y = $isunknown(a);\nendmodule\n", ["SYN03"]),
    ("全等比较 ===", "module f(input logic [1:0] a, output logic y); assign y = (a === 2'b01);\nendmodule\n", ["SYN05"]),
    ("translate_off 不配对", "module g; logic q;\n// synopsys translate_off\ninitial q = 1;\nendmodule\n", ["SYN06"]),
    ("always 内 force", "module h; logic q; always_comb force q = 1'b0; endmodule\n", ["SYN02"]),
    ("$clog2(函数入参) —— SoC 综合报错的那一类",
     "module i(output logic [8:0] q);\n"
     " function automatic logic [8:0] f(input logic [3:0] p);\n  f = $clog2(p) + 1;\n endfunction\n"
     " assign q = f(4'd7);\nendmodule\n", ["SYN01"]),
    ("$clog2(模块信号)", "module j(input logic [3:0] s, output logic [8:0] q);\n"
     " assign q = 9'($clog2(s));\nendmodule\n", ["SYN01"]),
    ("端口重复声明", "module k(output logic [3:0] p);\n logic [3:0] p;\n assign p = '0;\nendmodule\n", ["SYN07"]),
    ("forever", "module m; logic q; always_comb forever q = 1'b1; endmodule\n", ["SYN02"]),
]
GOOD = [
    ("参数声明里的 $clog2 + 位宽引用", "module k1 #(parameter integer DEPTH = 8, parameter W = $clog2(DEPTH),\n"
     " parameter integer N2 = 4)(input logic c, output logic [W-1:0] a, output logic [$clog2(N2)-1:0] b);\n"
     " localparam integer CW = $clog2(DEPTH+1);\n localparam logic [3:0] X = 4'd3;\n"
     " always_ff @(posedge c) begin a <= '0; b <= '0; end\nendmodule\n"),
    ("实例化 #(.P(v)) 不是延时", "module l(input logic c, r, output logic q);\n"
     " sub #(.W(4)) u_sub (.clk(c), .rstn(r), .q(q));\nendmodule\n"
     "module sub #(parameter W = 1)(input logic clk, rstn, output logic q);\n"
     " always_ff @(posedge clk or negedge rstn) if (!rstn) q <= 1'b0; else q <= 1'b1;\nendmodule\n"),
    ("translate_off 包住的 initial/$error/===", "module m2(input logic c, r, output logic q);\n"
     " always_ff @(posedge c or negedge r) if (!r) q <= 1'b0; else q <= 1'b1;\n"
     "// synopsys translate_off\n always @(posedge c) if (q === 1'bx) $error(\"bad\");\n initial $display(\"hi\");\n"
     "// synopsys translate_on\nendmodule\n"),
    ("常量除数 / 注释与字符串里的关键字", "module n(input logic [5:0] x, output logic [4:0] y);\n"
     " assign y = 5'(x / 6'd3);\n // comment with #5 and $display and initial\n"
     " /* block $clog2(x) real */\nendmodule\n"),
    ("2 的幂取模写成按位与 (WRAP 地址的写法)", "module n2(input logic [31:0] al, input logic [7:0] len,\n"
     " input int unsigned n, output logic [31:0] a);\n"
     " int unsigned c, base;\n always_comb begin\n  c = (unsigned'(len) + 1) * n;\n"
     "  base = al & ~(c - 1);\n  a = base + ((al - base) & (c - 1));\n end\nendmodule\n"),
    ("结构体成员与端口同名 (不是重复声明)", "module o(output logic [3:0] p, input logic c);\n"
     " typedef struct packed { logic [3:0] p; logic v; } st_t;\n st_t r;\n"
     " always_ff @(posedge c) r.p <= r.p + 1'b1;\n assign p = r.p;\nendmodule\n"),
    ("同步复位风格的时序块 / casez", "module p2(input logic c, input logic [1:0] s,\n"
     " output logic [1:0] q);\n always_ff @(posedge c) begin\n  casez (s)\n"
     "   2'b1?: q <= 2'b01;\n   default: q <= 2'b10;\n  endcase\n end\nendmodule\n"),
]
SYNL = os.path.join(HERE, "syn_lint.py")
for name, txt, ids in BAD:
    rc, out = run([PY, SYNL, "--files", w("rtl/x.sv", txt)])
    got = set(l.split()[1] for l in out.splitlines() if l.startswith("ERROR"))
    verdict("syn_lint 报出   : " + name, rc == 1 and set(ids) <= got, out)
for name, txt in GOOD:
    rc, out = run([PY, SYNL, "--files", w("rtl/x.sv", txt)])
    verdict("syn_lint 不报   : " + name, rc == 0, out)

# ===========================================================================
print("== B. lint_gate (VCS 编译日志门禁) ==")
VCS = None
c = os.environ.get("VCS_BIN") or shutil.which("vcs")
if not c:
    skipped.append("B. lint_gate (PATH 上没有 vcs)")
else:
    # vcs --version 返回告警 + 非 0, 不能当探测用; 用一次最小编译确认环境 (license / VCS_HOME) 可用
    rc, out = run([c, "-full64", "-sverilog", w("probe/p.sv", "module p; endmodule\n"), "-top", "p",
                   "-o", "simv_p", "-Mdir=csrc_p", "-l", "p.log"], cwd=W)
    if rc != 0:
        skipped.append("B. lint_gate (vcs 在 PATH 上但编译探测失败 rc=%d —— 要在登录 shell 里跑)" % rc)
    else:
        VCS = c

if VCS is not None:
    B = os.path.join(W, "vcs")
    os.makedirs(os.path.join(B, "rtl"))
    shutil.copy(os.path.join(CM, "reg_wrap.sv"), B)
    leaf = "module leaf (input logic clk, din, output logic q);\n" \
           " always_ff @(posedge clk) q <= din;\nendmodule\n"
    ALL = ("PCWM", "CAWM", "WMIA", "IPDW", "IWU", "TFIPC")
    # (名称, 代码, 必须出现, 不得出现): 每个 32 位宽端口连到 1 位端口 —— 即 edc_top 那次的错误形态
    cases = [
        ("端口位宽不匹配 (SoC 综合报错的那一类)",
         "module top (input logic clk, output logic [1:0] y);\n logic [3:0] w;\n"
         " leaf u_leaf (.clk(clk), .din(w), .q(y));\nendmodule\n", ["PCWM"], ["IWU", "TFIPC", "IPDW", "WMIA"]),
        ("连续赋值位宽不匹配",
         "module top (input logic [3:0] i, output logic [1:0] y);\n logic [1:0] t;\n"
         " assign t = i;\n assign y = t;\nendmodule\n", ["CAWM"], ["PCWM", "IWU", "TFIPC", "IPDW", "WMIA"]),
        ("端口重复声明",
         "module top (output logic [3:0] p);\n logic [3:0] p;\n assign p = '0;\nendmodule\n",
         ["IPDW"], ["PCWM", "CAWM", "IWU", "TFIPC", "WMIA"]),
        ("隐式线 + 实例输入未连",
         "module top (input logic clk, output logic y);\n logic lq;\n"
         " leaf u_leaf (.clk(clk), .q(lq));\n assign y2 = ~y;\n assign y = lq;\nendmodule\n",
         ["IWU", "TFIPC"], ["PCWM", "CAWM", "IPDW", "WMIA"]),
        ("过程赋值位宽不匹配",
         "module top (input logic [3:0] i, output logic [7:0] o);\n logic [7:0] big;\n"
         " always_comb begin\n  big = i;\n  o = big;\n end\nendmodule\n",
         ["WMIA"], ["PCWM", "CAWM", "IWU", "TFIPC", "IPDW"]),
    ]
    LG = os.path.join(HERE, "lint_gate.py")

    def vcs_compile(tag, f, top):
        shutil.rmtree(os.path.join(B, "csrc_" + tag), ignore_errors=True)
        log = "c_%s.log" % tag
        run([VCS, "-full64", "-sverilog", "+v2k", "-timescale=1ns/1ps"] + LINTFLAGS +
            [f, "-top", top, "-o", "simv_" + tag, "-Mdir=csrc_" + tag, "-l", log], cwd=B)
        rc, out = run([PY, LG, log], cwd=B)
        got = set(re.sub(r"-[A-Z]$", "", g) for g in re.findall(r"^\s+(?:Lint|Warning|Error)\s+(\S+)", out, re.M))
        return rc, out, got

    for n, (name, body, want, forbid) in enumerate(cases):
        f = w("vcs/rtl/top.sv", leaf + body)
        rc, out, got = vcs_compile("bad%d" % n, f, "top")
        # 只看真正编译出来的标签: VCS 没报某个 want 标签同样是 BAD (说明用例或 +lint 开关失效)
        verdict("lint_gate 拦下  : " + name,
                rc == 1 and set(want) <= got and not (set(forbid) & got), out)
    good = w("vcs/rtl/good.sv", "module good (input logic clk, input logic [3:0] i, output logic [3:0] q);\n"
             " always_ff @(posedge clk) q <= i;\nendmodule\n")
    rc, out, got = vcs_compile("good", good, "good")
    verdict("lint_gate 放行  : 合法 RTL", rc == 0 and not got, out)
    # 不带 +lint 开关时 VCS 只报默认子集 —— 所以接线里那串开关不能丢 (这里只记录, 不判定)
    shutil.rmtree(os.path.join(B, "csrc_nolint"), ignore_errors=True)
    run([VCS, "-full64", "-sverilog", "+v2k", "-timescale=1ns/1ps", w("vcs/rtl/nol.sv", leaf + cases[0][1]),
         "-top", "top", "-o", "simv_nl", "-Mdir=csrc_nolint", "-l", "c_nolint.log"], cwd=B)
    with open(os.path.join(B, "c_nolint.log")) as f:
        nolint = sorted(set(re.findall(r"(?:Lint|Warning|Error)-\[([A-Z]+(?:-[A-Z])?)\]", f.read())))
    print("     (参考) 同一段端口位宽不匹配的代码, 不带 +lint 开关时 VCS 报的标签: %s"
          % (",".join(nolint) or "无"))
    # 同样的坏代码放在 TB 文件里 -> 不拦 (TB 不在门禁范围)
    tb = w("vcs/sim/tb_bad.sv", leaf + cases[0][1])
    shutil.rmtree(os.path.join(B, "csrc_tb"), ignore_errors=True)
    run([VCS, "-full64", "-sverilog", "+v2k", "-timescale=1ns/1ps"] + LINTFLAGS +
        [tb, "-top", "top", "-o", "simv_tb", "-Mdir=csrc_tb", "-l", "c_tb.log"], cwd=B)
    rc, out = run([PY, LG, "c_tb.log"], cwd=B)
    verdict("lint_gate 放行  : 同样写法在 sim/tb_*.sv (TB 不拦)", rc == 0, out)
    # 坏文件藏在不在 sim/ 下、也不叫 tb_ 的路径 -> 按 RTL 拦 (保守判定)
    rc, out = run([PY, LG, "c_bad0.log"], cwd=B)
    verdict("lint_gate 拦下  : 坏代码在无目录前缀的相对路径 (保守按 RTL)", rc == 1, out)

# ===========================================================================
print("== C. Verilator 能力边界 + syn_check ==")
sys.path.insert(0, HERE)
import syn_check  # noqa: E402

VL = syn_check.find_verilator()
if VL is None:
    skipped.append("C. Verilator (没有找到 verilator; 见 README 安装一节)")
else:
    os.environ.update(syn_check.verilator_env(VL))   # 登录 shell 里没有 VERILATOR_ROOT 时由 syn_check 推导
    B = os.path.join(W, "vl")
    os.makedirs(os.path.join(B, "rtl"))
    port_bad = w("vl/rtl/top.sv",
                 "module leaf #(parameter W = 1)(input logic [W-1:0] i, output logic [W-1:0] o);\n"
                 " assign o = i;\nendmodule\n"
                 "module top (input logic [3:0] i, output logic [1:0] y);\n"
                 " leaf u_leaf (.i(i), .o(y));\nendmodule\n")
    rc, out = run([VL, "--lint-only", "-Wall", "-Wno-fatal", "--top-module", "top", port_bad])
    msgs = [m for _, _, _, _, m in syn_check.findings(out)]
    verdict("verilator 报端口位宽 (消息含 port connection)",
            any("port connection" in m for m in msgs), out)
    dup = w("vl/rtl/dup.sv", "module dup (output logic [3:0] p);\n logic [3:0] p;\n assign p = '0;\nendmodule\n")
    rc, out = run([VL, "--lint-only", "-Wall", "-Wno-fatal", "--top-module", "dup", dup])
    verdict("verilator 报重复声明", rc != 0 and "Duplicate" in out, out)
    latch = w("vl/rtl/latch.sv", "module latch (input logic c, input logic [1:0] s,\n"
              " output logic [3:0] q);\n logic [3:0] d;\n always_comb begin\n"
              "  if (s[0]) d = 4'h3;\n  else if (s[1]) d = 4'hC;\n end\n"
              " always_ff @(posedge c) q <= d;\nendmodule\n")
    rc, out = run([VL, "--lint-only", "-Wall", "-Wno-fatal", "--top-module", "latch", latch])
    verdict("verilator 报推演锁存 (LATCH)", any(t == "LATCH" for _, t, _, _, _ in syn_check.findings(out)), out)
    # 非常量 $clog2: Verilator 不报 —— 这正是 syn_lint 存在的理由 (README 里写明了)
    rc, out = run([VL, "--lint-only", "-Wall", "-Wno-fatal", "--top-module", "c2",
                   w("vl/rtl/c2.sv", "module c2 (input logic [3:0] s, output logic [8:0] q);\n"
                     " assign q = 9'($clog2(s));\nendmodule\n")])
    verdict("verilator 对 $clog2(变量) 不报 —— 已知局限, 由 syn_lint SYN01 兜底 (A 段已验)",
            rc == 0 and not list(syn_check.findings(out)), out)
    for mode in ("--mode=sim", "--mode=asic"):
        rc, out = run([PY, os.path.join(HERE, "syn_check.py"), mode])
        verdict("syn_check %s 全部设计 PASS" % mode, rc == 0, out)

# ===========================================================================
print("== D. syn_lint 对全部真实设计 ==")
rc, out = run([PY, SYNL])
print("\n".join("   " + l for l in out.splitlines() if l.startswith(("WARN", "== syn_lint: ", "ERROR"))))
verdict("syn_lint 全部真实设计 PASS", rc == 0, out)

# ===========================================================================
print("== E. 各仓 run_vcs.sh 的 run_gate 接线 ==")
keys = set(r[0] for r in read_tsv(os.path.join(HERE, "designs.tsv")))
for rel in SCRIPTS:
    path = os.path.join(FUSA, rel, "sim", "run_vcs.sh")
    try:
        with open(path) as f:
            s = f.read()
    except (IOError, OSError) as e:
        verdict("%s: 读得到 run_vcs.sh" % rel, False, str(e))
        continue
    m = re.search(r"^run_gate \(\) \{\n(?:.*\n)*?\}\n", s, re.M)
    body = m.group(0) if m else ""
    inner = body.count('bash "$LINT/gate.sh" "$@"')
    calls = [k for k in re.findall(r"^\s*run_gate (\S+) ", s, re.M) if k != "()"]   # 定义行不算调用
    verdict("%s: helper 定义不递归 + 调用点关键字在 designs.tsv 里" % rel,
            inner == 1 and "run_gate" not in body.replace("run_gate () {", "") and bool(calls)
            and all(k in keys for k in calls) and "+lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L" in s,
            "inner=%d calls=%s" % (inner, calls))
    if inner != 1:
        continue
    hs = w("h.sh", 'set -u\nLINT="%s"\n%s\nFUSA_DIR="%s"\n' % (HERE, body, FUSA))

    def gate_call(name, pre=""):
        f = w("h_%s.sh" % name, open(hs).read() + pre + 'run_gate selftest /nonexistent/x.log\necho "rc=$?"\n')
        rc, out = run(["bash", f], timeout=120)
        last = [l for l in out.splitlines() if l.startswith("rc=")]
        return (int(last[-1][3:]) if last else -1), out

    rc, out = gate_call("ok")
    verdict("%s: 门禁正常生效 (坏日志 -> 非 0)" % rel, rc != 0 and "cannot read" in out, out)
    f = w("h_missing.sh", 'set -eu\nLINT="/nonexistent/tools/lint"\n%s\nrun_gate selftest /x.log\necho "rc=$?"\n' % body)
    _, out = run(["bash", f], timeout=60)
    verdict("%s: 缺 tools/ 时明确报错停下 (不是悄悄退出)" % rel,
            "ERROR: tools/lint/gate.sh" in out and "rc=" not in out, out)
    f = w("h_off.sh", 'set -eu\nLINT="/nonexistent/tools/lint"\n%s\nFUSA_LINT=0 run_gate selftest /x.log\necho "rc=$?"\n' % body)
    rc, out = run(["bash", f], timeout=60)
    verdict("%s: FUSA_LINT=0 明确跳过" % rel, "rc=0" in out, out)

shutil.rmtree(W, ignore_errors=True)
for s_ in skipped:
    print("SKIP " + s_)
print("== selftest: %s (ok=%d bad=%d skip=%d) ==" % ("PASS" if n_bad == 0 else "FAIL", n_ok, n_bad, len(skipped)))
sys.exit(0 if n_bad == 0 else 1)

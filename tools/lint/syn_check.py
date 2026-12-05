#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
syn_check.py — Verilator 综合视角 lint 门禁 (tools/lint, 2026-12-04)

用 Verilator (--lint-only -Wall) 对每个交付设计做 elaboration 级检查: 它本身
就是一个把 RTL 综合成 C++ 的工具, 对不可综合/会综合出意外结构的写法比
仿真器严格得多 —— 端口位宽不匹配 / 赋值截断 / 组合块推演出锁存 / 复位网络
混用 / 重复声明 / 隐式线 / 未连引脚 等, 都是 SoC 综合流程会报的类别。

用法:
  syn_check.py [key ...]        指定设计 (见 designs.tsv); 不带参数 = 全部
  syn_check.py --mode asic      工艺分支模式 (公共单元的 ASIC 分支例化工艺
                                 单元, 用 stubs/tech_cells_lint.sv 顶替)
  环境变量:
    FUSA_DIR      fusa 根目录 (默认: 本脚本上两级的目录)
    VERILATOR_BIN verilator 可执行文件 (默认: PATH 上的 verilator, 其次
                  ~/tools/verilator-src/bin/verilator)
    VERILATOR_ROOT 没设时由可执行文件位置推导 (<root>/bin/verilator -> <root>), 不必手工 export
    FUSA_SYN_CHECK=0  跳过 (打印 SKIP 并返回 0; 并行回归里避免重复跑)
    FUSA_LINT_STRICT=1 没装 verilator 时返回非 0 (默认只 SKIP)

退出码: 0 = 通过 / SKIP; 1 = 有未豁免的发现; 2 = 工具或脚本自身错误。

检查什么 (默认模式 = 仿真分支 +define+DG_SIM +define+HW_VP, 与 run_vcs.sh
编译的代码相同):
  * 所有 %Error —— 直接失败
  * -Wall 的全部告警, 除下面两类
  * 位置落在 `// synopsys translate_off ... translate_on` 区域内的发现 ——
    自动豁免并列出 (那是仿真专用代码, 综合流程会先剔掉)
  * waivers.tsv 里按 (设计, 标签, 文件, 消息片段) 登记的条目
  以下标签只统计不拦 (合法且普遍, 报出来供参考):
    WIDTHEXPAND (零/符号扩展)     UNUSEDSIGNAL / UNUSEDPARAM (未用位/参数)
    PINCONNECTEMPTY (显式空连接)  DECLFILENAME TIMESCALEMOD VARHIDDEN
      等纯风格标签
  注意: "端口位宽不匹配" 在 Verilator 里也归 WIDTHEXPAND/WIDTHTRUNC, 但消息含
  "port connection" / "pin connection" —— 这类一律拦截, 不在只统计之列。

局限 (必须知道): Verilator 不检查"非常量参数的数学系统函数" (如
$clog2(pos)), 那由 syn_lint.py 的规则检查负责; 它也不做工艺映射/时序/物理
实现检查 —— 真正的签核仍是 SoC 综合流程。
"""
from __future__ import print_function

import collections
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
FUSA = os.environ.get("FUSA_DIR") or os.path.dirname(os.path.dirname(HERE))
STUB = os.path.join(HERE, "stubs")
SIM_DEFS = ["+define+DG_SIM", "+define+HW_VP"]

REPORT_ONLY = {  # 合法且普遍: 只统计
    "WIDTHEXPAND", "UNUSEDSIGNAL", "UNUSEDPARAM", "PINCONNECTEMPTY",
    "DECLFILENAME", "TIMESCALEMOD", "VARHIDDEN", "EOFNEWLINE", "GENUNNAMED",
    "IMPORTSTAR", "UNUSEDBLOCK",
}


def load_tsv(path, ncols):
    rows = []
    with open(path) as f:
        for n, ln in enumerate(f, 1):
            ln = ln.split("#", 1)[0].strip()
            if not ln:
                continue
            cols = [c.strip() for c in ln.split("\t")]
            if len(cols) != ncols:
                sys.stderr.write("%s:%d: expected %d tab-separated columns\n" % (path, n, ncols))
                sys.exit(2)
            if cols[0] in ("key", "design"):
                continue  # 标题行
            rows.append(cols)
    return rows


def read_filelist(path, out, seen):
    real = os.path.realpath(path)
    if real in seen:
        return
    seen.add(real)
    with open(path) as f:
        for ln in f:
            ln = ln.split("//", 1)[0].strip()
            if not ln:
                continue
            ln = ln.replace("${FUSA_DIR}", FUSA)
            if ln.startswith("-f"):
                read_filelist(ln.split(None, 1)[1], out, seen)
            else:
                out.append(ln)


def files_for(repo):
    """RTL 文件清单 (递归展开 rtl/filelist.f); 行为宏模型换成同端口空壳。"""
    fl = []
    read_filelist(os.path.join(FUSA, repo, "rtl", "filelist.f"), fl, set())
    res = []
    for p in fl:
        b = os.path.basename(p)
        if "macro" in b and os.path.exists(os.path.join(STUB, b)):
            res.append(os.path.join(STUB, b))
        else:
            res.append(p)
    return res


_offcache = {}


def off_ranges(path):
    """translate_off/on 行区间 (仿真专用代码)。"""
    if path in _offcache:
        return _offcache[path]
    ranges, start = [], None
    try:
        with open(path) as f:
            for n, ln in enumerate(f, 1):
                if re.search(r"(synopsys|verilator|pragma|cadence)\s+translate_off", ln):
                    start = n
                elif re.search(r"(synopsys|verilator|pragma|cadence)\s+translate_on", ln):
                    if start is not None:
                        ranges.append((start, n))
                    start = None
    except IOError:
        pass
    if start is not None:
        ranges.append((start, 1 << 30))
    _offcache[path] = ranges
    return ranges


def in_off(path, line):
    return any(a <= line <= b for a, b in off_ranges(path))


def find_verilator():
    v = os.environ.get("VERILATOR_BIN")
    cands = [v] if v else []
    cands += ["verilator", os.path.expanduser("~/tools/verilator-src/bin/verilator")]
    for c in cands:
        if not c:
            continue
        try:
            rc = subprocess.call([c, "--version"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        except (OSError, ValueError):
            continue
        if rc == 0:
            return c
    return None


def verilator_env(vl):
    """Verilator 靠 VERILATOR_ROOT 找自带的 include/ (verilated.h 等), 登录 shell 里通常
    没设 —— 从可执行文件位置推导 (源码树内构建: <root>/bin/verilator); 推不出来原样返回。"""
    env = dict(os.environ)
    if not env.get("VERILATOR_ROOT"):
        root = os.path.dirname(os.path.dirname(os.path.realpath(vl)))
        if os.path.isfile(os.path.join(root, "include", "verilated.h")):
            env["VERILATOR_ROOT"] = root
    return env


def run(vl, top, defs, files):
    args = [vl, "--lint-only", "-Wall", "-Wno-fatal", "--top-module", top] + defs + files
    p = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         cwd=os.environ.get("FUSA_TMPDIR") or "/tmp", env=verilator_env(vl))
    # 先 communicate() 再取 returncode (元组从左到右求值, 反序会拿到 None)
    out = p.communicate()[0].decode("utf-8", "replace")
    return p.returncode, out


def findings(out):
    """yield (kind, tag, path, line, message)"""
    for ln in out.splitlines():
        # Verilator 诊断格式: %Warning-TAG: <file>:<line>:<col>: <message>
        m = re.match(r"%(Warning|Error)(?:-([A-Z_0-9]+))?: (\S+):(\d+):(\d+): (.*)", ln)
        if m:
            yield m.group(1), m.group(2) or "ERROR", m.group(3), int(m.group(4)), m.group(6)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = [a for a in sys.argv[1:] if a.startswith("--")]
    mode = "sim"
    for o in opts:
        if o == "--mode=sim":
            mode = "sim"
        elif o == "--mode=asic":
            mode = "asic"
        elif o == "--list":
            for r in load_tsv(os.path.join(HERE, "designs.tsv"), 3):
                print("%-14s %-18s %s" % (r[0], r[1], " ".join(r[2].split("|"))))
            return 0
        else:
            sys.stderr.write("unknown option %s (use --mode=sim | --mode=asic | --list)\n" % o)
            return 2

    if os.environ.get("FUSA_SYN_CHECK") == "0":
        print("SKIP syn_check (FUSA_SYN_CHECK=0)")
        return 0

    vl = find_verilator()
    if vl is None:
        print("SKIP syn_check: verilator not found (set VERILATOR_BIN; see tools/lint/README.md)")
        return 1 if os.environ.get("FUSA_LINT_STRICT") == "1" else 0

    designs = load_tsv(os.path.join(HERE, "designs.tsv"), 3)
    waivers = load_tsv(os.path.join(HERE, "waivers.tsv"), 5)
    if args:
        want = set(args)
        missing = want - set(r[0] for r in designs)
        if missing:
            sys.stderr.write("unknown design key(s): %s\n" % " ".join(sorted(missing)))
            return 2
    else:
        want = set(r[0] for r in designs)

    if mode == "sim":
        variants = [("sim", SIM_DEFS, [])]
    else:
        tech = os.path.join(STUB, "tech_cells_lint.sv")
        variants = [("asic/6P25T", ["+define+SAMSUNG_4LPP_6P25T"], [tech]),
                    ("asic/7P94T", ["+define+SAMSUNG_4LPP_7P94T"], [tech])]

    total_fail = 0
    waiver_hits = [0] * len(waivers)  # 每条豁免命中次数 (长期为 0 的应当删除)
    print("== syn_check (Verilator, mode=%s, verilator=%s) ==" % (mode, vl))
    for key, repo, tops in designs:
        if key not in want:
            continue
        try:
            files = files_for(repo)
        except (IOError, OSError) as e:
            print("ERROR %s: cannot read filelist: %s" % (key, e))
            total_fail += 1
            continue
        for vname, defs, extra in variants:
            for top in tops.split("|"):
                rc, out = None, ""
                try:
                    rc, out = run(vl, top, defs, files + extra)
                except (OSError, ValueError) as e:
                    out = "%%Error: cannot run verilator: %s" % e
                fail, waived_off, waived_tab, info = [], [], [], collections.Counter()
                for kind, tag, path, line, msg in findings(out):
                    port = ("port connection" in msg) or ("pin connection" in msg)
                    if in_off(path, line):
                        waived_off.append((tag, path, line, msg))
                        continue
                    hit = None
                    for wi, (wkey, wtag, wfile, wmsg, wwhy) in enumerate(waivers):
                        if ((wkey == "*" or wkey == key or wkey == repo) and wtag == tag
                                and re.search(wfile, path) and re.search(wmsg, msg)):
                            hit = wwhy
                            waiver_hits[wi] += 1
                            break
                    if hit:
                        waived_tab.append((tag, path, line, msg, hit))
                        continue
                    if kind == "Warning" and tag in REPORT_ONLY and not port:
                        info[tag] += 1
                        continue
                    fail.append((kind, tag, path, line, msg))
                status = "PASS" if not fail else "FAIL"
                if rc is None:
                    status = "FAIL(tool)"
                elif rc != 0 and not fail:
                    status = "FAIL(tool rc=%d)" % rc
                print("%-8s %-14s %-24s %-10s fail=%d waived=%d+%d info=%s"
                      % (status, key, top, vname, len(fail), len(waived_off),
                         len(waived_tab), dict(info) if info else "-"))
                for kind, tag, path, line, msg in fail:
                    print("   %-7s %-18s %s:%d: %s" % (kind, tag, path.replace(FUSA + "/", ""), line, msg))
                if rc != 0 and not fail:
                    for ln in [l for l in out.splitlines() if l.startswith("%Error")][:6]:
                        print("   " + ln)
                for tag, path, line, msg in waived_off:
                    print("   waived(translate_off) %-14s %s:%d" % (tag, path.replace(FUSA + "/", ""), line))
                for tag, path, line, msg, why in waived_tab:
                    print("   waived(table) %-14s %s:%d  [%s]" % (tag, path.replace(FUSA + "/", ""), line, why))
                total_fail += len(fail) + (1 if (rc != 0 and not fail) else 0)
    for wi, n in enumerate(waiver_hits):
        if n == 0:
            print("NOTE waiver never matched (consider removing): %s" % "\t".join(waivers[wi])[:160])
    print("== syn_check: %s ==" % ("PASS" if total_fail == 0 else "FAIL (%d finding(s))" % total_fail))
    return 0 if total_fail == 0 else 1


if __name__ == "__main__":
    sys.exit(main())

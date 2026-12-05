#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
lint_gate.py — VCS 编译日志门禁 (tools/lint, 2026-12-04)

VCS 在编译期就能发现端口位宽不匹配 / 重复声明 / 隐式线 / 未连引脚 这类
"仿真照跑、综合报错" 的问题, 但它只写成编译告警 —— 而各仓 run_vcs.sh 过去
只检查仿真日志, 编译日志没人看 (2026-12-04 SoC 物理综合因此报出 edc_top 的
端口位宽不匹配, 其实 VCS 一直在报 Warning-[PCWM-W])。本脚本把编译日志里的
这些诊断升级为回归失败。

用法:
  lint_gate.py <compile.log> [compile.log ...]
  前提: vcs 编译命令带 +lint=PCWM,TFIPC,IWU,CAWM-L,WMIA-L (否则 VCS 只报
  默认子集; 见 tools/lint/README.md)

拦截的标签 (只对 RTL 文件生效; sim/ 下的 TB 不拦 —— TB 的同类写法是常规用法):
  PCWM    端口连接位宽不匹配          ← SoC 综合按错误报出的那一类
  CAWM    连续赋值位宽不匹配
  WMIA    过程赋值位宽不匹配
  IPDW    标识符重复声明 (ANSI 端口 + 体内再声明; LRM 不允许)
  IWU     隐式线 (未声明就使用)
  TFIPC   实例端口未全部连接 (没列出来的输入会悬空)
另外: 日志里出现任何 Error-[...] 也判失败。
不拦 (信息级): UI 未用输入、ULCO 比较位宽不等、NS 空语句、SVA 相关、
  ENUMASSIGN、IPC、PORTFRC —— 以及 TB 文件里的一切。

退出码: 0 = 通过; 1 = 有拦截项; 2 = 日志文件读不到。
"""
from __future__ import print_function

import os
import re
import sys

GATE_TAGS = ("PCWM", "CAWM", "WMIA", "IPDW", "IWU", "TFIPC")


def base_tag(tag):
    return re.sub(r"-[A-Z]$", "", tag)


def is_rtl(path):
    """保守判定: 只有"明确是 TB"的路径才放行 —— sim/ 目录下的文件, 或 tb_ 前缀的
    文件名; 其它一律按 RTL 处理。宁可误拦, 不可漏拦 (2026-12-04 的教训: 端口
    位宽不匹配在编译日志里躺了一个月, 没人看)。"""
    p = path.replace("\\", "/")
    if "/sim/" in p or re.search(r"(^|/)tb_[^/]*\.(sv|svh|v|vh)$", p):
        return False
    return True


def scan(log):
    try:
        with open(log, "rb") as f:
            lines = f.read().decode("utf-8", "replace").splitlines()
    except (IOError, OSError) as e:
        sys.stderr.write("lint_gate: cannot read %s: %s\n" % (log, e))
        return None
    hits, other = [], {}
    n = 0
    while n < len(lines):
        # 标签可带 -L / -W 后缀 (Lint-[CAWM-L], Warning-[PCWM-W]) —— 字符集必须含 '-'
        m = re.match(r"^(Lint|Warning|Error)-\[([A-Za-z0-9_-]+)\]\s*(.*)", lines[n])
        if not m:
            n += 1
            continue
        kind, tag, head = m.group(1), m.group(2), m.group(3).strip()
        # 位置行紧随其后: "<path>, <line>"
        path, line = "", 0
        for k in range(n + 1, min(n + 4, len(lines))):
            ml = re.match(r"^(\S+\.(?:sv|svh|v|vh)),\s*(\d+)", lines[k])
            if ml:
                path, line = ml.group(1), int(ml.group(2))
                break
        if path:
            path = os.path.relpath(path, os.environ.get("FUSA_DIR") or os.getcwd())
        bt = base_tag(tag)
        if kind == "Error":
            hits.append(("Error", tag, path, line, head))
        elif bt in GATE_TAGS and (not path or is_rtl(path)):
            hits.append((kind, tag, path, line, head))
        else:
            other[bt] = other.get(bt, 0) + 1
        n += 1
    return hits, other


def main():
    logs = sys.argv[1:]
    if not logs:
        sys.stderr.write(__doc__)
        return 2
    total = 0
    for log in logs:
        r = scan(log)
        if r is None:
            return 2
        hits, other = r
        status = "PASS" if not hits else "FAIL"
        print("== lint_gate [%s] %s: %d finding(s) (unlisted: %s) =="
              % (status, log, len(hits), ", ".join("%s=%d" % kv for kv in sorted(other.items())) or "-"))
        for kind, tag, path, line, head in hits:
            print("   %-7s %-9s %s:%d: %s" % (kind, tag, path, line, head))
        total += len(hits)
    print("== lint_gate: %s ==" % ("PASS" if total == 0 else "FAIL (%d)" % total))
    return 0 if total == 0 else 1


if __name__ == "__main__":
    sys.exit(main())

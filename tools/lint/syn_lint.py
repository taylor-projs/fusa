#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
syn_lint.py — 规则型可综合性检查 (tools/lint, 2026-12-04; 不依赖任何 EDA 工具)

针对"仿真器接受、综合器拒绝"的写法做文本级规则检查。动机: 12.axi2sram_ctrl
的 inj_mask 用了 `$clog2(pos)` (pos 是运行期变量) —— VCS 正常编译仿真, 直到
SoC 物理综合才报 "non constant math functions is not supported for synthesis";
这类问题 Verilator 的 --lint-only 也不报 (5.032 实测), 只能靠规则。

用法:
  syn_lint.py [key ...]          designs.tsv 里的设计关键字; 不带参数 = 全部
  syn_lint.py --files a.sv ...   直接给文件 (全部按可综合 RTL 检查)
  syn_lint.py --list             列出设计
环境变量: FUSA_DIR (默认: 本脚本上两级的目录)

检查范围: designs.tsv 对应仓的 rtl/filelist.f (递归含公共单元), 不含 sim/ 下的
TB; 名字含 "macro" 且 stubs/ 下有同名空壳的行为模型不计 (ASIC 流程会换成真宏)。
translate_off/on 区域内的代码不计 (综合流程先剔除)。注释与字符串内容不计。

退出码: 0 = 无 ERROR; 1 = 有 ERROR; 2 = 脚本/输入错误。WARN 级只列出、不影响
退出码 (但应当逐条确认)。

规则 (ERROR = 会综合失败, 或综合出与仿真不同的结构):
  SYN01 非常量实参的数学系统函数   $clog2/$countones/$onehot/$pow/$ln/$sqrt/...
                                   —— 参数/localparam 声明里, 或实参全是参数与
                                      常量的合法用法放行
  SYN02 时序与不可综合控制         #延时 / wait / forever / fork / force /
                                   release / assign ... force
  SYN03 实数、时间类型及相关函数   real / shortreal / realtime / time 类型;
                                   $time/$random/$urandom/$isunknown
  SYN04 initial 块                (ASIC 不可综合; 上电值请走复位)
  SYN05 全等比较                  === / !== (四态语义, 二态综合不支持)
  SYN06 translate_off/on 不配对
  SYN07 端口重复声明              ANSI 端口表里已声明的名字在模块体内又声明一次
规则 (WARN = 通常可综合, 列出供人工确认):
  SYN10 系统任务                  $display/$error/$fatal/... 出现在可综合代码里
  SYN11 x/z 字面量 / inout 端口
  SYN12 变量除数                  / 或 % 的除数是标识符 (综合出除法器, 面积/时序风险)

局限: 文本级启发式, 不能替代真正的综合器; 它的职责是把"已经踩过的坑"变成
不会再犯的门禁。遇到新的综合报错类别, 在这里加一条规则。
"""
from __future__ import print_function

import os
import re
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
FUSA = os.environ.get("FUSA_DIR") or os.path.dirname(os.path.dirname(HERE))
STUB = os.path.join(HERE, "stubs")

MATH_FN = ("clog2", "countones", "onehot", "onehot0", "pow", "ln", "log10", "exp",
           "sqrt", "floor", "ceil", "sin", "cos", "tan", "atan", "hypot", "asinh",
           "acosh", "atanh")
SYS_TASK = ("display", "write", "monitor", "strobe", "finish", "stop", "error",
            "fatal", "warning", "info", "readmemh", "readmemb", "readmem", "dumpvars",
            "dumpfile", "dumpoff", "dumpon", "dumpall", "fdisplay", "fwrite", "sformat",
            "sprintf", "swrite", "cast_dynamic")
VENDOR = r"(?:synopsys|verilator|pragma|cadence|synopsys_prop|compiler)"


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


def load_designs():
    rows = []
    with open(os.path.join(HERE, "designs.tsv")) as f:
        for ln in f:
            ln = ln.split("#", 1)[0].strip()
            if not ln:
                continue
            cols = [c.strip() for c in ln.split("\t")]
            if len(cols) == 3 and cols[0] not in ("key", "design"):
                rows.append((cols[0], cols[1], cols[2]))
    return rows


def files_for(repo):
    fl = []
    read_filelist(os.path.join(FUSA, repo, "rtl", "filelist.f"), fl, set())
    return [p for p in fl
            if not ("macro" in os.path.basename(p)
                    and os.path.exists(os.path.join(STUB, os.path.basename(p))))]


# ---------------------------------------------------------------------------
# 源码预处理: 生成与原文等长的掩码文本 —— 注释/字符串/translate_off 区域的内容
# 换成空格 (换行保留), 这样掩码上的任意偏移都能直接换算回原文行号。
# ---------------------------------------------------------------------------
def mask(text):
    out = []
    errs = []
    n, i, line = len(text), 0, 1
    state = "code"          # code | str | off
    off_start = None
    while i < n:
        c = text[i]
        if state == "code":
            if c == "/" and text[i:i + 2] == "//":
                j = text.find("\n", i)
                j = n if j < 0 else j
                com = text[i:j]
                if re.search(r"translate_(off|on)", com) and re.match(r"\s*//\s*" + VENDOR, com):
                    if "translate_off" in com:
                        state, off_start = "off", line
                    else:
                        errs.append((line, "SYN06", "translate_on without matching translate_off"))
                out.append(" " * (j - i))
                i = j
            elif c == "/" and text[i:i + 2] == "/*":
                j = text.find("*/", i + 2)
                j = n if j < 0 else j + 2
                seg = text[i:j]
                out.append(re.sub(r"[^\n]", " ", seg))
                line += seg.count("\n")
                i = j
            elif c == '"':
                state = "str"
                out.append(" ")
                i += 1
            else:
                out.append(c)
                line += (c == "\n")
                i += 1
        elif state == "str":
            if c == "\\" and i + 1 < n:
                out.append("  ")
                line += (text[i + 1] == "\n")
                i += 2
            elif c == '"':
                state = "code"
                out.append(" ")
                i += 1
            else:
                out.append(c if c == "\n" else " ")
                line += (c == "\n")
                i += 1
        else:  # translate_off 区域
            if c == "/" and text[i:i + 2] == "//":
                j = text.find("\n", i)
                j = n if j < 0 else j
                if re.search(r"translate_on", text[i:j]):
                    state = "code"
                out.append(" " * (j - i))
                i = j
            else:
                out.append(c if c == "\n" else " ")
                line += (c == "\n")
                i += 1
    if state == "off":
        errs.append((off_start, "SYN06", "translate_off without matching translate_on"))
    return "".join(out), errs


def match_paren(m, open_pos):
    """m[open_pos] == '('; 返回配对的 ')' 下标 (找不到返回 -1)"""
    depth = 0
    for j in range(open_pos, len(m)):
        if m[j] == "(":
            depth += 1
        elif m[j] == ")":
            depth -= 1
            if depth == 0:
                return j
    return -1


def names_in_decl_list(txt):
    """参数声明列表 'integer A = 1, logic [3:0] B = ..., C = 3' -> [A, B, C]"""
    names = []
    depth, item_start = 0, 0
    items = []
    for k, ch in enumerate(txt):
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == "," and depth == 0:
            items.append(txt[item_start:k])
            item_start = k + 1
    items.append(txt[item_start:])
    for it in items:
        mi = re.search(r"([A-Za-z_]\w*)\s*(?:\[[^\]]*\]\s*)?=", it)
        if mi:
            names.append(mi.group(1))
    return names


def top_level_split(txt):
    """按顶层逗号拆项 (括号/方括号内的逗号不算)"""
    items, depth, start = [], 0, 0
    for k, ch in enumerate(txt):
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == "," and depth == 0:
            items.append(txt[start:k])
            start = k + 1
    items.append(txt[start:])
    return items


def ansi_port_names(ptxt):
    """ANSI 端口表文本 -> 端口名集合。按顶层逗号拆项; 方向关键字开启新端口,
    其后的项沿用该方向 (input a, b); 跳过类型关键字与 [位宽]。"""
    names = set()
    cur = None
    kw = ("input", "output", "inout", "logic", "wire", "reg", "bit", "signed",
          "unsigned", "var", "const")
    for it in top_level_split(ptxt):
        dirs = re.findall(r"\b(input|output|inout)\b", it)
        if dirs:
            cur = dirs[-1]
        if cur is None:
            continue
        head = it.split("=", 1)[0]           # 去掉 "= 默认值"
        head = re.sub(r"\[[^\]]*\]", " ", head)   # 去掉位宽/解包维度
        for t in re.findall(r"[A-Za-z_]\w*", head):
            if t not in kw:
                names.add(t)
    return names


def check_file(path, res):
    try:
        with open(path, "rb") as f:
            text = f.read().decode("utf-8", "replace")
    except (IOError, OSError) as e:
        res["ERROR"].append((path, 0, "FILE", "cannot read: %s" % e))
        return
    m, errs = mask(text)
    rel = os.path.relpath(path, FUSA)
    lines = text.split("\n")
    ll = [0] * (len(m) + 1)      # 偏移 -> 行号 的查表 (避免反复 count)
    ln = 1
    for k, ch in enumerate(m):
        ll[k] = ln
        ln += (ch == "\n")

    def add(level, pos, rid, msg):
        res[level].append((rel, ll[pos], rid, msg))

    def code(pos):
        return lines[ll[pos] - 1].strip()[:90] if 0 < ll[pos] <= len(lines) else ""

    for ln0, rid, msg in errs:
        res["ERROR"].append((rel, ln0, rid, msg))

    # ---- 每个模块: 参数名 (SYN01/SYN12 的"常量"判定) + 端口名 (SYN07) ----
    params = set()
    for mm in re.finditer(r"\bmodule\s+([A-Za-z_]\w*)", m):
        k = mm.end()
        mh = re.match(r"\s*#\s*\(", m[k:])
        body_pos = k
        if mh:
            op = k + mh.end() - 1
            cl = match_paren(m, op)
            if cl < 0:
                continue
            ptxt = m[op + 1:cl]
            for mp in re.finditer(r"\bparameter\b", ptxt):
                decl = ptxt[mp.end():]
                # 到下一个顶层 parameter 关键字或结尾
                end = len(decl)
                depth = 0
                for q, ch in enumerate(decl):
                    if ch in "([":
                        depth += 1
                    elif ch in ")]":
                        depth -= 1
                    elif depth == 0 and re.match(r"\bparameter\b", decl[q:]):
                        end = q
                        break
                params.update(names_in_decl_list(decl[:end]))
            body_pos = cl + 1
        for mp in re.finditer(r"\blocalparam\b", m[body_pos:]):
            s = body_pos + mp.end()
            e = m.find(";", s)
            params.update(names_in_decl_list(m[s:(e if e > 0 else s)]))

        # ---- SYN07: ANSI 端口重复声明 ----
        mp = re.match(r"\s*\(", m[body_pos:])
        if mp:
            op = body_pos + mp.end() - 1
            cl = match_paren(m, op)
            if cl > 0:
                ptxt = m[op + 1:cl]
                if "parameter" not in ptxt and re.search(r"\b(input|output|inout)\b", ptxt) \
                        and not re.search(r"\b(input|output|inout)\b[^;]*;", ptxt):
                    ports = ansi_port_names(ptxt)
                    pend = m.find(";", cl)
                    em = re.search(r"\bendmodule\b", m[pend:])
                    end = pend + (em.start() if em else 0)
                    body = m[pend:end]
                    # 只看模块体最外层 (花括号深度 0) 的声明: typedef struct 的
                    # 成员可以与端口同名, 不是重复声明
                    depth, d0 = [], 0
                    for ch in body:
                        d0 += (ch == "{") - (ch == "}")
                        depth.append(d0)
                    for md in re.finditer(
                            r"^[ \t]*(?:logic|wire|reg|bit)\b[ \t]*(?:signed|unsigned)?[ \t]*"
                            r"(?:\[[^\]]*\][ \t]*)?([A-Za-z_]\w*)[ \t]*(?:\[[^\]]*\][ \t]*)?"
                            r"(?:=[^;]*)?;", body, re.M):
                        if depth[md.start()] != 0:
                            continue
                        if md.group(1) in ports:
                            add("ERROR", pend + md.start(), "SYN07",
                                "端口 '%s' 已在 ANSI 端口表声明, 模块体内又声明一次 "
                                "(LRM 不允许; VCS 仅告警, 严格综合工具报错)" % md.group(1))
        break  # 每个文件只处理第一个模块 (本仓的可综合文件均为单模块)

    # ---- SYN01: 非常量实参的数学系统函数 ----
    for fn in MATH_FN:
        for mt in re.finditer(r"\$" + fn + r"\s*\(", m):
            cl = match_paren(m, mt.end() - 1)
            arg = m[mt.end():cl if cl > 0 else mt.end()]
            st = m.rfind(";", 0, mt.start()) + 1
            decl = re.search(r"\b(parameter|localparam)\b", m[st:mt.start()]) is not None
            if decl:
                continue
            idents = set(re.findall(r"[A-Za-z_]\w*", arg))
            nonconst = sorted(i for i in idents if i not in params)
            if nonconst:
                add("ERROR", mt.start(), "SYN01",
                    "$%s(%s) 的实参含非参数标识符 %s —— 综合只接受常量实参的数学系统函数"
                    % (fn, " ".join(arg.split()), nonconst))

    # ---- SYN02: 时序与不可综合控制 ----
    for mt in re.finditer(r"#\s*(?:\(\s*(?![.\s]*parameter\s|\s*\.)|\d)", m):
        add("ERROR", mt.start(), "SYN02", "# 延时: " + code(mt.start()))
    for mt in re.finditer(r"\b(forever|wait)\b", m):
        add("ERROR", mt.start(), "SYN02", mt.group(1) + ": " + code(mt.start()))
    for mt in re.finditer(r"\bfork\b", m):
        add("ERROR", mt.start(), "SYN02", "fork: " + code(mt.start()))
    for mt in re.finditer(r"\bforce\s+(?:\w+\s*\.\s*)*\w+(?:\s*\[[^\]]*\])*\s*=(?!=)", m):
        add("ERROR", mt.start(), "SYN02", "force: " + code(mt.start()))
    for mt in re.finditer(r"\brelease\s+(?:\w+\s*\.\s*)*\w+", m):
        add("ERROR", mt.start(), "SYN02", "release: " + code(mt.start()))

    # ---- SYN03: 实数/时间类型及相关系统函数 ----
    for mt in re.finditer(r"\b(real|shortreal|realtime|time)\b", m):
        add("ERROR", mt.start(), "SYN03", "类型 " + mt.group(1) + ": " + code(mt.start()))
    for mt in re.finditer(r"\$(time|stime|realtime|random|urandom_range|urandom|isunknown)\b", m):
        add("ERROR", mt.start(), "SYN03", mt.group(0) + ": " + code(mt.start()))

    # ---- SYN04: initial 块 ----
    for mt in re.finditer(r"\binitial\b", m):
        add("ERROR", mt.start(), "SYN04", code(mt.start()))

    # ---- SYN05: 全等比较 ----
    for mt in re.finditer(r"===|!==", m):
        add("ERROR", mt.start(), "SYN05", code(mt.start()))

    # ---- SYN10 (WARN): 可综合代码里的系统任务 ----
    for mt in re.finditer(r"\$(" + "|".join(SYS_TASK) + r")\b", m):
        add("WARN", mt.start(), "SYN10", mt.group(0) + ": " + code(mt.start()))

    # ---- SYN11 (WARN): x/z 字面量与 inout ----
    for mt in re.finditer(r"'[sS]?[xXzZ]\b|\b\d*'[sS]?[bBoOdDhH][0-9a-fA-F_]*[xXzZ][0-9a-fA-F_xXzZ]*", m):
        add("WARN", mt.start(), "SYN11", "x/z 字面量 " + mt.group(0) + ": " + code(mt.start()))
    for mt in re.finditer(r"\binout\b", m):
        add("WARN", mt.start(), "SYN11", "inout 端口: " + code(mt.start()))

    # ---- SYN12 (WARN): 变量除数 ----
    for mt in re.finditer(r"(?<![/=\-+*%<>!&|^])\s([/%])[ \t]*([A-Za-z_]\w*)", m):
        if mt.group(2) in params:
            continue
        add("WARN", mt.start(), "SYN12", "除数 '%s' 不是常量 (综合出除法器): %s"
            % (mt.group(2), code(mt.start())))


def main():
    argv = sys.argv[1:]
    if argv and argv[0] == "--list":
        for key, repo, tops in load_designs():
            print("%-14s %-18s %s" % (key, repo, " ".join(tops.split("|"))))
        return 0
    if argv and argv[0] == "--files":
        files = argv[1:]
    else:
        designs = dict((k, r) for k, r, _ in load_designs())
        keys = argv or [k for k, _, _ in load_designs()]
        bad = [k for k in keys if k not in designs]
        if bad:
            sys.stderr.write("unknown design key(s): %s\n" % " ".join(bad))
            return 2
        files = []
        for k in keys:
            try:
                files += files_for(designs[k])
            except (IOError, OSError) as e:
                sys.stderr.write("%s: %s\n" % (k, e))
                return 2
        files = sorted(set(files))
    if not files:
        sys.stderr.write("no files to check\n")
        return 2

    res = {"ERROR": [], "WARN": []}
    for p in files:
        check_file(p, res)
    print("== syn_lint: %d file(s) ==" % len(files))
    n_err, n_warn = len(res["ERROR"]), len(res["WARN"])
    byid = {}
    for level in ("ERROR", "WARN"):
        for rel, ln, rid, msg in res[level]:
            print("%-5s %-6s %s:%d: %s" % (level, rid, rel, ln, msg))
            byid[rid] = byid.get(rid, 0) + 1
    print("== syn_lint: %s (ERROR=%d, WARN=%d; %s) =="
          % ("PASS" if n_err == 0 else "FAIL", n_err, n_warn,
             ", ".join("%s=%d" % kv for kv in sorted(byid.items())) or "clean"))
    return 0 if n_err == 0 else 1


if __name__ == "__main__":
    sys.exit(main())

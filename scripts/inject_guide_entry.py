#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""在面板 index.html 注入「使用手册」悬浮入口，并同步 PWA 预缓存清单（幂等可重跑）

  python3 scripts/inject_guide_entry.py            # 注入 / 更新入口
  python3 scripts/inject_guide_entry.py --remove   # 移除入口
  python3 scripts/inject_guide_entry.py --check    # 只检查当前状态

为什么必须同步 sw.js：面板 Service Worker 的 NavigationRoute 会把未知页面
劫持回首页，若 guide.html 不在预缓存清单，入口点了也白点。
"""

import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C

ENTRY_ID = "marvis-guide-entry"
GUIDE_FILE = "guide.html"
MARK_BEGIN = "<!-- %s:begin -->" % ENTRY_ID
MARK_END = "<!-- %s:end -->" % ENTRY_ID

ENTRY_HTML = """
%s
<a id="%s" href="./%s" target="_blank" rel="noopener"
   style="position:fixed;right:0;top:38%%;z-index:2147483000;display:flex;align-items:center;
          gap:6px;padding:10px 8px;background:#4c9aff;color:#fff;text-decoration:none;
          font:600 12px/1 -apple-system,'Segoe UI','PingFang SC',sans-serif;
          writing-mode:vertical-rl;letter-spacing:2px;border-radius:8px 0 0 8px;
          box-shadow:0 2px 12px rgba(0,0,0,.35);opacity:.92;">使用手册</a>
%s
""" % (MARK_BEGIN, ENTRY_ID, GUIDE_FILE, MARK_END)


def patch_index(ui, remove=False):
    path = os.path.join(ui, "index.html")
    if not os.path.isfile(path):
        return "index.html 不存在"
    with open(path, "r", encoding="utf-8") as fh:
        html = fh.read()
    stripped = re.sub(r"\n?<!-- %s:begin -->.*?<!-- %s:end -->\n?" % (ENTRY_ID, ENTRY_ID), "\n", html, flags=re.S)
    if remove:
        if stripped == html:
            return "入口不存在，无需移除"
        C.backup(path)
        C.write_if_changed(path, stripped)
        return "已移除入口"
    if ENTRY_ID in html:
        return "入口已存在"
    if "</body>" not in stripped:
        return "index.html 缺少 </body>，跳过"
    C.backup(path)
    C.write_if_changed(path, stripped.replace("</body>", ENTRY_HTML + "</body>", 1))
    return "已注入入口"


def patch_sw(ui, remove=False):
    path = os.path.join(ui, "sw.js")
    if not os.path.isfile(path):
        return "sw.js 不存在（非 PWA 面板可忽略）"
    with open(path, "r", encoding="utf-8") as fh:
        js = fh.read()
    has_entry = re.search(r'url:\s*["\']%s["\']' % re.escape(GUIDE_FILE), js) or \
        re.search(r'["\'](?:\./)?%s["\']' % re.escape(GUIDE_FILE), js)
    if remove:
        if not has_entry:
            return "预缓存无该页面"
        new = re.sub(r'\s*\{\s*url:\s*["\']%s["\'][^}]*\},?' % re.escape(GUIDE_FILE), "", js)
        C.backup(path)
        C.write_if_changed(path, new)
        return "已从预缓存移除"
    if has_entry:
        # 已有条目：仅刷新 revision，触发缓存更新
        rev = time.strftime("%Y%m%d%H%M%S")
        new = re.sub(r'(\{\s*url:\s*["\']%s["\'][^}]*revision:\s*)["\'][^"\']*["\']' % re.escape(GUIDE_FILE),
                     lambda m: '%s"%s"' % (m.group(1), rev), js)
        if new != js:
            C.backup(path)
            C.write_if_changed(path, new)
            return "已刷新预缓存 revision"
        return "预缓存已包含该页面"
    # 追加条目到第一个预缓存清单
    rev = time.strftime("%Y%m%d%H%M%S")
    anchor = re.search(r'(precacheAndRoute|precache)\s*\(\s*\[', js)
    if not anchor:
        return "sw.js 结构不识别，需手动添加预缓存条目"
    insert_at = anchor.end()
    entry = '{url:"%s",revision:"%s"},' % (GUIDE_FILE, rev)
    C.backup(path)
    C.write_if_changed(path, js[:insert_at] + entry + js[insert_at:])
    return "已加入预缓存清单"


def main(argv):
    env = C.load_env()
    ui = C.ui_dir(env)
    remove = "--remove" in argv
    if "--check" in argv:
        idx = os.path.join(ui, "index.html")
        state = "已注入" if os.path.isfile(idx) and ENTRY_ID in open(idx, encoding="utf-8").read() else "未注入"
        print("[check] 面板目录 %s\n        入口状态 %s" % (ui, state))
        return 0
    print("[index] %s" % patch_index(ui, remove))
    print("[sw]    %s" % patch_sw(ui, remove))
    if not remove:
        print("提示：面板升级会重写 index.html 与 sw.js，升级后重跑本脚本即可恢复入口")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

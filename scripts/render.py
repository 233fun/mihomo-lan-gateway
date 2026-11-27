#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""统一渲染器：把 .env + 模板渲染成运行期文件。

  python3 scripts/render.py            # 渲染 config.yaml 与接入手册
  python3 scripts/render.py --check    # 只检查配置漂移，不写盘
  python3 scripts/render.py --print    # 打印解析后的关键参数

产物：
  <DATA_DIR>/mihomo/config.yaml   首次从 config/mihomo/config.yaml.tpl 生成
  <DATA_DIR>/mihomo/ui/guide.html 每次从 web/guide.html.tpl 重新生成
"""

import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C


def build_env(env):
    """在 .env 基础上补齐派生变量（供模板使用）。"""
    full = dict(env)
    full.setdefault("BUILD_DATE", time.strftime("%Y-%m-%d"))
    full["BUILD_DATE"] = time.strftime("%Y-%m-%d")
    full["PANEL_URL"] = "http://%s:%s" % (env["HOST_IP"], env["PANEL_PORT"])
    full["PROXY_ADDR"] = "%s:%s" % (env["HOST_IP"], env["MIXED_PORT"])
    return full


def render_guide(env, check=False):
    tpl_path = os.path.join(C.ROOT, "web", "guide.html.tpl")
    with open(tpl_path, "r", encoding="utf-8") as fh:
        html = C.render(fh.read(), env)
    dst = os.path.join(C.ui_dir(env), "guide.html")
    if check:
        return dst, not os.path.isfile(dst)
    changed = C.write_if_changed(dst, html)
    return dst, changed


def ensure_config(env, check=False):
    """config.yaml 不存在时从模板生成；存在时仅同步受管键。"""
    path = C.config_path(env)
    if not os.path.isfile(path):
        tpl_path = os.path.join(C.ROOT, "config", "mihomo", "config.yaml.tpl")
        with open(tpl_path, "r", encoding="utf-8") as fh:
            text = C.render(fh.read(), env)
        if not check:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            C.write_if_changed(path, text)
        return path, True, {}
    return (path,) + C.sync_config(env, path, dry_run=check)


def main(argv):
    check = "--check" in argv
    env = build_env(C.load_env())

    cfg_path, cfg_changed, drift = ensure_config(env, check=check)
    guide_path, guide_changed = render_guide(env, check=check)

    print("== mihomo-lan-gateway 渲染%s ==" % ("检查" if check else "结果"))
    print("  配置文件  %s  %s" % (cfg_path, "有变更" if cfg_changed else "一致"))
    for key, (old, new) in drift.items():
        print("    - %-18s %r -> %r" % (key, old, new))
    print("  接入手册  %s  %s" % (guide_path, "已更新" if guide_changed else "一致"))

    if "--print" in argv or not check:
        print("\n  面板地址  %s" % env["PANEL_URL"])
        print("  代理地址  %s （HTTP / SOCKS5 同端口）" % env["PROXY_ADDR"])
        print("  控制器    http://127.0.0.1:%s （仅本机）" % env["API_PORT"])
        print("  访问密钥  %s" % env["SECRET"])
        print("  手册直链  %s/guide.html" % env["PANEL_URL"])

    if (cfg_changed or guide_changed) and not check:
        status = C.reload_config(env)
        print("\n  热重载 /configs -> HTTP %s" % status)
        if status not in (200, 204):
            print("  提示：mihomo 未运行或密钥不一致时可先 docker compose up -d")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""订阅自动更新：拉取 → 校验 → 备份 → 写盘 → 强制注入受管项 → 热重载（失败回滚）

  python3 scripts/update_sub.py            # 正常更新
  python3 scripts/update_sub.py --dry-run  # 只拉取校验，不写盘不重载

所有参数来自项目根 .env，脚本内不含任何硬编码地址。
建议 crontab（install.sh 可自动写入）：
  0 */6 * * * /usr/bin/flock -n /tmp/mihomo_sub.lock /usr/bin/python3 <ROOT>/scripts/update_sub.py >/dev/null 2>&1
  @reboot sleep 90 && /usr/bin/flock -n /tmp/mihomo_sub.lock /usr/bin/python3 <ROOT>/scripts/update_sub.py >/dev/null 2>&1
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common as C

LOG_NAME = "sub_update.log"


def log(env, msg):
    line = "[%s] %s" % (__import__("time").strftime("%Y-%m-%d %H:%M:%S"), msg)
    print(line)
    path = os.path.join(C.mihomo_dir(env), LOG_NAME)
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(line + "\n")
    except OSError:
        pass


def main(argv):
    dry = "--dry-run" in argv
    env = C.load_env()
    url = env.get("SUB_URL", "").strip()
    if not url:
        log(env, "[skip] .env 未配置 SUB_URL，跳过订阅更新（仅保留本地配置）")
        return 0

    cfg = C.config_path(env)
    if not os.path.isfile(cfg):
        log(env, "[fail] 配置文件不存在 %s，先执行 scripts/render.py" % cfg)
        return 1

    log(env, "拉取订阅：%s" % url.replace(url.split("/")[-1], "***") if "/" in url else url)
    try:
        text = C.fetch_subscription(env, url)
    except Exception as exc:
        log(env, "[fail] 拉取失败：%s" % exc)
        return 1

    ok, reason = C.validate_subscription(text)
    if not ok:
        log(env, "[fail] 订阅内容校验不通过：%s，保持原配置不变" % reason)
        return 1
    log(env, "校验通过：%d 字节" % len(text))

    # 强制注入本项目受管项，避免被订阅默认值覆盖
    merged = C.set_managed(text, C.managed_values(env))
    if dry:
        log(env, "[dry-run] 不写盘。受管项：%s" % ", ".join("%s=%s" % kv for kv in C.managed_values(env).items()))
        return 0

    bak = C.backup(cfg)
    log(env, "已备份 %s" % os.path.basename(bak or "(无原文件)"))

    # set_managed 已返回完整新内容；先写临时文件再原子替换，避免写坏半截
    tmp = cfg + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(merged)
    os.replace(tmp, cfg)

    status = C.reload_config(env)
    if status in (200, 204):
        log(env, "[ok] 热重载成功 HTTP %s，节点数 %d" % (status, merged.count("  - name:")))
        return 0

    log(env, "[fail] 热重载失败 HTTP %s，回滚" % status)
    if bak:
        with open(bak, "rb") as src, open(cfg, "wb") as out:
            out.write(src.read())
        again = C.reload_config(env)
        log(env, "[rollback] 已恢复备份，重载 HTTP %s" % again)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

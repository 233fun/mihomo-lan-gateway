#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""mihomo-lan-gateway 公共库（仅依赖 Python3 标准库）

职责：
  1. 读取 .env（唯一配置源）
  2. {{VAR}} 模板渲染
  3. 就地改写 mihomo config.yaml 的"受管键"（保留 proxies/rules 与订阅内容）
  4. 调用 mihomo 控制器 API
"""

import os
import re
import sys
import json
import time
import urllib.request
import urllib.error

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLACEHOLDER = re.compile(r"\{\{([A-Z0-9_]+)\}\}")

# 每次订阅更新后必须保持为本项目取值的顶层键
MANAGED_KEYS = (
    "mixed-port",
    "allow-lan",
    "bind-address",
    "external-controller",
    "external-ui",
    "secret",
    "mode",
    "log-level",
)


# --------------------------------------------------------------------------
# 配置
# --------------------------------------------------------------------------
def load_env(path=None):
    """读取 .env，返回 dict。缺失必填项时直接退出并给出可执行提示。"""
    path = path or os.environ.get("MIHOMO_GATEWAY_ENV") or os.path.join(ROOT, ".env")
    if not os.path.isfile(path):
        sys.exit("[fail] 未找到配置文件 %s\n       先执行：cp .env.example .env 并填写" % path)
    env = {}
    with open(path, "r", encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, val = line.split("=", 1)
            val = val.strip()
            if len(val) >= 2 and val[0] == val[-1] and val[0] in "\"'":
                val = val[1:-1]
            env[key.strip()] = val
    env["_ENV_FILE"] = path
    env["_ROOT"] = ROOT
    for required in ("HOST_IP", "MIXED_PORT", "PANEL_PORT", "API_PORT", "SECRET"):
        if not env.get(required):
            sys.exit("[fail] .env 缺少 %s（SECRET 可用 install.sh 自动生成）" % required)
    return env


def data_dir(env):
    """解析 DATA_DIR，支持相对项目根。"""
    d = env.get("DATA_DIR") or "./data"
    return d if os.path.isabs(d) else os.path.normpath(os.path.join(ROOT, d))


def mihomo_dir(env):
    return os.path.join(data_dir(env), "mihomo")


def ui_dir(env):
    return os.path.join(mihomo_dir(env), "ui")


def config_path(env):
    return os.path.join(mihomo_dir(env), "config.yaml")


# --------------------------------------------------------------------------
# 模板
# --------------------------------------------------------------------------
def render(text, env, strict=True):
    """把 {{VAR}} 替换为 env 中的值；strict 模式下未解析的占位符视为错误。"""
    missing = set()

    def _sub(match):
        key = match.group(1)
        if key in env:
            return str(env[key])
        missing.add(key)
        return match.group(0)

    out = PLACEHOLDER.sub(_sub, text)
    if strict and missing:
        sys.exit("[fail] 模板存在未定义的占位符：%s\n       请在 .env 中补齐" % ", ".join(sorted(missing)))
    return out


def write_if_changed(path, content):
    """内容一致则不落盘，返回是否实际写入。"""
    if os.path.isfile(path):
        with open(path, "r", encoding="utf-8") as fh:
            if fh.read() == content:
                return False
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(content)
    return True


def backup(path):
    """为已存在文件生成 .bak.<时间戳> 备份，返回备份路径。"""
    if not os.path.isfile(path):
        return None
    dst = "%s.bak.%s" % (path, time.strftime("%Y%m%d_%H%M%S"))
    with open(path, "rb") as src, open(dst, "wb") as out:
        out.write(src.read())
    return dst


# --------------------------------------------------------------------------
# config.yaml 就地改写
# --------------------------------------------------------------------------
def _top_level_spans(text):
    """返回 [(key, start, end)]，仅顶层（行首无缩进、非注释、非列表）的 `key:` 行。"""
    spans = []
    offset = 0
    for line in text.splitlines(True):
        m = re.match(r"^([A-Za-z0-9_.-]+):", line)
        if m:
            spans.append((m.group(1), offset, offset + len(line)))
        offset += len(line)
    return spans


def get_managed(text):
    """读取当前 config.yaml 的受管键取值，用于漂移检测。"""
    found = {}
    for key, start, end in _top_level_spans(text):
        if key in MANAGED_KEYS:
            found[key] = text[start:end].split(":", 1)[1].strip()
    return found


def set_managed(text, values):
    """把 values 写入顶层键，保留文件其余内容（订阅节点、规则、注释）。"""
    lines = text.splitlines(True)
    out_lines = []
    pending = dict(values)
    for line in lines:
        m = re.match(r"^([A-Za-z0-9_.-]+):", line)
        if m and m.group(1) in pending:
            key = m.group(1)
            out_lines.append("%s: %s\n" % (key, pending.pop(key)))
        else:
            out_lines.append(line)
    # 缺失的键补在文件末尾
    if pending:
        if out_lines and not out_lines[-1].endswith("\n"):
            out_lines.append("\n")
        for key, val in pending.items():
            out_lines.append("%s: %s\n" % (key, val))
    return "".join(out_lines)


def managed_values(env):
    """本项目对所有受管键的期望值。"""
    return {
        "mixed-port": env["MIXED_PORT"],
        "allow-lan": "true",
        "bind-address": "'*'",
        "external-controller": "127.0.0.1:%s" % env["API_PORT"],
        "external-ui": "ui",
        "secret": env["SECRET"],
        "mode": env.get("MODE", "rule"),
        "log-level": env.get("LOG_LEVEL", "info"),
    }


# 这些键的取值语义不区分大小写（mihomo 自身接受 Rule / RULE）
_CASE_INSENSITIVE = ("mode", "log-level", "allow-lan")


def _norm(key, val):
    """归一化后比较，避免 mode: Rule 与 rule 被判成漂移而反复重载。"""
    if val is None:
        return None
    text = str(val).strip().strip("'\"")
    return text.lower() if key in _CASE_INSENSITIVE else text


def sync_config(env, path=None, dry_run=False):
    """让 config.yaml 的受管键与 .env 一致。返回 (是否改动, 漂移明细)。"""
    path = path or config_path(env)
    with open(path, "r", encoding="utf-8") as fh:
        text = fh.read()
    want = managed_values(env)
    have = get_managed(text)
    drift = {k: (have.get(k), v) for k, v in want.items() if _norm(k, have.get(k)) != _norm(k, v)}
    if not drift:
        return False, {}
    if not dry_run:
        backup(path)
        write_if_changed(path, set_managed(text, want))
    return True, drift


# --------------------------------------------------------------------------
# mihomo API
# --------------------------------------------------------------------------
def api(env, path, method="GET", payload=None, timeout=15):
    url = "http://127.0.0.1:%s%s" % (env["API_PORT"], path)
    body = None if payload is None else json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(url, data=body, method=method)
    req.add_header("Authorization", "Bearer %s" % env["SECRET"])
    if body:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw.strip().startswith(b"{") or raw.strip().startswith(b"[") else raw.decode("utf-8", "replace"))
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read().decode("utf-8", "replace")
    except Exception as exc:  # 连接失败等
        return 0, str(exc)


def reload_config(env):
    """热重载配置（不重启容器，连接不断）。"""
    status, _ = api(env, "/configs?force=true", method="PUT", payload={})
    return status


# --------------------------------------------------------------------------
# 订阅拉取
# --------------------------------------------------------------------------
def fetch_subscription(env, url, timeout=60):
    """走本地代理拉取订阅，返回文本。SUB_FETCH_PROXY=off 时直连。"""
    proxy_cfg = (env.get("SUB_FETCH_PROXY") or "auto").strip().lower()
    proxy_url = "http://127.0.0.1:%s" % env["MIXED_PORT"]
    if proxy_cfg in ("off", "none", "direct", "0", "false"):
        opener = urllib.request.build_opener()
    else:
        opener = urllib.request.build_opener(
            urllib.request.ProxyHandler({"http": proxy_url, "https": proxy_url})
        )
    req = urllib.request.Request(url)
    req.add_header("User-Agent", "clash-verge/v1.6.0 (mihomo-lan-gateway)")
    with opener.open(req, timeout=timeout) as resp:
        return resp.read().decode("utf-8", "replace")


def validate_subscription(text, min_size=50 * 1024):
    """校验订阅内容，返回 (ok, 原因)。避免半截响应覆盖可用配置。"""
    if not text or len(text) < min_size:
        return False, "内容过短（%d 字节 < %d）" % (len(text), min_size)
    for section in ("proxies:", "proxy-groups:", "rules:"):
        if section not in text:
            return False, "缺少 %s 段落" % section
    return True, "ok"

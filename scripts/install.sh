#!/usr/bin/env bash
# ============================================================
#  mihomo-lan-gateway 一键部署 / 升级
#  用法：
#    ./scripts/install.sh              # 部署并启动
#    ./scripts/install.sh --with-cron  # 同时写入订阅自动更新的 crontab
#    ./scripts/install.sh --no-up      # 只渲染配置，不启动容器
# ============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT}"

WITH_CRON=0
DO_UP=1
for arg in "$@"; do
  case "${arg}" in
    --with-cron) WITH_CRON=1 ;;
    --no-up) DO_UP=0 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
  esac
done

info() { printf '\033[36m[info]\033[0m %s\n' "$*"; }
ok()   { printf '\033[32m[ ok ]\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[warn]\033[0m %s\n' "$*"; }
die()  { printf '\033[31m[fail]\033[0m %s\n' "$*" >&2; exit 1; }

# ---------- 1. 依赖检查 ----------
for bin in python3 openssl; do
  command -v "${bin}" >/dev/null 2>&1 || die "缺少依赖：${bin}"
done
if [ "${DO_UP}" = "1" ]; then
  command -v docker >/dev/null 2>&1 || die "缺少 docker，请先安装 Docker"
  docker compose version >/dev/null 2>&1 || die "缺少 docker compose 插件"
fi
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3,6) else 1)' || die "需要 Python 3.6+"

# ---------- 2. .env 初始化 ----------
if [ ! -f .env ]; then
  cp .env.example .env
  ok "已从 .env.example 创建 .env"
fi

get_env() { grep -E "^$1=" .env | head -1 | cut -d= -f2- ; }
set_env() {
  local key="$1" val="$2"
  if grep -qE "^${key}=" .env; then
    sed -i "s|^${key}=.*|${key}=${val}|" .env
  else
    printf '%s=%s\n' "${key}" "${val}" >> .env
  fi
}

# 密钥：为空则生成
if [ -z "$(get_env SECRET)" ]; then
  SECRET_VAL="$(openssl rand -hex 16)"
  set_env SECRET "${SECRET_VAL}"
  ok "已生成访问密钥 SECRET=${SECRET_VAL}"
  warn "请记录该密钥，面板登录时使用；.env 不要提交到版本库"
fi

# 主机 IP：仍为示例值 10.0.1.5 时尝试自动探测
HOST_IP_VAL="$(get_env HOST_IP)"
DETECTED="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' || true)"
if [ -z "${DETECTED}" ]; then
  DETECTED="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
fi
if [ "${HOST_IP_VAL}" = "10.0.1.5" ] && [ -n "${DETECTED}" ] && [ "${DETECTED}" != "10.0.1.5" ]; then
  warn "HOST_IP 仍是示例值 10.0.1.5，检测到本机地址 ${DETECTED}"
  warn "如确认对外用该地址，请手动修改 .env 中的 HOST_IP（本脚本不自动改写，避免多网卡误判）"
fi

# ---------- 3. 目录与渲染 ----------
DATA_DIR_VAL="$(get_env DATA_DIR)"; DATA_DIR_VAL="${DATA_DIR_VAL:-./data}"
case "${DATA_DIR_VAL}" in
  /*) ABS_DATA="${DATA_DIR_VAL}" ;;
  *)  ABS_DATA="${ROOT}/${DATA_DIR_VAL#./}" ;;
esac
mkdir -p "${ABS_DATA}/mihomo/ui"
ok "数据目录 ${ABS_DATA}"

python3 scripts/render.py
python3 scripts/inject_guide_entry.py || warn "面板入口注入跳过（面板静态文件尚未就位）"

# ---------- 4. 启动 ----------
if [ "${DO_UP}" = "1" ]; then
  docker compose up -d
  info "等待 mihomo 就绪…"
  for _ in $(seq 1 30); do
    if docker compose ps --status running 2>/dev/null | grep -q mihomo; then break; fi
    sleep 1
  done
  docker compose ps
fi

# ---------- 5. crontab ----------
if [ "${WITH_CRON}" = "1" ]; then
  INTERVAL="$(get_env SUB_INTERVAL_HOURS)"; INTERVAL="${INTERVAL:-6}"
  if [ -n "$(get_env SUB_URL)" ]; then
    MARK="# >>> mihomo-lan-gateway >>>"
    TMP_CRON="$(mktemp)"
    crontab -l 2>/dev/null | sed "/${MARK}/,/^# <<< mihomo-lan-gateway <<</d" > "${TMP_CRON}" || true
    cat >> "${TMP_CRON}" <<CRON
${MARK}
0 */${INTERVAL} * * * /usr/bin/flock -n /tmp/mihomo_sub.lock /usr/bin/python3 ${ROOT}/scripts/update_sub.py >/dev/null 2>&1
@reboot sleep 90 && /usr/bin/flock -n /tmp/mihomo_sub.lock /usr/bin/python3 ${ROOT}/scripts/update_sub.py >/dev/null 2>&1
# <<< mihomo-lan-gateway <<<
CRON
    crontab "${TMP_CRON}" && ok "已写入 crontab：每 ${INTERVAL} 小时刷新订阅 + 开机执行"
    rm -f "${TMP_CRON}"
  else
    warn "SUB_URL 为空，跳过 crontab（配置订阅后重跑：./scripts/install.sh --with-cron）"
  fi
fi

# ---------- 6. 结果 ----------
HOST_IP_VAL="$(get_env HOST_IP)"; MIXED_PORT_VAL="$(get_env MIXED_PORT)"; PANEL_PORT_VAL="$(get_env PANEL_PORT)"
printf '\n'
ok "部署完成"
printf '  面板    http://%s:%s\n' "${HOST_IP_VAL}" "${PANEL_PORT_VAL}"
printf '  手册    http://%s:%s/guide.html\n' "${HOST_IP_VAL}" "${PANEL_PORT_VAL}"
printf '  代理    %s:%s （HTTP / SOCKS5 同端口）\n' "${HOST_IP_VAL}" "${MIXED_PORT_VAL}"
printf '  密钥    见 .env 的 SECRET\n'
printf '\n  后续：把面板静态文件（zashboard 等）解压到 %s/mihomo/ui 后重跑 python3 scripts/inject_guide_entry.py\n' "${ABS_DATA}"

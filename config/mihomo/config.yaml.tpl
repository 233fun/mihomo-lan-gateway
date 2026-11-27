# ============================================================
#  mihomo 基础配置模板 —— 由 scripts/render.py 渲染为 data/mihomo/config.yaml
#  双花括号占位符由项目根目录 .env 提供，由 scripts/render.py 渲染
#  注意：订阅脚本 scripts/update_sub.py 会在每次更新后强制重写
#  mixed-port / allow-lan / bind-address / external-controller /
#  external-ui / secret 这几项，避免被订阅默认值覆盖。
# ============================================================

mixed-port: {{MIXED_PORT}}
allow-lan: true
bind-address: '*'
mode: {{MODE}}
log-level: {{LOG_LEVEL}}
ipv6: true

# 控制器只监听本机，由 nginx 网关对外提供
external-controller: 127.0.0.1:{{API_PORT}}
external-ui: ui
secret: {{SECRET}}

profile:
  store-selected: true
  store-fake-ip: true

dns:
  enable: true
  ipv6: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  fake-ip-filter:
    - '*.lan'
    - '*.local'
    - '+.msftconnecttest.com'
    - '+.msftncsi.com'
  nameserver:
    - 223.5.5.5
    - 119.29.29.29
    - 180.76.76.76
  fallback:
    - https://doh.pub/dns-query
    - https://dns.alidns.com/dns-query

tun:
  enable: false
  stack: gvisor
  dns-hijack:
    - 0.0.0.0:53

# 以下段落在首次部署时为空，由订阅脚本填充
proxies: []

proxy-groups: []

rules:
  - GEOIP,CN,DIRECT
  - MATCH,DIRECT

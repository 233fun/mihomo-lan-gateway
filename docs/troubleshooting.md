# 故障排查

## 面板打不开 / 502 Bad Gateway

```bash
docker compose ps                  # 两个容器都应 running
python3 scripts/render.py --check  # 受管项是否与 .env 一致
curl -s -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $(grep ^SECRET .env|cut -d= -f2)" \
     http://127.0.0.1:$(grep ^API_PORT .env|cut -d= -f2)/version
```

- API 直连 401 → `SECRET` 与 `config.yaml` 里的不一致；跑一次 `render.py` 后**重启 mihomo**（`secret` 不走热重载）。
- API 直连连不上 → mihomo 未起来，`docker compose logs mihomo` 看 YAML 解析错误。
- API 正常但 502 → nginx 模板没渲染：`docker compose exec nginx cat /etc/nginx/conf.d/nginx-ui.conf`，确认端口已替换成数字。

## 面板登录提示 Unauthorized

三个位置必须一致：`.env` 的 `SECRET`、`data/mihomo/config.yaml` 的 `secret`、浏览器里保存的密钥。

```bash
python3 scripts/render.py && docker compose restart mihomo
```

浏览器侧在面板「设置 → 后端」里删掉旧条目重新添加，或清掉 `localStorage` 的 `setup/api-list`。

## 设备连上代理但没网

```bash
# 在设备侧（Windows cmd）
curl -x http://<HOST_IP>:7890 https://www.google.com/generate_204 -o NUL -w "%{http_code}\n"
```

- 返回 000/超时：先在本机 `curl -x http://127.0.0.1:7890 ...` 验证内核是否可用；本机通、设备不通 → 防火墙拦了 `MIXED_PORT`。
- 返回 204 但个别站点失败：当前选中节点失效，在面板「代理」页切到其他节点或自动选择组。
- `allow-lan` 必须为 `true`（由 `render.py` 保证；若被手动改过，重跑渲染即可）。

## 订阅更新日志报校验失败

`update_sub.py` 拒绝小于 50KB 或缺少 `proxies:` / `proxy-groups:` / `rules:` 的响应，属于保护机制。常见原因：

- 机场域名被墙且 `SUB_FETCH_PROXY=off` → 改成 `auto`，让拉取走本机 mihomo；
- 订阅链接过期（返回 HTML 登录页）；
- 机场临时故障 → 稍后重试，原配置未受影响。

日志在 `data/mihomo/sub_update.log`。

## 面板内的「使用手册」按钮消失

面板升级（覆盖 `data/mihomo/ui/`）会重写 `index.html` 和 `sw.js`。重跑：

```bash
python3 scripts/inject_guide_entry.py
```

## 手册点了跳回面板首页

面板的 Service Worker 把未知导航劫持回首页，说明 `guide.html` 不在预缓存清单。`inject_guide_entry.py` 会写入条目并刷新 `revision`；若提示"sw.js 结构不识别"，说明面板换了打包方式，需手动在 `precacheAndRoute([...])` 里加 `{url:"guide.html",revision:"..."}`。

浏览器侧还要清一次缓存：DevTools → Application → Service Workers → Unregister，然后强刷。

## 改了端口但没生效

| 改动项 | 生效方式 |
| --- | --- |
| `PANEL_PORT` / `API_PORT`（nginx 侧） | `docker compose up -d`（重建 nginx 以重跑 envsubst） |
| `MIXED_PORT` / `MODE` | `python3 scripts/render.py` 内部已热重载 |
| `SECRET` / `external-ui` | `docker compose restart mihomo`（热重载不注册） |
| `MIHOMO_VERSION` | `docker compose pull && docker compose up -d` |
| 手册内容 | `python3 scripts/render.py` 即可 |

## 端口冲突

host 网络下三端口都不能被占用：

```bash
ss -lntp | grep -E ':(9090|9091|7890)\b'
```

冲突时改 `.env` 后重跑 `install.sh`。

## 迁移/切换时的高频报错

**`permission denied ... /var/run/docker.sock`**：普通用户在 docker 组之外，`docker compose` 全部命令加 `sudo`。注意 `sudo a && sudo b` 只会给第一个命令喂密码，后面会卡住等输入——把多个 root 操作塞进一次 `sudo bash -c '...'`。

**`Cannot chdir to /home/funerz` / `compose` 无输出即退出**：登录用户没有 home 目录时，compose 取不到工作目录。执行前 `export HOME=/root`，或在 compose 命令前显式指定。

**`nginx: [emerg] bind() to 0.0.0.0:80 failed (Address in use)` 并无限重启**：nginx 镜像自带的 `conf.d/default.conf`（监听 80）没有被覆盖。模板文件名必须是 `default.conf.template`，渲染后正好落在 `conf.d/default.conf` 上；若命名成别的名字（如 `nginx-ui.conf.template`），新配置会作为附加 server 加载，而自带那份仍在抢 80 端口。

**`container name "/nginx-ui" is already in use`**：旧 compose 项目创建的容器还在，先 `docker rm -f nginx-ui`（本项目 compose 的 `container_name` 与旧部署保持同名，就是为了让 DNS 与习惯不变）。

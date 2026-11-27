# 设计说明

## 为什么需要 nginx 这一层

mihomo 的 `external-ui` 只能把面板挂在子路径（`/<external-ui>`），访问根路径 `/` 返回 `{"message":"Unauthorized"}`。但实际分发手册给同事/家人时，「打开 `http://ip:9090` 就是面板」和「打开 `http://ip:9090/guide.html` 就是说明书」这样的体验才成立。

因此用 nginx 接管面板端口，做两件事：

1. 静态文件直接从 `root /srv/ui` 提供（含 `index.html`、`guide.html` 与面板资源）；
2. 未命中静态文件的路径（`/proxies`、`/connections`、`/configs`、`/version`…）反代给 `127.0.0.1:<API_PORT>`，并保留 `Authorization` 头与 WebSocket 升级。

`try_files $uri $uri/ @api` 是关键：面板是 SPA，前端路由不落地成文件，因此先试静态再回源。

## 为什么都用 host 网络

- `external-controller: 127.0.0.1:9091` 的语义是"只允许本机访问"。桥接网络下 nginx 容器里的 `127.0.0.1` 指向自己，反代会打不通；把控制器改成 `0.0.0.0` 又会把 API 暴露到局域网。
- `mixed-port` 需要以宿主 IP 对外提供服务，`allow-lan` + `bind-address: '*'` 在 host 网络下语义最直白。

代价是端口不能重复：`PANEL_PORT` / `MIXED_PORT` / `API_PORT` 必须互不冲突且未被占用。

## 配置为什么分"受管项"与"订阅内容"

订阅每次更新都会带回一份完整的机场配置，其中 `mixed-port`、`allow-lan`、`external-controller`、`external-ui`、`secret` 是机场侧默认值（通常是 `7890` / `false` / 空 secret）。若直接覆盖，面板会立刻 401、局域网代理会失效。

因此 `common.MANAGED_KEYS` 定义了受管项集合，`set_managed()` 在写盘前按行级替换顶层键——不解析 YAML、不重排缩进、不丢注释，节点与规则原样保留。这也是本项目不引入 PyYAML 这类依赖的原因。

## 渲染链路

```
.env ──┬─► common.render() ──► data/mihomo/ui/guide.html        （{{VAR}} 全量替换）
       ├─► common.render() ──► data/mihomo/config.yaml          （仅首次生成）
       ├─► envsubst（nginx 启动时）──► /etc/nginx/conf.d/*.conf  （${VAR}，只替换已定义变量）
       └─► compose 插值 ──► 容器端口 / 镜像 tag
```

三套占位符语法刻意分开：

- `{{VAR}}`：Python 侧渲染，语义严格——出现未定义占位符直接报错退出，避免把 `{{HOST_IP}}` 漏到用户眼前。
- `${VAR}`：交给 nginx 官方镜像的 `envsubst`，它只替换 `environment` 中声明过的变量，所以 `$uri`、`$http_upgrade` 这类 nginx 内置变量不会被误伤。
- `$VAR`：compose 自身的变量插值，失败时静默为空，因此全部带默认值 `${VAR:-default}`。

## 订阅更新的失败处理

1. 拉取失败（DNS、超时、机场故障）→ 保持原配置，只写日志；
2. 内容校验失败（<50KB、缺 `proxies:` / `proxy-groups:` / `rules:`）→ 拒绝写盘，避免半截响应把可用配置覆盖成废纸；
3. 写盘前 `backup()` 生成 `config.yaml.bak.<时间戳>`；
4. 先写 `.tmp` 再 `os.replace()` 原子替换，杜绝写一半进程被杀；
5. 热重载非 200/204 → 用备份回滚并再次重载。

脚本由 `flock -n` 加锁，避免 cron 与手动执行撞车。

## 手册页的定位

`web/guide.html.tpl` 是面向**使用者**（非运维）的文档：连接参数、各平台配置步骤、命令行验证、节点切换、FAQ。它的价值在于——把 `.env` 里的真实参数直接渲染进页面，用户不需要再问"地址填什么"。

密码同样渲染进页面（`{{SECRET}}`），因此：

- `data/` 必须在 `.gitignore` 里；
- 手册页只应在内网可达的面板端口上提供，不要反向代理到公网；
- 若需公开仓库演示，请先替换 `.env` 中的 `SECRET` 为示例值再渲染。

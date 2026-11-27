# mihomo-lan-gateway

把 mihomo 内核 + nginx 网关这两个 Docker 容器，连同它们的配置模板、订阅自动更新脚本、客户端接入手册，打包成一套「填一个 `.env` 就能跑」的局域网代理网关。

> **如果你足够懒**：这份文档从头到尾都是可机械执行的步骤，没有需要人类临场判断的模糊环节。直接把仓库连同这篇 README 丢给 AI，让它照着做完，你最后只需要在浏览器里点几下验收。文档里每条命令、每个期望输出、每个报错对应的处理方式都是为「让 AI 能照着执行」写的。

> **已验证的运行环境**：本项目在 **fnOS（飞牛）1.3.0** 上完成全流程实测——从零部署、面板根路径访问、订阅定时更新、既有部署接管迁移全部跑通，长期常驻稳定。**其他 Linux 发行版同样可用**，因为全部能力只依赖 `docker`、`docker compose` v2、`python3.6+`、`openssl` 四样东西，代码里没有任何发行版特有逻辑（Debian 环境另做过渲染与端口映射验证）。跨发行版唯一的差异只有两点：
> - **docker 权限**：账号不在 `docker` 组时，所有 docker 命令加 `sudo`；
> - **定时任务**：没有 crontab 的系统（部分精简发行版）改用 systemd timer 调 `scripts/update_sub.py`，脚本本身不需要改。

---

## 0. 先搞清三件事（读懂这一节能省掉 80% 的困惑）

新手最容易搞混的是：我改的文件、跑起来的程序、以及真正生效的配置，到底是不是同一个东西。它们是三层，彼此独立。

| 层 | 是什么 | 在哪 | 生命周期 | 什么时候动它 |
|---|---|---|---|---|
| **项目文件** | 纯文本：模板、脚本、`docker-compose.yml` | 你 clone 下来的目录 | 跟着 git 走，你改它才变 | 装之前、改配置、升级版本 |
| **容器** | 真正跑起来的进程：`mihomo`、`nginx-ui` | Docker 里 | `up` 起来，`down` 停掉 | 启停、看日志、重启 |
| **运行期数据** | 容器实际读取的文件：`config.yaml`、面板静态文件、`guide.html` | `./data/mihomo/` | 删容器不丢，删 `data/` 才丢 | 备份、迁移、换面板 |

### 三者之间的三条铁律

1. **项目文件不会自动变成容器里的东西。** 中间必须经过 `scripts/render.py`：它读 `.env` + 模板，渲染出 `data/mihomo/config.yaml` 和 `data/mihomo/ui/guide.html`。容器启动时只读 `data/` 里的产物，从不读模板。所以你改了 `.env` 却没跑 `render.py`，容器里什么都没变。
2. **停止容器 ≠ 删除数据。** `docker compose down` 只停进程，`data/` 原封不动；`rm -rf data/` 才会真的丢掉节点、规则和密钥，且没有任何回收站。
3. **`git pull` 更新项目不影响正在跑的容器。** 新代码要生效，必须再走一遍 `render.py` + `docker compose up -d`。反过来说，升级项目本身是安全的——只要不动 `data/`，现网配置不会被清掉。

### 容器分工：为什么要两个容器

mihomo 自身只能把面板挂在子路径 `/ui/`，如果你想要 `http://10.0.1.5:9090/` 根路径直接就是面板，就必须在前面加一层静态文件服务 + 反向代理。nginx 容器只干这一件事。

```
                ┌──────────────────── 宿主机（两个容器都用 host 网络）────────────────────┐
                │                                                                       │
 浏览器 ───────►│ nginx 容器（nginx-ui）   监听 PANEL_PORT 9090                          │
                │   ├─ /                → 直接返回 data/mihomo/ui/ 里的面板静态文件       │
                │   ├─ /guide.html      → 直接返回 render.py 生成的接入手册                │
                │   └─ 其余路径          → 反向代理到 127.0.0.1:9091                      │
                │                                                       ▲               │
 客户端 ───────►│ mihomo 容器（mihomo）  MIXED_PORT 7890（HTTP 与 SOCKS5 同端口）        │
                │   控制器（REST API）  127.0.0.1:9091 ───────────────────┘               │
                │                                                                       │
                └───────────────────────────────────────────────────────────────────────┘
```

- **对外**只看到一个 9090：面板、手册、配置页、API 全走它。
- **9091 只绑 127.0.0.1**：控制器不直接暴露到局域网，外部只能经 nginx 进来，且要带密钥。
- **7890 是代理入口**：客户端把 HTTP/SOCKS5 代理指到这里。

---

## 1. 改一个东西，到底要跑哪几条命令

这是全项目最实用的表，遇到「改了没生效」先查这里。

| 你想做的事 | 改哪里 | 执行什么 | 容器要重启吗 |
|---|---|---|---|
| 换局域网 IP 或端口 | `.env` 的 `HOST_IP` / `*_PORT` | `render.py` → `docker compose up -d` | 要（端口变了必须重建） |
| 换访问密钥 `SECRET` | `.env` 的 `SECRET` | `render.py` → `docker restart mihomo` | **必须重启**，热重载不生效 |
| 换订阅地址 | `.env` 的 `SUB_URL` | `render.py` → 重写 crontab | 不用 |
| 升级 mihomo 内核 | `.env` 的 `MIHOMO_IMAGE` | `docker compose pull` → `up -d` → `render.py` | 重建即重启 |
| 升级面板 UI | 覆盖 `data/mihomo/ui/` | `python3 scripts/inject_guide_entry.py` | 不用 |
| 只刷新一次订阅 | 什么都不用改 | `python3 scripts/update_sub.py` | 自动热重载 |
| 检查配置有没有被人手改坏 | 无 | `python3 scripts/render.py --check` | 不用，只读不写 |

**一句话记法**：动 `.env` → 先 `render.py` 再管容器；动 `data/mihomo/ui/` → 只需 `inject_guide_entry.py`。

---

## 2. 先判断你属于哪种情况

| 你的现状 | 走哪一节 |
|---|---|
| 这台机器上**没有**任何 mihomo，想从头装一套 | 第 3 节「情况 A：从零部署」 |
| 这台机器上**已经在跑** mihomo（手动配的、老的 compose、ShellCrash 之类），想换成本项目管理 | 第 5 节「情况 B：接管既有部署」 |
| 已经装好了，只是想改配置 / 升级 / 换订阅 | 第 1 节表格 + 第 7 节「日常维护」 |

> 情况 A 和 B 的区别只有一点：**`config.yaml` 是模板生成的，还是沿用你原有的**。B 的价值在于不丢节点和规则。

---

## 3. 情况 A：从零部署

### 3.1 前提条件：先自查三条命令

```bash
docker --version           # 期望：Docker version 20.x 或更高
docker compose version     # 期望：Docker Compose version v2.x（注意是 compose 子命令，不是 docker-compose）
python3 --version          # 期望：Python 3.6 或更高
```

三条都通过再往下走。逐条说明：

- **Docker Engine**：容器运行时，没有它一切免谈。
- **docker compose v2**：本项目用的是 `docker compose`（空格）而不是老的 `docker-compose`（连字符）。如果你只有老版本，`install.sh` 会在依赖检查阶段直接报错退出。
- **python3.6+**：所有脚本只用标准库，**不需要 pip install 任何东西**。这是刻意设计——离线环境和国内网络下不卡在装包上。
- **openssl**：`install.sh` 用它生成密钥（`openssl rand -hex 16`）。绝大多数系统自带。
- **docker 权限**：如果你的账号不在 `docker` 组，所有 `docker` 命令都要加 `sudo`。判断方法：`docker ps` 不报 `permission denied` 就是有权限。

### 3.2 第 1 步：拿到项目代码

```bash
git clone https://github.com/233fun/mihomo-lan-gateway.git mihomo-lan-gateway
cd mihomo-lan-gateway
chmod +x scripts/install.sh
```

`chmod +x` 不能省，否则会报 `Permission denied`。

此时目录里**没有** `.env`（只有 `.env.example`），也**没有** `data/`。这两个都是后面才生成的。

### 3.3 第 2 步：写 `.env`

```bash
cp .env.example .env
```

`.env` 是整个项目**唯一**的配置事实源。所有 IP、端口、密钥、镜像版本都从这里出，任何模板里都不硬编码。**只有 3 项必须改**，其余保持默认即可：

| 变量 | 默认值 | 必须改的原因 | 怎么填 |
|---|---|---|---|
| `HOST_IP` | `10.0.1.5` | 这是示例值，不是你的机器 | 填本机局域网 IP，如 `192.168.1.10`。查法：`ip addr` 或 `ipconfig` |
| `LAN_CIDR` | `10.0.1.0/24` | 同上 | 与 HOST_IP 同网段，如 `192.168.1.0/24` |
| `SECRET` | 空 | 空着也行，`install.sh` 会自动生成 | 想自己指定就填一串随机十六进制；不想管就留空 |

填错 `HOST_IP` 的后果是：面板和手册里印的地址是错的，自己从别的设备打不开，但 `curl 127.0.0.1:9090` 又正常——很容易误判成"服务没起来"。所以第一次务必核对。

`SUB_URL`（机场订阅地址）可以先留空。留空时项目只做本地配置和面板，不跑订阅自动化；后续想开订阅，填上地址再重跑 `install.sh --with-cron` 即可。

### 3.4 第 3 步：放入面板静态文件（最容易被漏掉）

**这一步不做，装完打开面板会是 404 或空白页。** 因为项目本身不打包面板静态文件——所有面板都是独立发布的前端资源，需要你自己放进去。

#### 面板怎么选：三款主流的兼容性

项目只约定「静态文件放进 `data/mihomo/ui/`」这一件事，不绑定任何面板。以下三款都能用，差别在 **Mihomo 新特性的覆盖度**：

| 面板 | 维护方 | 兼容性 | 说明 |
|---|---|---|---|
| **metacubexd** | MetaCubeX 组织（与 mihomo 内核同一批维护者） | ✅ 完整 | 事实上的官方面板。Mihomo 全部特性支持到位：Rule Provider 状态、relay / dialer-proxy 策略组、DNS 查询日志与缓存状态、连接深度详情 |
| **zashboard** | 社区作者 Zephyruso（个人项目，非官方） | ✅ 完整 | 专为 Mihomo 设计的新生代面板。UI 更现代，支持多实例管理、历史延迟趋势图、PWA 安装、多语言，移动端适配最好 |
| **yacd** | 社区老牌项目 | ⚠️ 基本可用 | 面向原版 Clash 设计，对 Mihomo 新增能力只做部分兼容：Rule Provider、DNS 日志、规则测试等功能看不到或不可用 |

> 澄清一个容易传错的点：严格意义上的**官方面板是 metacubexd**（由 MetaCubeX 维护，就是 mihomo 内核那个组织）；**zashboard 不是官方**，是社区个人作品，但它的目标内核就是 Mihomo，所以特性覆盖同样完整。

**为什么它们都能直接换**：所有面板走的都是同一套 Clash RESTful API（`/proxies`、`/configs`、`/connections`、`/rules`、`/logs`…），本项目把这个 API 通过 nginx 反代到 9090 统一出口，所以换面板只换前端文件，后端一行都不用改。

**换面板的完整操作**：

```bash
# 1) 清掉旧面板静态文件（保留 guide.html，它是本项目生成的）
find data/mihomo/ui -maxdepth 1 -type f ! -name 'guide.html' -delete
rm -rf data/mihomo/ui/assets      # 视面板产物目录而定
# 2) 放入新面板
unzip -o dist.zip -d data/mihomo/ui
# 3) 重新注入「使用手册」入口
python3 scripts/inject_guide_entry.py
```

**放完第一次打开，面板要填两个值**（在「设置 → 后端 / Backend」里）：

- **主机 / API 地址**：`<HOST_IP>:<PANEL_PORT>`，如 `192.168.1.10:9090`。**必须是经 nginx 的这个地址**，不要填 `127.0.0.1:9091`——后者只绑本机，从其他设备访问不到。
- **密钥**：`.env` 里的 `SECRET`（`grep '^SECRET=' .env` 查看）。

填错的典型表现是面板一直转圈或报 401/连接失败。

zashboard 的下载示例：

```bash
mkdir -p data/mihomo/ui
# 下载 dist.zip（GitHub 直连慢时，在 URL 前拼一个加速前缀，如 https://ghfast.top/）
cd /tmp
curl -L -o dist.zip 'https://github.com/Zephyruso/zashboard/releases/latest/download/dist.zip'
unzip -o dist.zip -d /path/to/mihomo-lan-gateway/data/mihomo/ui
```

放完检查：`ls data/mihomo/ui/index.html` 存在即正确。

> 若 Release 下载地址已变更，以面板官方仓库说明为准；也可以在浏览器手动下载 `dist.zip`，再用 SFTP 上传解压到 `data/mihomo/ui/`。

**顺序很关键**：`install.sh` 会在这个目录里注入「使用手册」悬浮按钮。如果你先跑 `install.sh` 再放 UI，入口注入会被跳过（脚本会提示），装完后必须补一次：

```bash
python3 scripts/inject_guide_entry.py
```

### 3.5 第 4 步：跑 install.sh

```bash
./scripts/install.sh              # 部署并启动
./scripts/install.sh --with-cron  # 部署并启动，同时写入订阅自动更新计划任务
./scripts/install.sh --no-up      # 只渲染配置，不启动容器（适合先检查、后启动）
```

`--with-cron` 只有在你填了 `SUB_URL` 时才有意义；`SUB_URL` 为空还加这个参数，等于给 cron 排一个空跑的任务。

脚本内部严格按这 6 步执行，任一步失败就中断退出（已写入的文件不会回滚，`.env` 会留着）：

| 步骤 | 脚本实际做什么 | 失败时你会看到 |
|---|---|---|
| 1. 依赖检查 | 依次检查 `python3`、`openssl`、`docker`、`docker compose`，以及 Python 版本 ≥3.6 | 明确报出缺哪个命令 |
| 2. 准备 `.env` | 不存在则从 `.env.example` 复制；`SECRET` 为空则用 `openssl rand -hex 16` 生成 32 位十六进制并打印 | 无（openssl 缺失在第 1 步就拦下） |
| 3. 渲染运行期文件 | 建 `data/mihomo/`、`data/mihomo/ui/`；生成 `config.yaml` 与 `guide.html` | 模板占位符解析失败会报错（说明 `.env` 缺必填项） |
| 4. 注入手册入口 | 在 `ui/index.html` 里插入「使用手册」悬浮按钮，并处理 PWA 预缓存 | 目录里没有 `index.html` 时**跳过并提示**，不算失败 |
| 5. 启动容器 | `docker compose up -d`，然后每秒检查一次容器状态，最长等 30 秒 | 30 秒没进入 running 就中断，需看 `docker logs mihomo` |
| 6. 写 crontab | 仅 `--with-cron` 时执行：每 `SUB_INTERVAL_HOURS` 小时用 `flock` 跑一次 `update_sub.py` | 无 crontab 命令时提示 |

跑完后脚本会打印四个地址，**请把密钥那行记下来**：

```
面板地址  http://<HOST_IP>:<PANEL_PORT>
代理地址  <HOST_IP>:<MIXED_PORT>（HTTP / SOCKS5 同端口）
控制器    http://127.0.0.1:<API_PORT>（仅本机）
访问密钥  <32 位十六进制>
手册直链  http://<HOST_IP>:<PANEL_PORT>/guide.html
```

### 3.6 第 5 步：验收

新装完不要只看"容器起来了"，按第 6 节的验收清单逐条过一遍。容器 running 但配置没生效，是这个项目最典型的假成功。

---

## 4. 密钥（SECRET）到底是什么

这是所有新人最容易误解的一个东西，单独说清。

**它是什么**：mihomo 控制器 REST API 的连接凭据。浏览器打开面板时，前端拿这串密钥去调 `127.0.0.1:9091` 的 API，mihomo 校验通过才返回数据。

**它不是什么**：
- 不是机场订阅密钥（订阅地址在 `SUB_URL`，两者无关）
- 不是系统登录密码
- 不是 mihomo 内核的授权码（mihomo 免费开源，没有授权码）

**它怎么来的**：`SECRET` 留空时，`install.sh` 执行 `openssl rand -hex 16`，得到 32 位十六进制随机串（128 位熵），写进 `.env` 并打印出来。你可以填自己的值，但不要用短密码——面板一旦暴露在局域网，弱密钥等于没密钥。

**它出现在三处，必须一致**：

1. `data/mihomo/config.yaml` 的 `secret:` 字段——mihomo 启动时读进内存，之后用它校验每个请求
2. `scripts/update_sub.py` 请求控制器时带的 `Authorization: Bearer <SECRET>` 头——订阅脚本靠它调 API 触发热重载
3. 面板前端保存的 API 密钥（浏览器 localStorage）——你打开面板时填进去的那串

补充一个容易搞错的点：**nginx 不做鉴权**。它只在反代到控制器时原样透传 `Authorization` 头（`proxy_set_header Authorization $http_authorization`）。所以你看到的 401 是 mihomo 返回的，nginx 只是把请求转了过去。结论：面板报 401 时永远去查 mihomo 的 `secret` 与前端填的值，跟 nginx 没关系。

只要这三处来源都是同一个 `.env`，就不会错。**唯一会错的情况**：你手改了 `config.yaml` 里的 `secret`，但 `.env` 没改——下次 `render.py` 会把它改回来，然后你浏览器里存的旧密钥就失效了。

**怎么查看当前密钥**：

```bash
grep '^SECRET=' .env
```

**怎么更换**：

```bash
# 1) 生成新密钥
NEW=$(openssl rand -hex 16)
# 2) 写回 .env（把 SECRET= 那行替换掉）
sed -i "s/^SECRET=.*/SECRET=$NEW/" .env
# 3) 渲染到 config.yaml
python3 scripts/render.py
# 4) 必须重启 mihomo —— secret 只在启动时读取，热重载不生效
docker restart mihomo
```

改完要去面板「设置 → 后端」重新填一次密钥，否则前端还在用旧的。

**权限建议**：`.env` 里有密钥，默认权限往往是 644（同机其他用户可读），建议收紧：

```bash
chmod 600 .env
```

**别提交到版本库**：`.gitignore` 已包含 `.env` 与 `data/`，请勿手动 `git add -f`。

---

## 5. 情况 B：接管既有部署

适用于已经跑着 mihomo + nginx 面板、想直接换成本项目管理、但不希望重新配节点的情况。

以旧目录 `/vol1/docker/mihomo`、新目录 `/vol1/docker/mihomo-gateway` 为例（换成你自己的路径）。

**第 1 步：备份旧目录。** 后面要删容器、改文件，先留退路。

```bash
sudo cp -a /vol1/docker/mihomo /vol1/docker/mihomo.bak.$(date +%Y%m%d)
```

**第 2 步：把旧配置搬进新项目的 data 目录。** 注意目标是 `data/mihomo/`（容器把宿主机这个目录挂成 `/root/.config/mihomo`），不是项目根。

```bash
sudo mkdir -p /vol1/docker/mihomo-gateway/data/mihomo
sudo cp -a /vol1/docker/mihomo/config/. /vol1/docker/mihomo-gateway/data/mihomo/
sudo chown -R "$USER" /vol1/docker/mihomo-gateway
```

`chown` 那句别省，否则后续 `render.py` 写 `config.yaml` 会 permission denied。

**第 3 步：准备 `.env`，然后先做只读检查。** `--check` 只比对、不写盘，能提前告诉你哪些受管键和 `.env` 不一致。

```bash
cd /vol1/docker/mihomo-gateway
cp .env.example .env
vi .env                      # 至少改 HOST_IP / LAN_CIDR，SECRET 填成旧配置里那个
python3 scripts/render.py --check
```

期望输出是「配置文件 一致」或列出待改的键。若提示 `secret` 不一致，说明 `.env` 里的 SECRET 和旧 `config.yaml` 里的不一样——**这时必须让它们统一**，否则面板会 401。

**第 4 步：删旧容器、起新容器。**

```bash
export HOME=/root
sudo docker rm -f mihomo nginx-ui
sudo docker compose up -d
```

两句都有讲究：

- `export HOME=/root` **不能省**。某些系统（如 fnOS）的登录用户没有 home 目录，compose 取不到工作目录会**静默退出**，看起来像什么都没发生。
- 先 `docker rm -f`：旧 compose 起的同名容器（`mihomo`、`nginx-ui`）不删掉，新 compose 会因容器名冲突起不来。

**第 5 步：让配置真正落地。**

```bash
python3 scripts/render.py                    # 把受管键按 .env 校正写入
python3 scripts/inject_guide_entry.py        # 注入手册入口
crontab -l                                   # 看订阅任务，把 update_sub.py 路径改成新目录
```

`render.py` 对已存在的 `config.yaml` **只做顶层受管键的原位替换**，节点列表、策略组、规则、注释全部原样保留。这就是接管方案不丢配置的原因。

**第 6 步：验收。** 按第 6 节清单逐条过。

旧目录确认无误后可自行删除；`mihomo.bak.*` 建议留到下次面板或内核升级之后，确认新部署没有回滚需求再删。

---

## 6. 验收清单（装完必过）

逐条执行，**每一条都要看到期望结果**才算部署成功。

| # | 命令 | 期望结果 | 不符时先看 |
|---|---|---|---|
| 1 | `docker ps --format '{{.Names}}\t{{.Status}}'` | `mihomo`、`nginx-ui` 都是 Up | `docker logs mihomo` |
| 2 | `curl -o /dev/null -w '%{http_code}' http://127.0.0.1:9090/` | `200`（面板首页） | 面板静态文件是否放进了 `data/mihomo/ui/` |
| 3 | `curl -o /dev/null -w '%{http_code}' http://127.0.0.1:9090/guide.html` | `200`（接入手册） | 是否执行过 `render.py` |
| 4 | `curl -o /dev/null -w '%{http_code}' http://127.0.0.1:9091/version` | `401`（无密钥被拒，**这是对的**） | 返回 200 说明密钥没生效，`.env` 的 SECRET 可能为空 |
| 5 | `curl -H "Authorization: Bearer $(grep '^SECRET=' .env \| cut -d= -f2)" http://127.0.0.1:9091/version` | `200` + 版本号 | 密钥四处是否一致 |
| 6 | `curl -x http://127.0.0.1:7890 -o /dev/null -w '%{http_code}' https://www.gstatic.com/generate_204` | `204`（代理通） | `SUB_URL` 没配或节点不可用 |
| 7 | `python3 scripts/render.py --check` | 两行都是「一致」 | 有人手改了 `config.yaml` 的受管键 |
| 8 | 手机连同一局域网，浏览器打开 `http://<HOST_IP>:9090` | 面板能开、能保存后端设置 | 防火墙是否放行 9090/7890 |

第 4 条最容易误判：**`/version` 不带密钥返回 401 是正确状态**，代表鉴权在工作。返回 200 才要警惕。

---

## 7. 日常维护

**改端口或换 IP**

```bash
vi .env                       # 改 HOST_IP / MIXED_PORT / PANEL_PORT
python3 scripts/render.py     # 手册与 nginx 配置同步更新（无需改模板）
docker compose up -d          # 端口变更必须重建容器
```

**升级 mihomo 内核**

```bash
vi .env                                # 改 MIHOMO_IMAGE（如 metacubex/mihomo:v1.19.34）与 MIHOMO_VERSION
docker compose pull
docker compose up -d
python3 scripts/render.py              # 手册页脚版本号同步
```

**升级面板 UI**

覆盖 `data/mihomo/ui/` 后必须重跑注入——面板升级会重写 `index.html` 和 `sw.js`，「使用手册」入口会丢：

```bash
python3 scripts/inject_guide_entry.py
```

**只更新订阅**（不用等 cron）

```bash
python3 scripts/update_sub.py              # 拉订阅 → 校验 → 备份 → 写盘 → 热重载，失败自动回滚
python3 scripts/update_sub.py --dry-run    # 只拉取和校验，不写盘
```

订阅更新时脚本会强制重写这 8 个受管键，防止面板里手改导致配置漂移：
`mixed-port`、`allow-lan`、`bind-address`、`external-controller`、`external-ui`、`secret`、`mode`、`log-level`。

**检查配置是否漂移**

```bash
python3 scripts/render.py --check
```

**停掉整套服务（保留数据）**

```bash
docker compose down
```

---

## 8. 出问题先看这里

| 现象 | 最可能的原因 | 处理 |
|---|---|---|
| 面板 404 或空白 | `data/mihomo/ui/` 是空目录 | 放入面板静态文件后重跑 `inject_guide_entry.py` |
| `nginx-ui` 无限重启 | 镜像自带 `conf.d/default.conf` 占了 80 端口 | 模板必须叫 `default.conf.template`（覆盖自带那份），不能叫别的名字 |
| `compose up` 一闪就退、什么都不发生 | 登录用户没有 home 目录 | 先 `export HOME=/root` |
| `compose up` 报容器名冲突 | 旧 compose 的同名容器还在 | `docker rm -f mihomo nginx-ui` 后重试 |
| 面板能开但保存设置报 401 | `.env` 的 SECRET 与 `config.yaml` 的 `secret` 不一致 | `render.py` → `docker restart mihomo` → 面板重填密钥 |
| 改了端口/密钥没生效 | 只跑了 `render.py` 没重启容器 | `secret` 和 `external-ui` 必须重启；端口变更必须 `up -d` |
| 订阅拉取超时 | 订阅域名需要走代理 | `.env` 的 `SUB_FETCH_PROXY=auto`（默认，走本机 7890） |
| 手动编辑的配置被改回去了 | 那几项是受管键 | 改 `.env`，不要改 `config.yaml` |

更多报错见 `docs/troubleshooting.md`，架构细节见 `docs/architecture.md`。

---

## 9. 目录结构：每个文件干什么

| 路径 | 作用 | 属于哪一层 |
|---|---|---|
| `.env.example` | 配置模板，含全部可配项与注释。复制成 `.env` 使用 | 项目 |
| `.env` | **唯一配置事实源**，不入库 | 项目（你创建） |
| `docker-compose.yml` | 定义 `mihomo` 与 `nginx-ui` 两个容器：镜像、host 网络、挂载、依赖关系 | 项目 |
| `config/mihomo/config.yaml.tpl` | mihomo 配置模板，首次渲染时生成 `data/mihomo/config.yaml` | 项目 |
| `config/nginx/templates/default.conf.template` | nginx 站点模板。**文件名不能改**，必须叫 `default.conf.template` 才能覆盖镜像自带的默认站点 | 项目 |
| `config/nginx/00-map.conf` | nginx 的 `map` 指令配置（WebSocket/SSE 相关变量） | 项目 |
| `web/guide.html.tpl` | 客户端接入手册模板，渲染成 `data/mihomo/ui/guide.html` | 项目 |
| `scripts/common.py` | 公共库：读 `.env`、渲染占位符、受管键同步、备份、调 API、拉订阅 | 项目 |
| `scripts/render.py` | 统一渲染器，产出 `config.yaml` 与 `guide.html`，并触发热重载 | 项目 |
| `scripts/update_sub.py` | 订阅更新：拉取 → 校验（≥50KB 且含 proxies/proxy-groups/rules）→ 备份 → 写盘 → 热重载，失败回滚 | 项目 |
| `scripts/inject_guide_entry.py` | 在面板 `index.html` 注入「使用手册」悬浮按钮 + PWA 预缓存 | 项目 |
| `scripts/install.sh` | 一键部署：依赖检查 → 备 `.env` → 渲染 → 注入 → 起容器 → 写 cron | 项目 |
| `docs/architecture.md` | 架构与数据流说明 | 项目 |
| `docs/troubleshooting.md` | 故障手册，含迁移时的高频报错 | 项目 |
| `data/mihomo/config.yaml` | 实际生效的 mihomo 配置，被渲染/被订阅脚本改写 | 运行期（生成） |
| `data/mihomo/ui/` | 面板静态文件 + `guide.html` | 运行期（生成 + 你放） |
| `data/mihomo/ui/guide.html` | 渲染出的接入手册页面 | 运行期（生成） |

判据很简单：`data/` 之外都是可版本管理的代码，`data/` 之内都是「机器上的真实状态」，迁移和备份只认 `data/`。

---

## 10. 配置项全表

| 变量 | 必填 | 默认 | 说明 |
|---|---|---|---|
| `HOST_IP` | 是 | 10.0.1.5（示例） | 局域网成员访问本机的地址，面板与手册中显示的地址 |
| `LAN_CIDR` | 否 | 10.0.1.0/24 | 局域网网段，用于手册中的同网段提示 |
| `MIXED_PORT` | 是 | 7890 | 混合代理端口，HTTP 与 SOCKS5 共用 |
| `PANEL_PORT` | 是 | 9090 | nginx 网关端口，面板与手册都在这 |
| `API_PORT` | 是 | 9091 | mihomo 控制器 REST API，只绑 127.0.0.1 |
| `SECRET` | 是 | 空（自动生成） | 面板/API 密钥，留空由 `install.sh` 生成，详见第 4 节 |
| `PLATFORM` | 否 | fnOS | 平台名，仅影响手册文案（fnOS/Debian/OpenWrt…） |
| `MIHOMO_IMAGE` | 否 | metacubex/mihomo:latest | 内核镜像；需要锁版本时写 `metacubex/mihomo:v1.19.34` |
| `MIHOMO_VERSION` | 否 | v1.19.34 | 仅用于手册页脚展示，升级后记得同步 |
| `NGINX_IMAGE` | 否 | nginx:alpine | 网关镜像；可自行 pin，如 `nginx:1.27-alpine` |
| `MODE` | 否 | rule | 分流模式：`rule` / `global` / `direct` |
| `LOG_LEVEL` | 否 | info | 日志级别 |
| `TZ` | 否 | Asia/Shanghai | 容器时区 |
| `SUB_URL` | 否 | 空 | 机场订阅地址；留空则跳过订阅自动化 |
| `SUB_INTERVAL_HOURS` | 否 | 6 | 订阅刷新间隔，用于生成 crontab |
| `SUB_FETCH_PROXY` | 否 | auto | `auto` 走本机代理拉订阅，`off` 直连 |
| `DATA_DIR` | 否 | ./data | 运行期数据根目录，可写绝对路径 |

---

## 11. 已知限制

- **必须用 host 网络**：mihomo 与 nginx 都是 `network_mode: host`，控制器与代理端口都依赖宿主网络栈。改成桥接需要自行调整控制器监听地址与端口映射。
- **`secret` 与 `external-ui` 只在启动时读取**：改这两项必须 `docker restart mihomo`，`PUT /configs?force=true` 热重载对它们无效；其余受管键热重载即可。
- **手动代理方案，不做透明代理/TUN**：本项目提供的是"客户端显式指向 7890"的用法。要做全网关接管或 TUN，请自行开启 tun 或调整网络部署。
- **手册内容部分依赖平台**：`PLATFORM` 与 `MIHOMO_VERSION` 只影响页脚与地址；各客户端的具体步骤文字可能需按实际系统版本微调。
- **面板静态文件不随项目分发**：需自行获取面板（metacubexd / zashboard / yacd 均可，兼容性见第 3.4 节）放入 `data/mihomo/ui/`。原因是面板是可替换的前端、迭代节奏与内核脱钩，且第三方前端进发行包会带来体积与供应链责任。

---

## 12. 术语表

| 词 | 含义 |
|---|---|
| **受管键** | `config.yaml` 顶层序的 8 个键，永远以 `.env` 为准，会被 `render.py` 和 `update_sub.py` 强制改写：mixed-port / allow-lan / bind-address / external-controller / external-ui / secret / mode / log-level |
| **渲染** | 把 `.env` 的值填进模板占位符 `{{VAR}}`，生成最终的 `config.yaml` 与 `guide.html` |
| **热重载** | 调 `PUT /configs?force=true` 让 mihomo 重新读配置，不重启进程。对 `secret`、`external-ui` 无效 |
| **漂移** | 别人手改了 `config.yaml` 的受管键，导致与 `.env` 不一致的状态。用 `render.py --check` 检测 |
| **接管** | 不重新配置节点，只把既有 `config.yaml` 搬进本项目 `data/` 目录，由 `.env` 校正受管键 |
| **host 网络** | 容器直接使用宿主机网络栈，没有独立 IP，端口即宿主端口 |
| **面板** | 指 zashboard / metacubexd / yacd 这类 Web 前端，只负责显示和操作，本身不代理流量；换成任何一款都不影响 mihomo 内核行为 |

---

## License

MIT

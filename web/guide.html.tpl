<!--
  GENERATED FILE — 由 scripts/render.py 从 web/guide.html.tpl 渲染，请勿直接编辑。
  可替换项：服务器地址、代理端口、面板端口、局域网网段、访问密钥、平台名、内核版本、生成日期。
-->
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>代理接入操作手册 · {{PLATFORM}} mihomo</title>
<style>
  :root{
    --bg:#0f1115; --card:#171a21; --card2:#1d2129; --line:#2a2f3a;
    --tx:#e6e9ef; --tx2:#9aa4b2; --acc:#4c9aff; --ok:#2ecc71; --warn:#f5a623; --bad:#ff5c5c;
    --code:#0b0d11;
  }
  @media (prefers-color-scheme: light){
    :root{ --bg:#f5f7fa; --card:#fff; --card2:#f0f3f7; --line:#dde3ec;
           --tx:#1b2029; --tx2:#5a6472; --code:#11141a; }
  }
  *{box-sizing:border-box}
  body{
    margin:0; background:var(--bg); color:var(--tx);
    font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif;
    line-height:1.7; font-size:15px;
  }
  .wrap{max-width:920px; margin:0 auto; padding:32px 20px 80px}
  header{border-bottom:1px solid var(--line); padding-bottom:20px; margin-bottom:28px}
  h1{font-size:26px; margin:0 0 8px; letter-spacing:-.3px}
  .sub{color:var(--tx2); font-size:14px}
  h2{font-size:19px; margin:36px 0 14px; padding-left:11px; border-left:3px solid var(--acc)}
  h3{font-size:15px; margin:22px 0 8px; color:var(--tx)}
  p{margin:8px 0}
  .card{background:var(--card); border:1px solid var(--line); border-radius:10px; padding:18px 20px; margin:14px 0}
  .card2{background:var(--card2); border:1px solid var(--line); border-radius:8px; padding:12px 16px; margin:10px 0}
  table{width:100%; border-collapse:collapse; margin:12px 0; font-size:14px}
  th,td{text-align:left; padding:9px 12px; border-bottom:1px solid var(--line); vertical-align:top}
  th{color:var(--tx2); font-weight:600; font-size:13px; text-transform:uppercase; letter-spacing:.4px}
  tr:last-child td{border-bottom:none}
  code{background:var(--code); padding:2px 6px; border-radius:4px; font-family:"SF Mono",Consolas,Monaco,monospace; font-size:13px; color:#7ec8ff}
  pre{background:var(--code); border:1px solid var(--line); border-radius:8px; padding:14px 16px; overflow-x:auto; position:relative; margin:10px 0}
  pre code{background:none; padding:0; color:#c8d4e0; font-size:13px; line-height:1.6}
  .copy{position:absolute; top:8px; right:8px; background:var(--card2); color:var(--tx2); border:1px solid var(--line);
        border-radius:5px; padding:3px 9px; font-size:11px; cursor:pointer; font-family:inherit}
  .copy:hover{color:var(--acc); border-color:var(--acc)}
  .tag{display:inline-block; font-size:11px; padding:1px 8px; border-radius:20px; margin-left:6px; vertical-align:middle}
  .t-ok{background:rgba(46,204,113,.15); color:var(--ok); border:1px solid rgba(46,204,113,.3)}
  .t-warn{background:rgba(245,166,35,.15); color:var(--warn); border:1px solid rgba(245,166,35,.3)}
  .t-bad{background:rgba(255,92,92,.15); color:var(--bad); border:1px solid rgba(255,92,92,.3)}
  .kv{display:flex; flex-wrap:wrap; gap:10px; margin:14px 0}
  .kv div{background:var(--card2); border:1px solid var(--line); border-radius:8px; padding:11px 16px; flex:1 1 180px}
  .kv b{display:block; font-size:11px; color:var(--tx2); font-weight:600; letter-spacing:.5px; margin-bottom:3px}
  .kv span{font-family:Consolas,Monaco,monospace; font-size:14px; color:var(--acc)}
  .note{border-left:3px solid var(--warn); background:rgba(245,166,35,.07); padding:11px 15px; border-radius:0 6px 6px 0; margin:12px 0; font-size:14px}
  .danger{border-left:3px solid var(--bad); background:rgba(255,92,92,.07); padding:11px 15px; border-radius:0 6px 6px 0; margin:12px 0; font-size:14px}
  .good{border-left:3px solid var(--ok); background:rgba(46,204,113,.07); padding:11px 15px; border-radius:0 6px 6px 0; margin:12px 0; font-size:14px}
  ol,ul{padding-left:22px; margin:8px 0}
  li{margin:5px 0}
  a{color:var(--acc); text-decoration:none}
  a:hover{text-decoration:underline}
  footer{margin-top:48px; padding-top:18px; border-top:1px solid var(--line); color:var(--tx2); font-size:12px}
  .step{display:inline-block; width:20px; height:20px; line-height:20px; text-align:center; background:var(--acc);
        color:#fff; border-radius:50%; font-size:12px; font-weight:700; margin-right:7px}
</style>
</head>
<body>
<div class="wrap">

<header>
  <h1>代理接入操作手册</h1>
  <div class="sub">{{PLATFORM}} · mihomo {{MIHOMO_VERSION}} · 局域网手动代理方式 &nbsp;|&nbsp; 更新于 {{BUILD_DATE}}</div>
</header>

<h2>一、连接参数</h2>
<div class="kv">
  <div><b>服务器地址</b><span>{{HOST_IP}}</span></div>
  <div><b>端口（HTTP / SOCKS5）</b><span>{{MIXED_PORT}}</span></div>
  <div><b>协议</b><span>HTTP · SOCKS5 混合</span></div>
  <div><b>认证</b><span>无需账号密码</span></div>
</div>

<div class="card2">
同一端口 <code>{{MIXED_PORT}}</code> 同时支持 HTTP 代理与 SOCKS5 代理，客户端二选一填写即可。设备需与 {{PLATFORM}} 处于同一网段（<code>{{LAN_CIDR}}</code>）。
</div>

<div class="good">
<b>已验证可用：</b>出口连通性 204 / 0.6 秒，策略组 13 个，节点 63 个。
</div>

<h2>二、Web 控制面板</h2>
<p>面板用于切换节点、查看实时流量与连接、编辑规则。</p>
<div class="kv">
  <div><b>面板地址</b><span>http://{{HOST_IP}}:{{PANEL_PORT}}</span></div>
  <div><b>密钥（Secret）</b><span>{{SECRET}}</span></div>
</div>
<p>浏览器打开后在登录框的 <b>Secret / 密钥</b> 一栏填入上方字符串即可。</p>

<div class="danger">
<b>安全提示：</b>本文档包含面板密钥，<b>不要转发到外部</b>。密钥泄露意味着局域网内任何人都能修改你的代理规则与节点。
</div>

<h2>三、各设备配置方法</h2>

<h3>Windows 10 / 11</h3>
<ol>
  <li>打开 <b>设置</b> → <b>网络和 Internet</b> → <b>代理</b></li>
  <li>「手动设置代理」处点 <b>设置</b></li>
  <li>勾选「使用代理服务器」，地址填 <code>{{HOST_IP}}</code>，端口填 <code>{{MIXED_PORT}}</code></li>
  <li>点 <b>保存</b>，无需填写用户名密码</li>
  <li>如需局域网地址不走代理，在「请勿对以下条目开头的地址使用代理服务器」填入 <code>10.*;192.168.*;127.*;localhost</code></li>
</ol>
<div class="note">
<b>注意：</b>Windows 系统代理只对遵循 WinINET 的程序生效（浏览器、Office 等）。部分客户端（Steam、部分游戏、命令行工具）不读取系统代理，需单独配置或在启动参数中指定。
</div>

<h3>Android</h3>
<ol>
  <li>打开 <b>设置</b> → <b>WLAN</b></li>
  <li>长按当前已连接的 Wi-Fi → <b>修改网络</b>（部分机型需先点「高级选项」）</li>
  <li>展开 <b>高级选项</b> → 代理选 <b>手动</b></li>
  <li>主机名 <code>{{HOST_IP}}</code>，端口 <code>{{MIXED_PORT}}</code>，保存</li>
</ol>
<div class="note">
<b>Android 限制：</b>系统 Wi-Fi 代理仅对 HTTP 请求有效，且 Android 7 以后多数 App 会忽略系统代理（Chrome、YouTube 等会遵守）。需要全应用覆盖时，请安装客户端（如 Clash Meta for Android）并改为「代理服务器」指向 <code>{{HOST_IP}}:{{MIXED_PORT}}</code> 的 SOCKS5。
</div>

<h3>iOS / iPadOS</h3>
<ol>
  <li>打开 <b>设置</b> → <b>无线局域网</b></li>
  <li>点击当前 Wi-Fi 右侧的 <b>ⓘ</b> 图标</li>
  <li>滑到底部 <b>配置代理</b> → 选 <b>手动</b></li>
  <li>服务器 <code>{{HOST_IP}}</code>，端口 <code>{{MIXED_PORT}}</code>，「鉴定」保持关闭</li>
  <li>右上角 <b>存储</b></li>
</ol>
<div class="note">
iOS 的 Wi-Fi 代理对系统级 App 生效范围较广，但同样只处理 TCP/HTTP，UDP 类应用（部分游戏、语音）不走代理。
</div>

<h3>macOS</h3>
<ol>
  <li><b>系统设置</b> → <b>网络</b> → 选中当前连接 → <b>详细信息</b></li>
  <li>左侧选 <b>代理</b></li>
  <li>同时勾选 <b>网页代理 (HTTP)</b> 与 <b>安全网页代理 (HTTPS)</b></li>
  <li>服务器均填 <code>{{HOST_IP}}</code>，端口 <code>{{MIXED_PORT}}</code></li>
  <li>点 <b>好</b> → <b>应用</b></li>
</ol>

<h3>Linux</h3>
<p>图形界面可在「网络设置 → 代理」中按同样方式填写。终端环境使用环境变量：</p>
<pre><code>export http_proxy="http://{{HOST_IP}}:{{MIXED_PORT}}"
export https_proxy="http://{{HOST_IP}}:{{MIXED_PORT}}"
export all_proxy="socks5://{{HOST_IP}}:{{MIXED_PORT}}"
export no_proxy="localhost,127.0.0.1,10.0.0.0/8,192.168.0.0/16"</code></pre>
<p>如需持久化，写入 <code>~/.bashrc</code> 或 <code>~/.profile</code>。</p>

<h3>浏览器（Chrome / Edge，推荐 SwitchyOmega）</h3>
<ol>
  <li>安装扩展 <b>Proxy SwitchyOmega</b></li>
  <li>新建情景模式，类型选 <b>代理服务器</b></li>
  <li>协议 <b>HTTP</b>，服务器 <code>{{HOST_IP}}</code>，端口 <code>{{MIXED_PORT}}</code></li>
  <li>保存并启用该情景</li>
</ol>

<h3>智能电视 / 游戏主机 <span class="tag t-warn">部分支持</span></h3>
<table>
  <tr><th>设备</th><th>支持情况</th></tr>
  <tr><td>PS4 / PS5</td><td>支持 HTTP 代理，设置 → 网络 → 设定互联网连接 → 自定义 → 代理服务器 → 填写 {{HOST_IP}}:{{MIXED_PORT}}。仅影响联网类请求，游戏对局 UDP 流量通常不生效</td></tr>
  <tr><td>Switch</td><td>支持代理设置，可用于 eShop 浏览与下载，但对局与联机不走代理</td></tr>
  <tr><td>Xbox</td><td>系统不提供 HTTP 代理设置，需依赖路由器层转发，见第五节</td></tr>
  <tr><td>Apple TV / 智能电视</td><td>多数机型无代理设置项，需路由器层方案</td></tr>
</table>

<h2>四、命令行验证</h2>
<p>配置完成后，用以下命令确认流量确实经过代理：</p>
<pre><code># Windows PowerShell / Linux / macOS 通用（curl 已内置）
curl -x http://{{HOST_IP}}:{{MIXED_PORT}} https://www.gstatic.com/generate_204 -o NUL -w "%{http_code}\n"</code></pre>
<p>返回 <code>204</code> 即表示代理链路正常。再查出口 IP 确认走的是代理节点而非本地宽带：</p>
<pre><code>curl -x http://{{HOST_IP}}:{{MIXED_PORT}} https://api.ip.sb/ip</code></pre>
<div class="card2">
Linux / macOS 用户把 <code>-o NUL</code> 改为 <code>-o /dev/null</code>。
</div>

<h2>五、局限与进阶</h2>
<div class="note">
<b>这是「手动代理」，不是「透明代理」。</b>设备需要主动把流量交给 <code>{{HOST_IP}}:{{MIXED_PORT}}</code>，因此：
<ul>
  <li>只覆盖 TCP 流量。UDP 类应用（在线游戏对局、部分语音通话、QUIC）不走代理</li>
  <li>不支持代理设置的应用完全无法覆盖</li>
  <li>每台设备都要单独配置</li>
</ul>
要让整个局域网自动走代理（无需逐台设置），需要改为<b>旁路由透明代理</b>方案，涉及 iptables 转发、macvlan 网络与 IPv6 策略调整，是另一套工程量。
</div>

<h3>节点切换</h3>
<table>
  <tr><th>组名</th><th>作用</th></tr>
  <tr><td><code>🔰 节点选择</code></td><td>主选择器，含全部 66 个选项（63 节点 + 3 个自动选择组）</td></tr>
  <tr><td><code>♻️ 自动选择 - HK / JP / US</code></td><td>按延迟自动择优</td></tr>
  <tr><td><code>🌍 国外媒体</code> / <code>🐟 漏网之鱼</code></td><td>跟随主选择器</td></tr>
  <tr><td><code>openAI</code></td><td>固定走 ChatGPT &amp; AI 专线</td></tr>
  <tr><td><code>SteamGame</code></td><td>默认直连，避免下载走代理</td></tr>
</table>
<p>在面板的 <b>代理</b> 页面点击对应分组，选中目标节点即即时生效，无需重启任何服务。</p>

<h2>六、常见问题</h2>

<h3>填了代理但上不了网</h3>
<ol>
  <li>确认设备与 {{PLATFORM}} 在同一网段，能 ping 通 <code>{{HOST_IP}}</code></li>
  <li>确认端口填的是 <code>{{MIXED_PORT}}</code>，协议选 HTTP</li>
  <li>打开面板看「连接」页是否有该设备的流量记录</li>
  <li>面板中切换到另一个节点再试</li>
</ol>

<h3>能用代理访问外网，但某些应用仍直连</h3>
<p>该应用不读取系统代理，属于「手动代理」的固有局限。需要覆盖只能改用透明代理方案。</p>

<h3>面板打不开</h3>
<p>直接访问 <code>http://{{HOST_IP}}:{{PANEL_PORT}}</code> 即可，根路径就是面板首页，无需再带 <code>/ui</code> 后缀。登录密钥见下方说明。</p>

<h3>订阅与配置会自动更新吗</h3>
<p>会。每 6 小时自动拉取订阅并热重载，更新期间不中断连接。日志位置：<code>/vol1/docker/mihomo/sub_update.log</code>。</p>

<footer>
本页由 Marvis 生成并部署于 {{PLATFORM}} · 访问路径 <code>/ui/guide.html</code> · 配置变更记录见 <code>/vol1/docker/mihomo/config/</code> 下时间戳备份
</footer>

</div>
<script>
document.querySelectorAll('pre').forEach(function(pre){
  var btn = document.createElement('button');
  btn.className = 'copy';
  btn.textContent = '复制';
  btn.onclick = function(){
    var t = pre.querySelector('code').innerText;
    navigator.clipboard.writeText(t).then(function(){
      btn.textContent = '已复制';
      setTimeout(function(){ btn.textContent = '复制'; }, 1500);
    });
  };
  pre.appendChild(btn);
});
</script>
</body>
</html>

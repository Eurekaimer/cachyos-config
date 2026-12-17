# docker-rss：Miniflux + RSSHub 容器栈复现模块

个人 RSS 阅读栈的复现包，安装到 `~/Services/rss/`，并启用用户级代理中继与自定义源刷新定时器。不是通用快照恢复内容，按需单独安装。

## 技术栈

| 服务 | 镜像 | 说明 |
| --- | --- | --- |
| Miniflux | `ghcr.io/miniflux/miniflux:2.3.6` | RSS 阅读器主体，监听内部 8080 |
| PostgreSQL | `postgres:17-alpine` | Miniflux 数据库，数据卷 `miniflux-db` |
| Redis | `redis:7-alpine` | RSSHub 缓存，数据卷 `rsshub-redis` |
| RSSHub | `ghcr.io/diygod/rsshub:chromium-bundled-2026-12-17` | 内部 RSSHub 实例，监听 `rsshub:1200` |
| nginx | `nginx:1.27-alpine` | 反向代理与自动登录，宿主仅绑定 `127.0.0.1:8081` |
| alpine/socat | `alpine/socat:1.8.1.3` | 将容器内代理端口转发到宿主机 Unix Socket |

## 架构与数据流

- 浏览器 -> `web` nginx `127.0.0.1:8081` -> Miniflux -> PostgreSQL。
- Miniflux 抓取外网原生源时经 `rss-proxy`（socat）-> 宿主机用户级 `rss-proxy.socket` -> `systemd-socket-proxyd` -> `127.0.0.1:7897`。
- RSSHub 对外抓取同样经 `PROXY_URI=http://rss-proxy:7897`；内部 `http://rsshub:1200/...` 源在 Miniflux 中设置 `fetch_via_proxy=false`，直连 RSSHub。
- RSSHub -> Redis 缓存。
- 本地生成的静态源放在 `~/Services/rss/custom-feeds/`，由 nginx 通过 `/feeds/` 提供，`rss-custom-feeds.timer` 每 6 小时触发 `rss-custom-feeds.service` 刷新。

## 订阅源集合

`subscriptions.opml` 为当前 Miniflux live 导出规范化后的快照：共 **79 个订阅源、5 个分类**。

| 分类 | 数量 |
| --- | --- |
| `AI · 研究与技术博客` | 25 |
| `动漫与文艺` | 9 |
| `工程、Linux 与数学` | 15 |
| `独立博客` | 14 |
| `系统与分布式` | 16 |

- 导入路径：Miniflux Web 界面 **订阅源 → 导入**，选择 `~/Services/rss/subscriptions.opml`。
- 代理开关规则：外网原生源勾选 `fetch_via_proxy=true`；内部 `http://rsshub:1200/...` 源保持 `fetch_via_proxy=false`。
- 源分类统计：65 个外网原生源、12 个内部 RSSHub 源、2 个本地生成源。

## 从模块复现

```bash
cd ~/Documents/Github/cachyos-config
./scripts/module.sh install docker-rss
```

1. 复制并编辑 `~/Services/rss/.env`（填写 `MINIFLUX_ADMIN_PASSWORD`、`POSTGRES_PASSWORD`、`MINIFLUX_ARCHIVE_API_TOKEN`，并把 `RSS_PROXY_SOCKET_DIR` 中的 `your-user` 替换为实际用户名）。
2. 启动服务栈：

   ```bash
   cd ~/Services/rss
   docker compose up -d --wait
   ```

3. 在 Miniflux 中导入 `subscriptions.opml`。
4. 应用自定义样式与脚本：`miniflux-custom.css`、`miniflux-custom.js`（在 Miniflux 设置 → 自定义 CSS/JS 中粘贴或启用）。

## 模块包含与排除

- 包含：`compose.yaml`、`.env.example`、`nginx-autologin.conf.template`、`subscriptions.opml`、`miniflux-custom.css`、`miniflux-custom.js`、`scripts/generate_sutton_feed.py`、`scripts/generate_knuth_feed.py`、`systemd/rss-*.{socket,service,timer}`、`bin/rss-read`。
- 排除：`.env`（含真实密钥）、生成的 `custom-feeds/*.xml`、`.git`、数据库/备份文件、上游完整运维 README。

## 安装、卸载与预演

```bash
./scripts/module.sh install docker-rss --dry-run
./scripts/module.sh install docker-rss
./scripts/module.sh uninstall docker-rss --dry-run
./scripts/module.sh uninstall docker-rss
```

- 安装会复制文件并启用用户级 `rss-proxy.socket` 与 `rss-custom-feeds.timer`；不会创建或覆盖 `.env`，也不会启动 Docker 容器。
- 卸载仅禁用上述用户级单元并移除安装的单元文件与 `~/.local/bin/rss-read`；`~/Services/rss` 与 Docker 数据卷保持不变。

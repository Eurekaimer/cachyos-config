# docker-anirss：ANI-RSS + qBittorrent 容器栈管理助手

管理 `~/Projects/ASS/docker-compose.yml` 定义的 ANI-RSS 与 qBittorrent 容器栈：
启动后打印两个服务地址并自动打开 ANI-RSS 页面。容器未运行时通过
`sudo -g docker -u "$USER"` 进入 docker 组执行，避免重复输 sudo 密码。

这是可选脚本，不自动启动容器。已有 Compose 项目不要覆盖。新机可用本目录的
`compose.example.yaml`，从仓库根执行以下步骤。先按 [dae](../../docs/zh-CN/dae/README.md)
准备 Glider。检查 `id -u`、`id -g`，将示例中 `1000` 改成当前 UID/GID。
确认下载目录、磁盘空间和 BT 监听端口，Web UI 只绑定回环。

```bash
D=modules/docker-anirss
mkdir -p ~/Projects/ASS ~/.config/systemd/user
cp -n "$D/compose.example.yaml" ~/Projects/ASS/docker-compose.yml
cp -n "$D"/anirss-proxy.{service,socket} ~/.config/systemd/user/
systemctl --user daemon-reload
docker compose -f ~/Projects/ASS/docker-compose.yml config --quiet
```

`docker-ass` 检测到 `anirss-proxy` 服务才按需启动用户 socket，不 enable。
首次启动后在 Ani-RSS 界面将下载器地址设为 `http://qbittorrent:8080`，本地填写登录信息；
启用 HTTP 代理 `anirss-proxy:7897`，不要用容器自己的回环地址。示例挂载
`./data/ani-rss`，与旧版 `./config` 分离，不能直接用旧凭据覆盖。
`docker-ass stop` 停止容器和 socket；卸载助手不会删除 Compose、数据或手动复制的单元。

## 安装

```bash
./scripts/module.sh install docker-anirss
```

安装后：

```bash
docker-ass          # 启动并打开 ANI-RSS
docker-ass qbit     # 启动并打开 qBittorrent
docker-ass status   # 查看容器状态
```

compose 文件默认 `$HOME/Projects/ASS/docker-compose.yml`，可用环境变量
`ANI_RSS_COMPOSE_FILE` 覆盖。

## 卸载

```bash
./scripts/module.sh uninstall docker-anirss
```

# dae：在新主机恢复透明分流

本目录只给配置写法，不是可连接的订阅。按 dae 2.1.3、Glider 0.16.4、systemd、NetworkManager 编写。普通用户执行下列命令，工作目录为仓库根；只在目标机编辑真实地址。不要提交 `/etc/dae`、`persist.d`、`.sub`、订阅截图或完整日志。配置中的 `example.invalid` 刻意不可用。

## 1. 检查前提，先备份

完整包档包含 `dae`、`glider`，最小档需另行确认安装。先运行 `pacman -Q dae glider`、`ip route show default`、`ls /usr/share/dae/{geoip,geosite}.dat`、`ss -lntp 'sport = :7897'`。先保留可用网络；不要同时开两个 TUN 或让两个进程监听同一端口。旧机迁移先保存现有服务状态；下面的 `.before` 只留首次备份，已有同名备份时先核实版本。

```bash
D=docs/zh-CN/dae
sudo install -d -m 750 /etc/dae
if sudo test -f /etc/dae/config.dae; then
  sudo cp -an /etc/dae/config.dae /etc/dae/config.dae.before
fi
sudo install -m 600 "$D/example.dae" /etc/dae/candidate.dae
sudoedit /etc/dae/candidate.dae
```

在编辑器中把 `main` 的 `https-file://example.invalid/subscription` 替换成服务商提供的订阅，将 `https://` 前缀换成 `https-file://`，其他部分保持原样。选支持节点 URI 的格式，不要把 Clash 规则 YAML 当节点列表。成功拉取会在 `/etc/dae/persist.d/main.sub` 保存回退副本；首次拉取为空时没有缓存可救。离线源使用 `backup: 'file://backup.sub'`，文件放在 `/etc/dae/backup.sub`，权限 600，手动更新。多个订阅用不同标签；要参与选择，在对应组写 `subtag(main, backup)`。标签不匹配不会入组。

逐组按供应商**实际节点名**改正则，确保 `ai`、`hk`、`proxy` 各有可用节点。`min_moving_avg` 按平滑延迟选路；`add_latency` 是选择惩罚，不是实际加延时。要锁定节点，把目标组所有 filter 换成唯一的 `filter: subtag(main) && name('完整节点名')`，策略用 `policy: fixed(0)`；先保留可回退副本。

## 2. 验证后启用

```bash
sudo dae validate -c /etc/dae/candidate.dae &&
  sudo mv /etc/dae/candidate.dae /etc/dae/config.dae &&
  sudo systemctl enable dae.service &&
  sudo systemctl reload-or-restart dae.service
systemctl is-active dae.service
journalctl -u dae -b -o cat | grep -E 'Bind to WAN|subscription "[^"]+" resolved|Group (re-)?selects dialer' | tail -20
```

校验只覆盖语法和规则，不能证明订阅有效。检查实际 WAN、每个标签解析数、各组 TCP 出口；出现 `keeping ... cached` 表示旧节点仍在使用，不代表远端更新成功。切换后 `sudo dae reload` 保留旧连接，用新请求测试。

按首条匹配生效：私网和组播直连，AI 域名优先，国内直连，Glider 走普通组，指定 CLI 进程走 AI 组，宿主机 qBittorrent 走香港组，其余走普通组。`pname` 是建立连接的进程名，不看父终端，也会匹配非交互 Node/Python 任务。`wan_interface: auto` 不是 Docker 网桥接管，不能由宿主机规则推断容器出口。国内 DNS 走阿里，其他走 TCP DNS；若域名解析失败，先查上游可达性和 DNS 日志。

## 3. 订阅刷新和兼容入口

以下单元仅在手动确认后安装。已有同名单元先备份并比较。系统级服务用 sudo，Glider 必须用普通用户。开机 2 分钟后刷新，持续运行每 24 小时再刷新；正常关机前 `ExecStop` 直接调用 dae，避免在关机事务里排队 reload。限时 45 秒，断网、强制断电不能保证成功；手动停止该单元也会触发刷新。

```bash
D=docs/zh-CN/dae
sudo install -m 644 "$D"/dae-{refresh.service,refresh.timer,shutdown-refresh.service} /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now dae-refresh.timer dae-shutdown-refresh.service
systemctl list-timers --all dae-refresh.timer
sudo systemctl start dae-refresh.service
systemctl show dae-refresh.service -p Result
```

只有需要 RSS、Steam 等显式 HTTP/SOCKS 客户端时才装 Glider。先退出 Clash、关闭其自启及系统代理，核实 7897 空闲。不要向局域网开放。Niri 和 Git 不需要设置全局代理；旧会话退出后重开，检查 `env | cut -d= -f1 | grep -i proxy` 和 `git config --get-regexp 'proxy'`，不要盲删其他代理。

```bash
install -Dm644 docs/zh-CN/dae/dae-loopback.service ~/.config/systemd/user/dae-loopback.service
systemctl --user daemon-reload
systemctl --user enable --now dae-loopback.service
ss -lntp 'sport = :7897'
```

[RSS](../../../modules/docker-rss/README.md) 和 [Ani-RSS](../../../modules/docker-anirss/README.md) 的容器入口分别是 `rss-proxy:7897`、`anirss-proxy:7897`，通过各自 Unix socket 转发到宿主机 `127.0.0.1:7897`。不要在容器里填宿主机的 127.0.0.1。Ani-RSS 用 `docker-ass start` 按需启动 socket，不需要额外自启。用户服务未启动时兼容入口不可用。

## 4. 分开验证，失败即回退

```bash
curl --noproxy '*' -fsS --max-time 15 https://myip.ipip.net
curl --noproxy '*' -fsS --max-time 15 https://www.cloudflare.com/cdn-cgi/trace | grep '^loc='
curl -x http://127.0.0.1:7897 --noproxy '' -fsS --max-time 15 https://www.cloudflare.com/cdn-cgi/trace | grep '^loc='
docker exec ani-rss sh -c 'http_proxy=http://anirss-proxy:7897 wget -T 10 -qO- http://www.cloudflare.com/cdn-cgi/trace | grep ^loc'
docker exec qbittorrent sh -c 'curl -fsS --max-time 15 https://www.cloudflare.com/cdn-cgi/trace | grep ^loc'
```

依次核实国内运营商、终端、兼容入口、Ani-RSS、下载容器的 HTTP 出口。地区只能辅助判断，不能替代分组日志；容器 curl 不证明 BT 对等连接出口。只测已部署的容器。不要为了测试而切换下载流量。

回退时先 `sudo systemctl disable --now dae-refresh.timer dae-shutdown-refresh.service`，再 `systemctl --user disable --now dae-loopback.service`（仅撤销本次启用项）。有备份时 `sudo cp -a /etc/dae/config.dae.before /etc/dae/config.dae && sudo systemctl restart dae`；新装且无旧配置则 `sudo systemctl disable --now dae`，按原记录恢复旧代理。不要删除订阅缓存。

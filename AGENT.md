# AGENT.md —— 全自动恢复运行手册（供 AI Agent 直接读取执行）

> 目标：`git clone` 本仓库后，Agent 依照本文件按序执行脚本即可一键复原整台 CachyOS 笔记本。
> 原则：**能用仓库脚本就不要手搓命令**；每步执行后必须验证再进下一步；任何脚本无法 覆盖的偏差写进该步的提交说明。
> 软件包保护：`packages/core.txt` 中的核心软件不得卸载或从完整恢复档移除，除非
> 用户先明确调整其分级。其他软件未分级时也不得擅自卸载；每次本机安装、卸载或
> 更改安装原因前，必须向用户列出具体操作并取得同意。
> 调整保护清单：编辑 `~/cachyos-packages.txt` 的 `## core` 段后执行
> `scripts/packages.sh apply`，不要手改 `packages/core.txt`。

## 1. 前置：代理、基础工具链、子模块

先检查 `systemctl is-active dae` 和 `curl --noproxy '*' -I --max-time 15 https://github.com`。
透明代理可用时不要设置 Git 全局代理、Niri 代理变量或启动 Clash。没有 dae 时，
安装脚本可临时借用已有的 HTTP/SOCKS 入口（`scripts/lib/proxy.sh`）。不要因为装了
受保护的 Clash 软件包就启动它。配置顺序见 [dae 手册](docs/zh-CN/dae/README.md)。

### 个性化配置交接清单

1. 先问清恢复目标及备份位置；不要将本仓库当作私人数据备份。确认当前用户名、HOME、
   网卡、显示器和 UID，按 §2 恢复基础环境。不要用源机器的用户名拼接路径。
2. [Neovim](docs/zh-CN/neovim.md) 随 `restore-user.sh` 恢复。首次加载需要网络，
   先完成网络检查，再按手册验证插件、语言服务和快捷键。
3. [Obsidian](modules/obsidian/README.md) 和 [VeneraPlus](modules/veneraplus/README.md)
   单独恢复。先关闭应用，确认目标库或数据目录，逐个读模块说明，再安装、验证；
   不把仓库配置覆盖到笔记正文、登录数据库或阅读历史。第三方插件和书源是可执行代码。
4. [dae](docs/zh-CN/dae/README.md) 只有示例，需用户在目标机本地提供订阅。
   不要输出 URL、上传缓存或将 `/etc/dae` 加进 capture。RSS 容器需要本机兼容入口。
5. 每步记录实际验证结果。没有订阅、网络或目标库时说明缺项，不声称恢复成功。

```bash
# 基础工具链（LiveCD/新系统可能缺）
sudo pacman -S --needed --noconfirm git base-devel

# AUR helper：paru（仓库脚本 install-packages.sh 会自动探测 paru 并加 --noconfirm）
git clone https://aur.archlinux.org/paru.git /tmp/paru && cd /tmp/paru && makepkg -si --noconfirm

# SDDM 主题子模块；restore-all.sh 的 Stage 0 也会自动初始化
git submodule update --init --recursive
test -f modules/sddm/sugar-candy/Main.qml || echo "STAGE4 WILL DIE"
```

检查点：`command -v paru` 有输出；`./scripts/audit.sh` 退出码 0。

排错：github.com 超时/SSL EOF 时，从任意旧克隆拷贝整个目录内容到
`modules/sddm/sugar-candy/`（只需文件存在即可过 `sync-sddm-theme.sh` 的存在性检查）。
字体类大文件走上面的代理直拉（见 §6），没有 vendor 离线包。

## 2. 执行顺序（两条路线）

### 路线 A：完整一键（推荐，机器不急时）

| Stage | 实现 | 内容 |
|---|---|---|
| 0 | 内置（无独立脚本） | 前置：`ensure_sudo` 检查 + `git submodule update --init --recursive` |
| 1 | `scripts/install-packages.sh` | 按选定 profile 安装（含原生 noctalia，不显式拉旧 qs/shell）|
| 2 | `scripts/restore-system.sh` | 系统配置（sudo；结尾 daemon-reload/locale-gen/mkinitcpio -P）|
| 3 | `scripts/restore-user.sh` | 家目录配置替换 + dconf |
| 4 | `scripts/sync-sddm-theme.sh --from-snapshot` | SDDM Sugar Candy 主题 |
| 5 | `scripts/restore-services.sh` | systemctl enable 系统/用户单元 |
| 6 | `scripts/post-restore-tweaks.sh` | 关闭支持的电池充电阈值（允许充至 100%）+ eDP-1 缩放 + 可选原生 Noctalia 壁纸/fcitx5 重启；不回填旧配置 |

可选参数：`--wallpaper FILE`（Stage 6 设壁纸）、`--restart-fcitx5`（Stage 6 重启输入法）、
`--now`、`--skip-aur`、`--no-backup`、`--dry-run`。

### 路线 B：最快可用桌面（用户在旁边等时，按依赖优先级拆开跑）

用户指定的优先级：**浏览器/常用应用 → 中文输入法 → 前端外壳(noctalia)**。

```bash
# B1. 应用层（zen-browser-bin/linuxqq/wechat-bin/zoom 等）
./scripts/install-packages.sh                 # 幂等，一次装完所有包

# B2. 用户配置层（fcitx5 双拼/classicui、niri 键位、noctalia 配置、壁纸）
./scripts/restore-user.sh

# —— 此时让用户注销重登 niri 即可干活；其余阶段随后补跑 ——
# B3. ./scripts/restore-system.sh
# B4. ./scripts/sync-sddm-theme.sh --from-snapshot
# B5. ./scripts/restore-services.sh
```

### 包来源清单（避免 paru 非交互卡选择）

| 清单里的包名 | 说明 |
|---|---|
| `baidunetdisk-bin` | AUR 真名；`baidunetdisk` 是虚拟名，会触发提供者选择 |
| `go-musicfox-bin` | AUR 真名；`go-musicfox` 同理 |
| `zen-browser-bin` | 本机可从 CachyOS 的 `cachyos` 仓库直接安装，无需从 AUR 构建；`Provides: zen-browser`、`Conflicts: zen-browser`，勿混装 `zen-browser`。两档 profile 都列它，且属 `packages/core.txt` 保护项 |
| paru.conf `Provides` 需注释 | 不注释则无 TTY 下卡在"选择提供者"，多包安装直接挂起 |

登录自启只对下次登录生效；当前会话内立即启用：

```bash
noctalia --version                         # 原生 Noctalia，勿杀掉改跑旧 qs
# 仅在原生实例尚未运行时启动；不要杀掉原生实例改跑 qs
noctalia --daemon
noctalia msg status                        # 原生实例实时状态
noctalia msg panel-toggle launcher         # 启动器
```

## 3. 输入法快速自检

```bash
fcitx5-remote            # exit 0；输出 2 表示激活
grep -c lxgw <(fc-list :family)   # >0 = LXGW 字体就位（候选框样式依赖）
```

环境变量 `GTK_IM_MODULE/QT_IM_MODULE/XMODIFIERS` 由 `.config/niri/cfg/misc.kdl`
在 niri 启动时注入——**已开着的旧应用收不到，重登生效**。

## 4. 验证总表（全部通过才算完成）

1. `noctalia msg status` 成功 且 `noctalia msg panel-toggle launcher` exit 0
2. `fcitx5-remote` exit 0；任意应用打拼音出候选框（LXGW WenKai 样式）
3. `restore-all.sh` 尾行 `== Full restore complete`
4. `systemctl list-unit-files | grep -Fxf packages/services/system.txt` 抽查 enabled
5. `niri validate -c ~/.config/niri/config.kdl` 通过
6. `./scripts/audit.sh` 通过（发布前必跑）
7. 默认浏览器/MIME 自检：`xdg-settings get default-web-browser` 与
   `xdg-mime query default text/html` 都输出 `zen.desktop`
   （`application/xhtml+xml`、`x-scheme-handler/http`、`x-scheme-handler/https` 同理）。Yazi 的
   `default-browser` opener 走 `gio open`，跟随这套系统默认值而不是写死浏览器
   路径；`campus-login` 也只在 `zen.desktop` + `zen-browser` 都存在时才启动
   独立直连实例，否则报错退出
8. 音视频默认程序自检：`xdg-mime query default video/x-matroska`、`video/mkv`、
   `audio/flac`、`audio/mpeg` 都输出 `mpv.desktop`。入库的 `mimeapps.list`
   固定了 mpv 支持的全部 `audio/*` 与 `video/*`，`yazi.toml` 的
   `{audio,video}/*` 规则走 `gio open`；Tern 更新时 `tern register` 刷新的
   用户 `mimeinfo.cache` 无法覆盖用户级 `[Default Applications]`

## 5. 排错决策树

| 症状 | 根因 | 处理 |
|---|---|---|
| `sudo: 非交互管道下秒败 "需要密码"` | stdin 未送达（非密码错误） | 用 `SUDO_ASKPASS` 脚本 + `sudo -A <cmd>`；或临时 NOPASSWD sudoers.d 文件（结束必删） |
| Stage 0 前置失败（error: Preflight failed） | 非交互会话无免密 sudo | 配临时 NOPASSWD 后重跑 restore-all |
| Stage 4 die: Sugar Candy missing | 子模块未初始化 | 见 §1（Stage 0 已自动处理） |
| GitHub 连接超时/SSL EOF | 出口或 DNS 异常 | 查 dae 节点、DNS 和遗留代理变量；必要时用旧克隆离线救 |
| paru 卡死/锁冲突 | 上一个 paru/pacman 未退出 | `pgrep -af 'paru\|pacman'` 确认后等待或清 `/var/lib/pacman/db.lck` |
| Caps/Super+Space 无反应 | 原生 Noctalia 没起或键位仍指向旧 qs | 检查 niri 的 `noctalia msg panel-toggle launcher`；用 `noctalia --daemon` 启动 |
| 候选框字体不对 | LXGW 未装/未刷新缓存 | `pacman -Q ttf-lxgw-wenkai ttf-lxgw-wenkai-mono-nerd`; `fc-cache -f` |
| 单个 AUR 包反复构建失败 | 上游问题 | 从列表剔除该包单独装其余，并在提交说明里记一笔 |
| `冲突的软件包将需要手动确认` | 包文件冲突 | 从清单剔除冲突包名，保留已装好的同名包 |
| `无法找到所有需要的软件包: X` | X 在 AUR 不存在 | 从清单剔除 X，并在提交说明里记一笔 |
| 壁纸/配色恢复后被回退 | 快照未采集当前 GUI 覆盖，或仍使用旧回填命令 | 检查 `.local/state/noctalia/settings.toml`；采集正确状态，不从旧备份回填 |

## 6. 字体下载（无需 vendor）

`ttf-lxgw-wenkai{,-mono-nerd}` 的 PKGBUILD 要现拉 ~140MB GitHub release。
走 §1 代理实测 ~5MB/s，直接让 paru/makepkg 拉即可；离线包方案已移除。
GitHub 完全不可达时才考虑旧克隆离线兜底。

## 7. 明确不要做的事

- 不自动 reboot——最后提示用户自己重启
- 不跳过备份（用户层备份到 `~/.local/state/cachyos-config/backup/home`，
  系统层备份到 `/var/backups/cachyos-config`；两者每次恢复前清空，只留一份）
- 临时提权文件（sudoers.d/askpass）用完必须删除
- 不让备份目录里堆积多代副本：恢复脚本只保留一份，模块安装器同理

Noctalia 为原生 `/usr/bin/noctalia`（详见 `docs/agents/MEMORY.md` 与 `docs/zh-CN/configuration.md`），
不是 QuickShell 的 `noctalia-shell`。配置底层在 `~/.config/noctalia/config.toml`
和 `widgets.toml`，GUI 保存到 `~/.local/state/noctalia/settings.toml` 并覆盖底层值；
本地插件 `~/.local/share/noctalia/plugins/storage-gb` 也纳管。

Noctalia 由可选模块 `modules/noctalia-service` 的 systemd user 单元托管：
`Restart=always` + `RestartSec=2`，段错误崩溃后状态栏、壁纸、面板约 2 秒自动回来。
niri 的 `autostart.kdl` 里**不再**有 `spawn-at-startup "noctalia"`，删了才不会双实例；
`Mod+CTRL+Shift+R` 等价于 `systemctl --user restart noctalia.service`。

仓库使用**复制快照，不是软链接或自动同步**：`configs/apps/noctalia/` 是唯一副本，
`restore-user.sh` 直接从它复制部署。GUI 修改保存后运行 `./scripts/capture.sh` 更新快照，
再 `./scripts/audit.sh` 检查后发布。托管路径与当前软件版本见
`docs/en|zh-CN/configuration.md`。

状态栏 CPU 温度取 `config.toml` 里 `[system.monitor].cpu_temp_sensor_path`
（指向 `/run/user/1000/cpu-temp/temp1_input`），该文件由可选模块
`modules/cpu-temp-filter` 发布——本机 `coretemp` 的 `Package id 0` 会间歇输出
100 °C 的 Tjmax 哨兵值，直接显示会 54/100 乱跳。Noctalia 在配置了该路径时**没有**
自动探测兜底，所以恢复后必须先装模块，否则温度统计显示为不可用：

```bash
./scripts/module.sh install cpu-temp-filter   # 装脚本 + user unit，daemon-reload 并 enable --now
noctalia msg config-get system.monitor.cpu_temp_sensor_path
cat "$XDG_RUNTIME_DIR/cpu-temp/temp1_input"   # 微度，例如 44098
```

uid 不是 1000 的机器要把 `config.toml` 里那一行改成自己的
`$XDG_RUNTIME_DIR/cpu-temp/temp1_input` 再 `noctalia msg config-reload`。
该模块只做读数的过滤与平滑，不引入任何按温度降频的逻辑。

进程监管同样是可选模块，恢复后必须装，否则状态栏/壁纸/面板一起裸奔：

```bash
./scripts/module.sh install noctalia-service   # 投放 user unit，daemon-reload 并 enable --now
systemctl --user show -p MainPID -p NRestarts --value noctalia.service
niri msg layers | grep -E 'noctalia-(bar-main|wallpaper)'   # DP-3 上两层都应存在
```

X11/XWayland 应用的输入法依赖 `~/.config/environment.d/10-fcitx.conf` 的
`XMODIFIERS=@im=fcitx`（已随 fcitx5 应用目录快照纳管）：启动器经 `systemd-run` 拉起的
进程沿 systemd user 环境，拿不到 niri `environment{}` 里的 IM 变量，QQ 这类 X11 客户端
会因此完全打不出中文，而原生 Wayland 的微信不受影响。

维护配置时不需要每次全量比对：

```bash
./scripts/sync-configs.sh --check  # 确认实时 $HOME 是否被改动（不改文件，差异时退出码 1）
./scripts/capture.sh               # 采集本机改动
./scripts/audit.sh                 # 发布前检查
```

不要将 GUI 覆盖简单并入 `config.toml`，也不要回填历史 `settings.json`、
`colors.json`、`colorschemes/`、旧 `config.toml`，否则会回滚当前配置。
不要卸载仍被 profile 需要的软件包，也不要改动 CachyOS meta 包。

KOReader 配置恢复必须保留目标机器已有的 `data/dict`，包括 `--no-backup`；
已有词典整目录优先于快照，词典内容不参与 home 路径改写。词典软链接在恢复时
复制为实际内容，避免旧配置目录替换后失效。
充电阈值是 UPower/固件状态，不是 Noctalia TOML。Stage 6 通过
`EnableChargeThreshold(false)` 关闭支持的限充并保存偏好；原生控制中心
「电源 → 电池充电 → 使用充电阈值」应关闭。充满时间仍由硬件/UPower 估算；
充电功率为零或无有效估算时，不承诺准确倒计时，不写入伪造时间。

```bash
# 收尾关闭充电阈值并处理 eDP-1 scale 1.1；可选原生壁纸设置与 fcitx5 重启
./scripts/post-restore-tweaks.sh
./scripts/post-restore-tweaks.sh --wallpaper project_mifeng.png --restart-fcitx5

# 原生实时状态与当前壁纸（不读旧 JSON/cache）
noctalia msg status
noctalia msg wallpaper-get
```

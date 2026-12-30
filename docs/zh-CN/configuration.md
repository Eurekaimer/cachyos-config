# 配置位置与恢复策略

[English](../en/configuration.md)

`configs/apps/<应用>/` 是每条托管 `$HOME` 路径的唯一副本：目录结构镜像该应用
拥有的路径，`configs/apps/<应用>/paths` 声明具体有哪些。`manifests/home-paths.txt`
由这些声明生成，永不手改；当两者不一致、同一路径被两个应用声明、或生成副本
`configs/home/` 重新出现时，`scripts/audit.sh` 直接失败。`configs/dconf/user.ini`
是可移植文本导出，不是 dconf 二进制数据库。

采集写入应用目录，恢复从应用目录读出——中间没有生成层。

## 用户层

| 应用 | 目录 | 拥有的路径（相对 `$HOME`） |
| --- | --- | --- |
| AniRSS（追番 RSS） | `configs/apps/ani-rss/` | `Projects/ASS/config/{ani,config}.v2.json` |
| dae | [手动配置](dae/README.md) | 透明代理、分流、刷新与本地兼容入口，不含私人订阅 |
| Clash Verge（备用） | `configs/apps/clash-verge/` | 仅 `profiles/Script.js`，不恢复自启动 |
| Fastfetch | `configs/apps/fastfetch/` | `.config/fastfetch/` |
| Fcitx5 | `configs/apps/fcitx5/` | `.config/environment.d/10-fcitx.conf`、`.config/fcitx5/`、`.local/bin/fcitx5-toggle-japanese` |
| Fontconfig | `configs/apps/fontconfig/` | `.config/fontconfig/` |
| Git | `configs/apps/git/` | `.gitconfig` |
| Go-musicfox | `configs/apps/go-musicfox/` | `.config/go-musicfox/` |
| GTK | `configs/apps/gtk/` | `.config/gtk-3.0/settings.ini` |
| Kitty | `configs/apps/kitty/` | `.config/kitty/` |
| KOReader | `configs/apps/koreader/` | `.config/koreader/` |
| Lektra | `configs/apps/lektra/` | `.config/lektra/` |
| Micro | `configs/apps/micro/` | `.config/micro/settings.json`、`.config/micro/colorschemes/` |
| MIME 默认 | `configs/apps/mimeapps/` | `.config/mimeapps.list` |
| MPV | `configs/apps/mpv/` | `.config/mpv/` |
| Neovim | `configs/apps/nvim/` | `.config/nvim/`、`.local/share/applications/neovim-markdown.desktop` |
| Niri | `configs/apps/niri/` | `.config/niri/`、`.local/bin/niri-{hotkeys-zh,screenshot-window,stack-column,wallpaper-sync}`、`.local/share/niri/hotkeys-zh.txt` |
| Noctalia | `configs/apps/noctalia/` | `.config/noctalia/`、`.local/state/noctalia/settings.toml`、`.local/share/noctalia/plugins/storage-gb/` |
| OBS Studio | `configs/apps/obs-studio/` | `.config/obs-studio/{global.ini,user.ini,basic/scenes,basic/profiles,plugin_manager/modules.json}` |
| OMP（Oh My Pi 配置） | `configs/apps/omp/` | `.omp/agent/config.yml`、`.omp/agent/models.yml`、`.omp/agent/themes/` |
| Pi（pi coding agent） | `configs/apps/pi/` | `.pi/agent/settings.json`、`.pi/agent/models-store.json`、`.pi/agent/npm/package.json` |
| Shell | `configs/apps/shell/` | `.zshrc`、`.zshenv`、`.bashrc`、`.bash_profile` |
| Starship | `configs/apps/starship/` | `.config/starship.toml` |
| Steam | `configs/apps/steam/` | `.local/share/applications/steam.desktop` — 使用本机 Glider 兼容入口 7897，需完全退出后重启。 |
| Wallpapers（壁纸） | `configs/apps/wallpapers/` | `Pictures/Wallpapers/` |
| WeChat | `configs/apps/wechat/` | `.local/share/applications/wechat.desktop` |
| XDG 用户目录 | `configs/apps/xdg-user-dirs/` | `.config/user-dirs.dirs`、`.config/user-dirs.locale` |
| Yazi | `configs/apps/yazi/` | `.config/yazi/` |
| Zed | `configs/apps/zed/` | `.config/zed/settings.json`、`.config/zed/keymap.json`、`.config/zed/snippets/` |
| Zen | `configs/apps/zen/` | `.config/zen/profiles.ini`、`.config/zen/<profile>/prefs.js`（白名单过滤）、`.config/zen/<profile>/zen-themes.json` |

手写的 systemd user 单元不进 `configs/apps/`：`packages/services/user.txt` 由采集只登记
软件包自带的单元，所以 Noctalia 的托管单元归可选模块 `modules/noctalia-service`
（投放 `~/.config/systemd/user/noctalia.service`，`Restart=always`，崩溃后约 2 秒重生），
安装见该模块 `README.md`。niri 的 `autostart.kdl` 不再 `spawn-at-startup "noctalia"`，
否则重新登录会和单元各起一个实例。

`fcitx5` 里的 `.config/environment.d/10-fcitx.conf` 只提供 `XMODIFIERS=@im=fcitx`：
niri 的 `environment{}` 只作用于它自己 spawn 的进程，而启动器经 `systemd-run` 拉起的应用
（例如 X11/XWayland 的 QQ）沿 systemd user 环境，缺这一条就没有 XIM 输入法；Wayland
原生应用走 text-input-v3，不需要这些变量。

每次提交前，采集清洗器（`scripts/lib/sanitize.sh`）会作用在每个应用目录上：

- 运行态删除而非入库：mpv 缓存与播放历史、KOReader 阅读历史/缓存/单书数据库/`settings/battery_stats.lua`、
  壁纸注释元数据、pi 会话记录与 `node_modules/`；
- 备份文件（`*.bak`、`*.bak-*`、`*.old`）删除：恢复取的是正式文件，不是备份；
- 凭据清空但保留结构：shell rc 中 `KEY`/`TOKEN`/`SECRET`/`PASSWORD` 的值、
  OBS `service.json` 推流密钥、git `user.email`、ani-rss 下载器密码/API Key/UUID，
  以及 `.omp`、`.pi` 运行态与 `agent/auth.json`。
- Zen 只采集声明的三条路径：`profiles.ini`、活动档案的 `prefs.js` 与
  `zen-themes.json`，profile 中的其余内容一律不复制。`prefs.js` 只保留固定
  白名单键：书签、历史、Cookie、登录信息、同步 ID、遥测标识与会话状态不入库；
  `profiles.ini` 归一为单个默认档案。原始 profile、密码库、扩展数据和浏览记录
  既不会进入临时暂存区，也不会入库。
- Vimium 键位需手动恢复。在 Zen 安装 [Vimium](https://addons.mozilla.org/firefox/addon/vimium-ff/)，
  打开 `about:addons` → 扩展 → Vimium → 首选项，将
  [zen-vimium.txt](../../configs/apps/zen/zen-vimium.txt) 的内容粘贴到
  **Custom key mappings** 并保存。在普通网页用 `j`/`k` 滚动、`Ctrl+d`/`Ctrl+u`
  翻半页。采集和恢复脚本不读写扩展存储，改键后请手动更新该文件。

用户层恢复入口：

```bash
./scripts/restore-user.sh --dry-run
./scripts/restore-user.sh
```

被替换的路径先复制到 `~/.local/state/cachyos-config/backup/home`；该目录每次
恢复前清空，因此只保留一份备份。

### 默认浏览器与 Yazi

Yazi 的 `[open].prepend_rules` 把 `text/html`、`application/xhtml+xml` 及
HTML/XHTML 扩展名交给 `default-browser` opener，执行 `gio open %s`，因此跟随
系统 MIME 默认应用，而不是写死某个浏览器。入库的 `mimeapps.list` 把 `text/html`、
XHTML 和 HTTP(S) 指向 `zen.desktop`；这是 MIME 查询解析到的桌面条目名，实际安装的
软件包是 `zen-browser-bin`。以后更换默认浏览器不需要改 Yazi。同文件中的
`x-scheme-handler/chrome` 是协议处理注册，不是 Chrome 安装依赖。

`prepend_rules` 同时把 `{audio,video}/*` 和常见音视频扩展名交给 `default-open`
（同样执行 `gio open %s`），入库的 `mimeapps.list` 将 mpv 支持的全部音频和
视频 MIME 指向 `mpv.desktop`。Tern 的 `tern register` 只重写自己的
`~/.local/share/applications/so.stencil.tern.open.desktop` 并刷新
`mimeinfo.cache`，不会改动 `mimeapps.list` 的 `[Default Applications]`，
所以 Tern 更新后 mkv 和音频文件仍由 mpv 打开。

### Neovim 题图与 LSP

在 Kitty 中，Markdown 预览把 image.nvim 的 `from_url` 绑定到现有
`download_image` 下载器，远程图片会先下载再本地渲染。LeetCode 题图复用同一
下载器和 Kitty 后端，由 `image_support = true` 与 `3rd/image.nvim` 依赖启用；
`:Leet lang` 用于切换模板语言。LSP 继续使用 `vim.lsp.config`/`vim.lsp.enable`、
系统 `clangd` 和单独管理的 `jdtls`。恢复配置时不涉及重装插件或语言服务。

## 系统可移植层

`configs/system/portable/` 镜像经过选择、可以在另一套已评审 CachyOS 安装上应用的
`/etc` 文件。

| 功能 | 位置 |
| --- | --- |
| Console and locale（控制台与语言） | `/etc/locale.conf`、`/etc/locale.gen`、`/etc/vconsole.conf` |
| DDC/CI | `/etc/modules-load.d/i2c-dev.conf`；运行工具为 `ddcutil` |
| Environment（全局环境） | `/etc/environment` |
| Initramfs | `/etc/mkinitcpio.conf` |
| Libvirt network（默认网络） | `/etc/libvirt/qemu/networks/default.xml` |
| Makepkg | `/etc/makepkg.conf` |
| Pacman | `/etc/pacman.conf` |
| SDDM | `/etc/sddm.conf.d/10-eurekaimer-theme.conf` |
| Snapper | `/etc/snapper/configs/root`、`/etc/conf.d/snapper` |
| UFW | `/etc/default/ufw`、`/etc/ufw/ufw.conf`、`user.rules`、`user6.rules` |
| X11 keyboard（键盘） | `/etc/X11/xorg.conf.d/00-keyboard.conf` |

控制台键盘映射固定 `KEYMAP=us`：`kbd` 没有中文控制台布局，`loadkeys cn` 会
`Unable to open file: cn` 并让 `systemd-vconsole-setup` 以 exit 1 失败（开机闪一行
`Failed to start Virtual Console Setup`）；中文输入由 GUI 的 fcitx5 负责，`XKBLAYOUT=cn`
只影响 X11、必须保留。`sd-vconsole` 钩子把 `/etc/vconsole.conf` 打进 initramfs，
所以改完该文件必须重建 initramfs（`update-initramfs`），否则 initramfs 阶段仍按旧值报错。

这一层之外恢复流程不写任何东西：没有磁盘 UUID、`/etc/machine-id`、`/etc/fstab`、
`/etc/hostname`。`/etc/pacman.d/mirrorlist` 这类由位置生成的文件永不自动恢复。

系统层恢复入口：

```bash
./scripts/restore-system.sh --dry-run
./scripts/restore-system.sh
```

复制后，恢复脚本会重新加载 systemd、生成 locale 并重建 initramfs。被替换的文件
备份在 `/var/backups/cachyos-config`，该目录每次恢复前清空，只保留一份备份。

## 软件与服务

`packages/profiles/` 与 `packages/required-extra.txt` 是软件包安装输入；
`packages/inventory/explicit.txt` 记录显式安装的软件；`packages/services/` 和
`packages/toolchains/` 记录采集状态，也会在恢复时使用。详见
[软件包与服务](packages-services.md)。

用 `scripts/profile.sh use NAME` 选择档位，用
`scripts/profile.sh diff full minimal` 查看两档差异。

### Clash Verge 国内直连

托管文件
`~/.local/share/io.github.clash-verge-rev.clash-verge-rev/profiles/Script.js`
是全局扩展脚本：B 站网页、视频、图片和 API 域名及 `GEOSITE,cn` 优先直连，
缺少中国 IP 直连规则时补充兜底，保留订阅其余规则和海外节点选择。
订阅更新不会覆盖该脚本，切换订阅也会应用。

采集和恢复只管理这个文件，不覆盖整个 Clash 目录。恢复前退出 Clash Verge，
恢复后重新打开应用以生成生效配置。须使用「规则模式」，「全局模式」会绕过这些规则。
订阅和凭据需要单独恢复。

### Libvirt：守护进程不进开机

`libvirtd.service` **不**纳入 `packages/services/system.txt`。开机只启用
`libvirtd{,-ro,-admin}.socket`、`virtlockd{,-admin}.socket`、`virtlogd{,-admin}.socket`
做按需激活，真正有客户端连接时才拉起守护进程。`QEMU-win10` 定义在 `qemu:///session`，
无 autostart（`~/.config/libvirt/qemu/autostart/` 不存在），只能
`~/Downloads/QEMU-win10/manage.sh start` 手动启动。

代价：`virbr0` 默认 NAT 网络不再随开机出现，首次使用系统级 libvirt 时随守护进程出现；
该域用 `<interface type='user'>`，不依赖 `virbr0`。`restore-services.sh` 只负责 enable，
不负责 disable：目标机器若此前已 enable 过 `libvirtd.service`，恢复后需手动执行
`sudo systemctl disable --now libvirtd.service`。回滚只需
`sudo systemctl enable --now libvirtd.service`。

## 记录的软件版本

CachyOS 是滚动发行，软件包一直在升级，配置文件不会自动跟上。下表是每份托管配置
验证时对应的版本。跨版本升级后要回头读上游的格式变更说明（niri `.kdl` 节点名、
Noctalia 设置、kitty 选项、mpv `script-opts`、KOReader `settings.reader.lua`、
Sioyek `prefs.config`、Zed 设置、Micro 键位、fcitx5 profile 格式），并在同一次
提交里同时改配置和这张表。

| 组件 | 采集时版本 | 可能失效的配置格式 |
| --- | --- | --- |
| niri | 26.04 | `.config/niri/*.kdl` 的节点与 action 名 |
| Noctalia | 5.5.0 | `.config/noctalia/` 结构、`settings.toml` 状态键（5.5.0 起 `app_icon_colorize`、`dock.monitors`、`workspaces.show_all_outputs` 废弃） |
| kitty | 0.49.2 | `.config/kitty/kitty.conf` 选项 |
| mpv | 0.41.0 | `mpv.conf` 选项、`script-opts/uosc.conf` |
| KOReader | 2026.07.1 | `settings.reader.lua`、`defaults.lua`、插件目录 |
| Sioyek | 2.0.0 | `prefs.config` 共享键 |
| Zed | 1.28.1 | `settings.json` 键、snippet JSON 结构 |
| Zen | 1.24.2b | `prefs.js` 白名单、`profiles.ini` 结构 |
| Neovim | 0.12.6 | 插件 API、LSP `vim.lsp.config` 结构 |
| Micro | 2.0.15 | `settings.json` 键、`bindings.json` action |
| fcitx5 | 5.1.23 | `profile`/`config` 选项名 |
| SDDM + Sugar Candy | 0.21.0 / 模块 | `theme.conf`、Qt6 QML API |
| OBS Studio | 33.0.1 | `basic/profiles/`、`basic/scenes/` JSON 结构 |
| Yazi | 26.9.1 | `yazi.toml` 键（`[opener]` 列表、`[open].prepend_rules` 顺序）、`keymap.toml` 键 |
| Starship | 1.27.0 | `starship.toml` 模块 |
| Clash Verge Rev | 2.5.8 | 扩展脚本 API（`main(config)`） |
| Git | 2.56.0 | `.gitconfig` 段名 |
| zsh | 5.9.2 | rc 加载顺序（`.zshenv` → `.zshrc`） |

## 明确不进入公开仓库

SSH/GPG 密钥、浏览器目录、Clash profiles、NetworkManager connections、
`~/.omp` 运行状态（agent.db、logs、install-id、sessions）、Cookie、登录数据库、
历史、日志和缓存必须通过密码管理器或加密备份单独迁移，不是本公开仓库的恢复输入。
`~/.omp` 中可入库的仅限 `agent/config.yml`、`agent/models.yml`（API 密钥只写
环境变量名，绝不写明文）和 `agent/themes/*.json`；其余任何 `.omp` 内容均被
`audit.sh` 拒绝。
同理，`~/.pi` 可入库的仅限 `agent/settings.json`、`agent/models-store.json` 与
`agent/npm/package.json`；`agent/auth.json`（含在线 OAuth 令牌与 API 密钥）、
`agent/sessions/` 会话记录、`agent/npm/node_modules/` 一律排除，`settings.json`
中的 `deviceId` 会被剥掉，其余任何 `.pi` 内容均被 `audit.sh` 拒绝。

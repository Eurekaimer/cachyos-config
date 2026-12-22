# veneraplus：VeneraPlus 可移植设置与书源同步

本模块是仓库的**可选模块**，只负责 VeneraPlus 的可移植设置和真正可用的漫画书源，
不把用户数据、账号凭据、缓存、日志或未授权再分发的第三方脚本放进仓库。
入口遵循仓库模块规范：

```bash
./scripts/module.sh install veneraplus --dry-run   # 预览，不改任何文件
./scripts/module.sh install veneraplus             # 恢复设置并同步 10 个书源
./scripts/module.sh status veneraplus              # 检查书源文件是否存在
./scripts/module.sh install veneraplus --check     # 校验设置 JSON 与书源 SHA-256
./scripts/module.sh uninstall veneraplus           # 只移除未修改的模块书源
```

也可以直接执行 `./modules/veneraplus/install.sh`（参数相同）。

## 本机观测事实（采集基线）

- 应用：VeneraPlus `3.2.3-43`（解包目录 `.PKGINFO` 记录的包名 `venera-plus`，并非通过 pacman 安装）。本机通过
  `~/.local/opt/venera-plus` 下的包目录运行，桌面入口为
  `~/.local/share/applications/venera-plus.desktop`；应用本体不在
  `packages/` 清单中，是否安装由用户决定，本模块不修改系统软件包。
- 数据目录：`~/.local/share/com.github.veneraworks.veneraplus`
  （脚本默认遵循 `$XDG_DATA_HOME`，也可用 `VENERAPLUS_DATA_DIR` 覆盖）。
- 设置文件：`appdata.json`、`syncdata.json`、`implicitData.json`。应用退出时会
  把内存状态写回这些文件，因此**恢复前必须完全退出 VeneraPlus**；安装脚本检测到
  `venera-plus` 进程时会拒绝执行（`--dry-run` 仅警告）。
- 活动书源：`comic_source/` 下有 10 个 `.js` 脚本（见下表）。目录里还有
  `copy_manga.data`、`happy.data` 等应用生成的侧车状态，以及 `local_path`、
  数据库、日志、`comic_source_blacklist/` 和 `agent-memory.md`，这些均属于本机用户数据，
  **不进入本模块、也不会被恢复脚本覆盖**。

## 恢复内容

### 1. 可移植设置（只合并可移植键）

| 快照文件 | 目标文件 | 恢复行为 |
| --- | --- | --- |
| `settings/appdata.json` | `$DATA_DIR/appdata.json` | 把快照 `settings` 中的可移植键合并进现有文件；保留已有根字段和所有非可移植键 |
| `settings/syncdata.json` | `$DATA_DIR/syncdata.json` | 同上；仅包含应用当前同步策略会导出的可移植设置 |
| `settings/implicitData.json` | `$DATA_DIR/implicitData.json` | 只合并 `librarySection`；保留已有同步选项、收藏目录和设备标识 |

目标文件不存在时按快照创建；目标文件存在但不是合法 JSON 对象时，脚本报错并保持
原文件不动，绝不会覆盖损坏的数据方便后续检查。

**排除的用户数据与机器相关字段**（快照和合并逻辑都不会写入）：

- 账号与凭据：`bangumiAccessToken`、`bangumiUsername`、`bangumiBindings`、
  `bangumiCustomServers`、WebDAV/备份/远程存储账号配置（`webdav`、`backupWebdav`、
  `webdavComicLibrary`、`remoteStorageAccounts`）；现有值原样保留在本机。
- 使用记录与个人偏好：搜索历史（根字段 `searchHistory`、`searchHistoryOrders`、
  `nextSearchHistoryOrder`、`searchHistoryEntries`）、`favorites`、`quickFavorite`、
  `readingFolder`、`explore_pages`、`categories`、`searchSources`、`searchShortcuts`、
  `defaultSearchTarget`、屏蔽词及规则、`comicSpecificSettings`、
  `comicLayoutDetections`、`deviceSpecificSettings`、`customImageProcessing`。
- 机器标识：`deviceId`（新机器留空，应用启动时自动生成新 UUID）。
- 书源仓库地址/来源记录：`comicSourceRepositories`、`comicSourceOrigins`。
- 文件级用户数据：`history.db`、`local.db`、`local_favorite.db`、`cookie.db`、
  `cache.db`、`logs.txt`、`logs.previous.txt`、`downloading_tasks.json`、
  `window_placement`、`local_path`、`comic_source/*.data`、
  `comic_source_blacklist/`、`agent-memory.md`。

保留阅读器模式/亮度/分页、主题与语言（`zh-CN`）、缓存与下载线程等。
不修改设备锁、证书校验、同步、DNS 或代理。启用 dae 时通常不需要显式代理；
需要兼容入口时先按 [dae 手册](../../docs/zh-CN/dae/README.md) 验证本机 Glider。

### 2. 书源同步（10/10 全部列出）

书源脚本属于第三方内容，三个上游仓库中：

- `venera-app/venera-configs` 未声明许可证（无 `LICENSE` 文件）；
- `handahao666-boop/venera_comic_source` 根目录未声明统一许可证（README 声明仅供个人学习研究）；
- `NONO-ChisaKotegawa/venera-sources` 为 MIT。

为避免把许可不清晰的脚本再分发进本仓库，**所有书源统一不 vendor**：`sources.tsv`
固定仓库、提交（40 位 SHA）、上游路径与文件 SHA-256；安装时从
`https://raw.githubusercontent.com/<repo>/<commit>/<path>` 下载到临时目录，校验
SHA-256 和脚本内 `key = "..."` 后才原子移动到 `comic_source/`。因此恢复结果与采集时
逐字节一致，也完全不依赖上游 `main` 分支的后续变化。

| key | 名称 | 版本 | 本地文件名 | 上游仓库 @ 固定提交 | 上游路径 |
| --- | --- | --- | --- | --- | --- |
| `Komiic` | Komiic | 1.0.8 | `handahao666-boop_venera_comic_source__komiic_dual.js` | `handahao666-boop/venera_comic_source@51678d65cc0a5682ff3b8f2f31383a13972e2048` | `komiic_dual.js` |
| `ManHuaGui` | 漫画柜 | 1.2.1 | `manhuagui.js` | `venera-app/venera-configs@a04e05591f7832f7166d6660546613c114d6738a` | `manhuagui.js` |
| `goda` | GoDa漫画 | 1.2.1 | `goda.js` | `venera-app/venera-configs@a04e05591f7832f7166d6660546613c114d6738a` | `goda.js` |
| `guazimanhua` | 瓜子漫画 | 1.0.0 | `NONO-ChisaKotegawa_venera-sources__guazimanhua.js` | `NONO-ChisaKotegawa/venera-sources@0641a2795720cbac8c327690bc707914264f22ad` | `guazimanhua.js` |
| `hipmh` | 嗨皮漫画 | 1.1.0 | `NONO-ChisaKotegawa_venera-sources__hipmh.js` | `NONO-ChisaKotegawa/venera-sources@0641a2795720cbac8c327690bc707914264f22ad` | `hipmh.js` |
| `manwame` | 漫蛙漫画 | 2.0.0 | `NONO-ChisaKotegawa_venera-sources__manwame.js` | `NONO-ChisaKotegawa/venera-sources@0641a2795720cbac8c327690bc707914264f22ad` | `manwame.js` |
| `mxs` | 漫小肆 | 1.0.0 | `mxs.js` | `venera-app/venera-configs@a04e05591f7832f7166d6660546613c114d6738a` | `mxs.js` |
| `mycomic` | MYCOMIC | 1.1.0 | `mycomic.js` | `venera-app/venera-configs@a04e05591f7832f7166d6660546613c114d6738a` | `mycomic.js` |
| `wmanhua` | W漫画 | 1.1.0 | `NONO-ChisaKotegawa_venera-sources__wmanhua.js` | `NONO-ChisaKotegawa/venera-sources@0641a2795720cbac8c327690bc707914264f22ad` | `wmanhua.js` |
| `yymanhua` | YY漫画 | 1.0.1 | `NONO-ChisaKotegawa_venera-sources__yymanhua.js` | `NONO-ChisaKotegawa/venera-sources@0641a2795720cbac8c327690bc707914264f22ad` | `yymanhua.js` |

每个文件的 SHA-256 见 `sources.tsv`；这 10 个文件覆盖了采集时本机
`comic_source/` 里的全部活动 `.js` 书源。恢复不会删除用户后来自己安装的其他书源，
也不会碰 `comic_source/*.data` 侧车文件或黑名单目录。

## 安全与备份

1. **先验证再改线上文件**：先校验 3 个设置快照 JSON；随后把 10 个书源下载/复制到
   `$DATA_DIR/.veneraplus-restore.XXXXXXXX` 临时目录，逐个校验 SHA-256 和脚本 `key`。
   任意一步失败直接退出，现有数据目录保持不变。
2. **只备份受管文件**：正式写入前把现有的 `appdata.json`、`syncdata.json`、
   `implicitData.json` 以及 10 个目标书源（存在才备份）复制到
   `~/.local/state/cachyos-config/module-backups/veneraplus/`。每次安装清空旧备份，
   只保留一代；不备份数据库、缓存、日志或书源 `.data` 文件。可用
   `VENERAPLUS_BACKUP_DIR` 覆盖备份目录。
3. **原子替换**：设置由 `merge_settings.py` 写同目录临时文件后 `os.replace`；书源下载
   完成后在同一文件系统内 `mv -f` 到目标位置。
4. **现有用户数据保留**：对已有 `appdata.json`/`syncdata.json` 只合并快照里的可移植键，
   不清空搜索历史、收藏、阅读记录、Bangumi 凭据、WebDAV 账号、`deviceId` 等；
   `implicitData.json` 也只覆盖快照列出的键，保留 `syncDeviceId` 等本机同步身份。
5. 应用运行期间拒绝恢复，避免退出时内存中的旧状态覆盖刚恢复的 `appdata.json`。

## 前置条件与依赖

- Linux，用户身份运行（不要用 root）。
- 已安装 VeneraPlus；安装与否不影响脚本写入数据目录，但应用安装后才能验证书源加载。
  从[上游发行页](https://github.com/Venera-Works/Venera-Plus/releases)选择对应架构的 Linux 包，
  不要用其他 Venera 分支替代。本机使用 Arch 包解压版，依赖 `gtk3` 和 `webkit2gtk-4.1`。
  仅在确认包来源和校验值后，对空目录执行（`pkg` 设为下载文件的绝对路径）：

  ```bash
  dest="$HOME/.local/opt/venera-plus"
  mkdir -p ~/.local/opt ~/.local/bin
  mkdir "$dest" && bsdtar -xf "${pkg:?请先设置 pkg}" -C "$dest" &&
    test -x "$dest/usr/bin/venera-plus_pkg/venera-plus" &&
    ln -s "$dest/usr/bin/venera-plus_pkg/venera-plus" ~/.local/bin/venera-plus
  ```

  首次运行 `~/.local/bin/venera-plus`，正常退出后再恢复。已有安装时跳过解包。
- 命令依赖：`bash`、`python3`、`sha256sum`、`curl`（离线 `--source-dir` 模式不需要
  `curl`）。仓库的 `scripts/audit.sh` 会检查模块脚本语法与 ShellCheck。

## 选项

```text
--dry-run          只打印将执行的命令和书源校验信息，不改任何文件
--check            只读校验：检查 10 个书源 SHA-256 与 3 个设置 JSON；有缺失/不匹配时返回非零
--source-dir DIR   离线恢复：从 DIR 读取与 sources.tsv 目标文件名同名的脚本，仍逐个校验 SHA-256
-h, --help         显示帮助
```

环境变量：

- `VENERAPLUS_DATA_DIR`：覆盖数据目录（默认 `${XDG_DATA_HOME:-$HOME/.local/share}/com.github.veneraworks.veneraplus`）。
- `VENERAPLUS_BACKUP_DIR`：覆盖模块备份目录。

`--source-dir` 适合网络不可用或想从另一台机器的已备份 `comic_source/` 恢复；文件名必须
与目标文件名一致，且内容必须通过固定 SHA-256 校验，不会接受被篡改或不同版本的脚本。

## 恢复后的验证

```bash
./scripts/module.sh install veneraplus --check
./scripts/module.sh status veneraplus
python3 -m json.tool ~/.local/share/com.github.veneraworks.veneraplus/appdata.json >/dev/null
```

然后启动 VeneraPlus：

1. 打开「漫画源」页，应能看到上表的 10 个书源且无重复 key；如果之前在应用里手动
   更新过某个书源，先退出应用再运行模块，避免应用写回旧版本。
2. 打开设置检查主题、语言、阅读器模式、代理等已恢复；搜索历史/收藏/账号如原本存在
   应保持原样；全新机器需要用户自己登录 Bangumi、配置 WebDAV/远程存储和本地漫画目录。
3. 仓库发布前可运行 `./scripts/audit.sh` 做仓库级检查（本模块不自动运行它）。

## 卸载

```bash
./scripts/module.sh uninstall veneraplus
```

卸载**只删除** `sources.tsv` 中、当前 SHA-256 仍与固定清单一致的 10 个书源文件；
如果某个书源已被用户在应用内更新或手工修改，会保留并给出警告。设置文件、全部用户数据、
`comic_source/*.data` 侧车和模块备份都保留。需要回滚设置或书源时，可手动从
`~/.local/state/cachyos-config/module-backups/veneraplus/` 复制对应文件回数据目录
（该目录是安装前的受管文件备份，不是完整用户数据备份）。

## 模块文件结构

```text
modules/veneraplus/
├── README.md                 # 本文件
├── install.sh                # 预览、恢复设置与书源、--check
├── uninstall.sh              # 安全卸载未修改的模块书源
├── installed-check           # 10 个书源路径，供 scripts/module.sh list 使用
├── merge_settings.py         # 原子合并可移植设置，保留已有用户数据
├── sources.tsv               # 10 个书源的固定上游仓库/提交/SHA-256 清单
└── settings/
    ├── appdata.json          # appdata 可移植设置（已清洗）
    ├── syncdata.json         # syncdata 可移植设置（已清洗）
    └── implicitData.json     # implicitData 可移植键（已清洗）
```

## 维护与重新采集（给后续模型/维护者）

### 更新设置快照

**不要**直接复制线上 `appdata.json`，其中含 `bangumiAccessToken`、`bangumiUsername`、
`deviceId`、`searchHistory`、`favorites`、`readingFolder` 等个人信息。先退出 VeneraPlus，
仅按现有快照的键提取值，新增字段必须人工审查。执行目录为仓库根：

```bash
DATA="$HOME/.local/share/com.github.veneraworks.veneraplus"
out=$(mktemp -d)
for f in appdata.json syncdata.json implicitData.json; do
  jq --slurpfile model "modules/veneraplus/settings/$f" '
    def allowed($keys): with_entries(select(.key as $k | $keys | has($k)));
    if $model[0] | has("settings") then
      {settings: (.settings | allowed($model[0].settings)), searchHistory: []}
    else allowed($model[0]) end
  ' "$DATA/$f" > "$out/$f" || break
done
diff -ru modules/veneraplus/settings "$out"
```

逐项检查值，不要将自定义地址、凭据、历史或本机路径入库。确认后覆盖 `modules/veneraplus/settings/` 下对应文件，并运行
`./scripts/module.sh install veneraplus --check` 与 `./scripts/audit.sh`。

### 更新书源清单

1. 先确认新机器/当前机器 `comic_source/*.js` 的全部活动书源都在 `sources.tsv` 中；
   本基线为 10 个，缺一不可。
2. 对每个上游仓库选定提交后，使用固定提交下载并计算哈希，同时确认脚本声明的 `key`：

```bash
URL="https://raw.githubusercontent.com/<owner>/<repo>/<commit>/<path>"
tmp=$(mktemp)
curl -fsSL "$URL" -o "$tmp"
sha256sum "$tmp"
grep -E '^[[:space:]]*key[[:space:]]*=' "$tmp"
rm -f "$tmp"
```

3. 更新 `sources.tsv` 对应行的 `github_repo`、40 位 `commit`、`upstream_path`、`sha256`；
   不要提交下载下来的 `.js` 文件。若上游已删除该提交或无法访问，使用 `--source-dir`
   从保留的本地副本恢复，并保持哈希与清单一致。
4. 运行 `./scripts/module.sh install veneraplus --dry-run` 与 `--check`；实际恢复在
   完全退出 VeneraPlus 后进行。

## 与仓库恢复流程的集成

本模块是可选模块，**不修改** `scripts/restore-all.sh`、`configs/apps/`、
`manifests/home-paths.txt` 或 `packages/` 清单（这些由仓库其他部分拥有）。新机器上的
推荐顺序：

1. 按仓库主流程安装系统与桌面配置。
2. 安装 VeneraPlus（参考上面的解包方式；请先与用户确认包操作）。
3. 确保应用完全退出，运行：

   ```bash
   ./scripts/module.sh install veneraplus
   ./scripts/module.sh install veneraplus --check
   ```

4. 启动 VeneraPlus，确认 10 个书源出现；如需要 Bangumi 同步、WebDAV、本地漫画目录
   （`local_path`）或代理端口调整，在应用内由用户自行配置，这些不随可移植快照分发。

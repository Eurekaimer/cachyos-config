# obsidian：安全恢复 Obsidian 设置、插件配置、主题与字体

本模块把当前主机 `~/Documents/Github/Obsidian` 中**不含私人数据**的 Obsidian 配置
整理成可审阅的净版 payload，并通过资产清单与 SHA-256 校验，从可信的本地
`.obsidian-shared` 快照导入第三方插件、主题和字体资源。

设计目标：

- 不把任何笔记正文、同步凭据、登录信息、个人书签、窗口布局或最近打开记录放进仓库；
- **不在本仓库分发**第三方插件的 `main.js`、`styles.css`，主题的 `theme.css`，
  内嵌字体的 `bundled-fonts.css` 或字体二进制文件；
- 安装/重装/卸载不覆盖或删除未知插件 `data.json`、未知插件目录或无关的
  `.obsidian-shared` 内容。

入口是 `scripts/module.sh`，脚本只读写 Obsidian 库的配置目录，不改系统包、不改笔记文件。

## 检查到的库与配置

`~/Documents/Github/Obsidian` 本身是一个库，下面还有 7 个可单独打开的库：
`Working`、`Math`、`CS`、`Research`、`Soul`、`Archive`、`SocialScience`。
各库通过相对符号链接共用仓库根目录的 `.obsidian-shared/`。

逐库检查结果：

| 位置 | 配置方式 | 专属文件 | 本模块处理 |
|---|---|---|---|
| 根目录 `.obsidian/` | 全部指向 `.obsidian-shared/` 的符号链接 | 无 | 恢复共享配置并重连符号链接 |
| `Archive/`、`CS/`、`Math/`、`Research/`、`SocialScience/`、`Soul/` | 全部指向共享配置，使用 `other` 插件变体 | 其中 `CS`/`Math`/`Soul` 有 `workspace.json` | 只恢复共享配置与符号链接；**不恢复** `workspace.json` |
| `Working/` | 指向共享配置，使用 `working` 插件变体 | `workspace.json`、`workspaces.json`、`bookmarks.json`、`daily-notes.json` | 只恢复 `daily-notes.json`；**不恢复**工作区与书签 |
| `.obsidian-shared/` | 共享设置、插件、主题、片段、字体、vimrc | `variants/` 两套插件开关 | 恢复自写配置；第三方资产按清单校验导入 |

有独立配置文件的是 `CS`、`Math`、`Soul`、`Working` 四个库（`workspace.json` 属私人
使用痕迹，不接管）；根目录与另外三个库只有共享配置。

## 仓库内 payload 与外部资产的分工

### 仓库内保留的内容（可公开审阅的配置）

| 路径 | 内容 |
|---|---|
| `payload/app.json` | 自动更新内部链接、拼写检查、Vim 模式、属性显示、附件目录等 |
| `payload/appearance.json` | 默认主题 `moonstone`、18px 正文、字体族、5 个启用片段 |
| `payload/backlink.json` | 文档内反链 |
| `payload/command-palette.json` | 命令面板固定项 |
| `payload/graph.json` | 关系图配色/力导向设置 |
| `payload/hotkeys.json` | 快捷键映射 |
| `payload/page-preview.json` | 页面预览 |
| `payload/templates.json` | 模板目录 `Templates` |
| `payload/types.json` | 属性类型（评分、年份、Bangumi 字段等） |
| `payload/webviewer.json` | 内置网页查看器设置 |
| `payload/vimrc` | Obsidian Vim 键位，对齐 Neovim 常用映射 |
| `payload/variants/community-plugins.{other,working}.json` | 两套社区插件启用列表 |
| `payload/variants/core-plugins.{other,working}.json` | 两套核心插件开关；`Working` 额外启用日记 |
| `payload/snippets/{note-headings,codeblock-minimal,tasklist-no-strikethrough,key}.css` | 面向本库编写的 CSS 片段 |
| `plugin-data/<插件 ID>/data.json` | 10 个插件的净化设置（**仅目标不存在时写入**，从不覆盖已有） |
| `vault-extras/Working/daily-notes.json` | Working 日记设置：目录 `Diary`、格式 `YYYY/MM/YYYY-MM-DD`、模板 `Templates/Diary_Template` |

插件变体规则：

- 根库、`Archive`、`CS`、`Math`、`Research`、`SocialScience`、`Soul` → `other`
- `Working` → `working`（额外启用 Calendar 与 Day Planner，并启用核心日记插件）

### 通过 `manifest.tsv` 导入的第三方资产（45 个文件）

仓库不保存这些文件本身，只保存相对路径与 SHA-256 清单：

| 类别 | 内容 | 数量 |
|---|---|---|
| 社区插件 | `main.js`、`styles.css`、`manifest.json` 与上游 `LICENSE`（不含 `data.json`） | 10 个目录 / 26 个文件 |
| 主题 | 6 套主题的 `manifest.json`、`theme.css` | 12 个文件 |
| 字体与内嵌字体片段 | 3 个 `.woff2` 子集、3 个 OFL 许可文本、`snippets/bundled-fonts.css` | 7 个文件 |
| `plugin-data` | 10 个插件的净化 `data.json` 设置模板（在仓库 `plugin-data/` 内，不走清单） | 10 个文件 |

第三方插件清单：

| 插件 ID | 快照版本 | 上游/作者 |
|---|---|---|
| `calendar` | 1.5.10 | Liam Cain (`liamcain/obsidian-calendar-plugin`) |
| `obsidian-day-planner` | 0.24.0 | James Lynch / Ivan Lednev (`ivan-lednev/obsidian-day-planner`) |
| `obsidian-image-auto-upload-plugin` | 4.1.0 | renmu123 (`renmu123/obsidian-image-auto-upload-plugin`) |
| `obsidian-latex-suite` | 1.14.7 | artisticat (`artisticat1/obsidian-latex-suite`) |
| `obsidian-linter` | 1.35.0 | Victor Tao / platers (`platers/obsidian-linter`) |
| `obsidian-minimal-settings` | 8.1.1 | kepano (`kepano/obsidian-minimal`) |
| `obsidian-style-settings` | 1.0.9 | mgmeyers (`mgmeyers/obsidian-style-settings`) |
| `text-snippets-obsidian` | 0.1.2 | Ariana Khitrova |
| `vault-display` | 1.0.0 | 本库自用本地插件 |
| `obsidian-vimrc-support` | 0.10.2 | esm |

> `vault-display` 是本地自用小插件（恢复窗口缩放 1.5 与正文字号），其 `main.js`
> 也不放入仓库；若来源快照没有它，安装器会报缺失，需从原库快照补齐或在来源中移除
> 对应条目。来源中必须保留随插件/字体附带的许可证文件（如 `LICENSE`、`LICENSE-*.txt`），
> 安装器会一并校验并导入。

主题清单：

| 主题 | 快照版本 | 上游/作者 |
|---|---|---|
| AnuPpuccin | 1.5.0 | AnubisNekhet (`AnubisNekhet/AnuPpuccin`) |
| Blue Topaz | 2026011402 | WhyI & Pkmer (`PKM-er/Blue-Topaz_Obsidian-css`) |
| Border | 1.13.6 | Akifyss (`Akifyss/obsidian-border`) |
| Minimal | 8.1.7 | kepano (`kepano/obsidian-minimal`) |
| Obsidian Nord | 0.2.0 | insanum (`insanum/obsidian_nord`) |
| Primary | 2.10.0 | Cecilia May (`ceciliamay/obsidianmd-theme-primary`) |

当前 `appearance.json` 的 `cssTheme` 为空，表示仍使用 Obsidian 默认外观；主题文件只
安装到库中，不会擅自切换主题。安装后可在 **设置 → 外观 → 主题** 手动切换。

## 第三方资产来源：`--source-dir`

`--source-dir` 必须指向一份可信的 `.obsidian-shared` 目录（也可以传包含
`.obsidian-shared` 的笔记库根目录，脚本会自动识别）。该目录需要包含原笔记库中的
插件源码、主题 CSS、字体与 `bundled-fonts.css`，并有随附许可证文件。本模块只做
**本地校验导入**，不自动从网络下载，避免上游链接漂移或导入未校验文件。常见来源：

- 新机器上先克隆原笔记仓库，再把其 `.obsidian-shared` 作为来源；
- 从原机器导出的受信任 `.obsidian-shared` 备份；
- 如果目标库本身已有一份完整的 `.obsidian-shared`，可以省略 `--source-dir`，
  安装器会默认从目标共享目录校验，不会凭空下载或改写未通过校验的资产。

### 校验规则

`manifest.tsv` 每行是 `SHA-256<TAB>.obsidian-shared 下的相对路径`。安装器在**修改任何
文件之前**完成全部校验：

```text
若源文件缺失或 SHA-256 不一致 -> 立即报错退出，不写入任何配置。
```

手动复核来源快照：

```bash
cd ~/Documents/Github/cachyos-config
sed '/^#/d' modules/obsidian/manifest.tsv |
while IFS=$'\t' read -r sum rel; do
    printf '%s  %s\n' "$sum" "$rel"
done | (cd "$SOURCE_DIR" && sha256sum -c -)
```

`SOURCE_DIR` 例如 `$HOME/Documents/Github/Obsidian/.obsidian-shared`。该命令只读，不会
修改来源或目标。

## 明确不恢复 / 已净化的内容

| 文件/字段 | 原因 | 处理 |
|---|---|---|
| 所有 `.md` 笔记、附件、模板正文 | 私人内容 | 完全不纳入模块 |
| `**/.obsidian/workspace.json`、`Working/.obsidian/workspaces.json` | 最近打开文件、标签页布局、笔记标题等个人使用痕迹 | 不恢复；Obsidian 启动后自动生成新工作区 |
| `Working/.obsidian/bookmarks.json` | 含个人站点书签 | 不恢复 |
| `plugin-data/obsidian-image-auto-upload-plugin/data.json` 的 `uploadedImages` | 原文件含加密块、Windows 用户路径、私人图片仓库 URL 和上传历史 | 净化为空数组 `[]`；仅保留本地 PicGo 服务字段 |
| 任何账号、同步 token、密码、密钥、登录数据库、阅读历史 | 私密/凭据 | 不纳入模块 |

净化后的图片上传配置关键字段：

```json
{
  "uploader": "PicGo",
  "uploadServer": "http://127.0.0.1:36677/upload",
  "deleteServer": "http://127.0.0.1:36677/delete",
  "uploadedImages": []
}
```

该插件默认需要本机运行 PicGo/PicList 的 HTTP 服务；本模块不安装或配置 PicGo，也不会
自动上传图片。不想使用可在社区插件列表中关闭。

## 环境与前置条件

- Linux（按当前 CachyOS 桌面环境编写）。
- 目标库根目录已存在。默认 `$HOME/Documents/Github/Obsidian`；新机器可先克隆笔记
  仓库，或用 `--root` 指向已有库。
- 已安装 Obsidian 本体（本模块不安装软件包）。Flatpak/Snap 沙箱版本需确保能访问目标库。
- 一份可信的 `.obsidian-shared` 来源目录（见上节），用于校验导入第三方资产。
- **安装或卸载前完全退出 Obsidian**。脚本检测到 `obsidian` 进程会拒绝执行，避免退出时
  覆盖设置。
- 不能以 root 运行，必须以目标桌面用户执行。

## 安装

```bash
cd ~/Documents/Github/cachyos-config

# 预览（仍会校验来源资产，但不改文件）
./scripts/module.sh install obsidian \
  --source-dir "$HOME/Documents/Github/Obsidian/.obsidian-shared" \
  --dry-run

# 正式恢复（默认目标 ~/Documents/Github/Obsidian）
./scripts/module.sh install obsidian \
  --source-dir "$HOME/Documents/Github/Obsidian/.obsidian-shared"

# 目标库在其他位置
./scripts/module.sh install obsidian \
  --root /path/to/Obsidian \
  --source-dir /path/to/trusted/.obsidian-shared

# 目标 .obsidian-shared 已是完整可信快照时可省略 --source-dir
./scripts/module.sh install obsidian --root /path/to/Obsidian
```

脚本行为（顺序固定）：

1. 检查目标根目录存在，且不是 `/` 或用户家目录；检查 Obsidian 未运行。
2. 确定来源目录并核对 `manifest.tsv` 中的全部 SHA-256；任一缺失/不一致立即停止。
3. 预检目标路径：文件目标若是真实目录会拒绝覆盖；`.obsidian` 若是符号链接/文件会
   拒绝处理；各库已存在的真实 `plugins`、`snippets`、`themes` 目录会在后面保留。
4. 首次安装时（备份目录不存在），把**将被覆盖且内容不同**的现有文件/符号链接备份到
   `$HOME/.local/state/cachyos-config/module-backups/obsidian/`。只备份受管路径，
   不备份整棵 `.obsidian-shared`，也不备份未知内容；重复安装保留原始备份。
5. **合并**写入 `.obsidian-shared/`，不删除已有内容：
   - 写入本模块 `payload/` 中的共享设置、变体、自写片段和 vimrc；
   - `plugin-data/<id>/data.json` 仅在目标不存在时写入；目标已有则原样保留并提示；
   - 从 `--source-dir` 复制通过校验的第三方资产；目标已有相同 SHA-256 时跳过。
6. 为根库和所有已存在的已知子库创建/更新相对符号链接；不存在的子库不会创建。
   若某个库的 `.obsidian/plugins`（或 `snippets`、`themes`）是真实目录，脚本会保留该
   目录并警告，不会替换或删除其中的未知内容。
7. 若 `Working` 存在，复制 `daily-notes.json`（已有旧文件已先备份）。
8. 验证关键共享配置与根库链接存在后输出结果。

安装后的当前仓库布局类似：

```
Obsidian/
├── .obsidian-shared/            # 自写配置 + 校验导入的插件/主题/字体，未知内容原样保留
├── .obsidian.vimrc -> .obsidian-shared/vimrc
├── .obsidian/
│   ├── app.json -> ../.obsidian-shared/app.json
│   ├── appearance.json -> ../.obsidian-shared/appearance.json
│   ├── community-plugins.json -> ../.obsidian-shared/variants/community-plugins.other.json
│   ├── plugins -> ../.obsidian-shared/plugins
│   ├── themes -> ../.obsidian-shared/themes
│   └── ...（其余共享条目）
└── Working/（存在时）
    ├── .obsidian.vimrc -> ../.obsidian-shared/vimrc
    └── .obsidian/
        ├── community-plugins.json -> ../../.obsidian-shared/variants/community-plugins.working.json
        ├── daily-notes.json            # 本模块恢复的日记设置
        └── ...（其余共享条目）
```

安装不会创建不存在的 `Working`、`Math` 等目录，也不会写入任何 `.md`。工作区文件
`workspace.json` 不会被动，目标库已有个人布局会保留。

## 验证

```bash
./scripts/module.sh status obsidian
```

默认路径下应全部显示 `present`。手动检查：

```bash
root="$HOME/Documents/Github/Obsidian"

test -f "$root/.obsidian-shared/appearance.json"
readlink "$root/.obsidian/appearance.json"
# 期望：../.obsidian-shared/appearance.json
readlink "$root/.obsidian/plugins"
# 期望：../.obsidian-shared/plugins
readlink "$root/.obsidian.vimrc"
# 期望：.obsidian-shared/vimrc
readlink "$root/Working/.obsidian/community-plugins.json"
# 期望：../../.obsidian-shared/variants/community-plugins.working.json

# 核对 45 个第三方资产与清单一致
sed '/^#/d' modules/obsidian/manifest.tsv |
while IFS=$'\t' read -r sum rel; do
    printf '%s  %s\n' "$sum" "$rel"
done | (cd "$root/.obsidian-shared" && sha256sum -c -)

# 确认没有把第三方代码/字体/私人数据放进仓库
find modules/obsidian/payload modules/obsidian/plugin-data -type f | sort
! find modules/obsidian -type f \( -name 'main.js' -o -name 'theme.css' -o -name '*.woff2' -o -name 'bundled-fonts.css' \) | grep -q .

# 图片上传历史应为空
jq '.uploadedImages | length' "$root/.obsidian-shared/plugins/obsidian-image-auto-upload-plugin/data.json"
# 期望：0
```

启动 Obsidian 后逐项确认：

1. 打开根库或子库，首次会弹出信任提示；选择信任该库，并在
   **设置 → 第三方插件** 中关闭受限模式。重启或重载库后应出现 10 个社区插件。
2. **设置 → 编辑器**：Vim 模式已开启、拼写检查开启、正文行宽/属性显示与 `app.json` 一致。
3. **设置 → 外观**：正文字号 18px，字体族指向 Monaspace Xenon / 霞鹜文楷；片段列表含
   `bundled-fonts`、`note-headings`、`codeblock-minimal`、`tasklist-no-strikethrough`、
   `key`。主题下拉可见 6 套主题；默认仍为当前 `appearance.json` 的空主题。
4. **Working 库**（如存在）：日历与 Day Planner 出现在侧栏/命令面板；日记设置指向
   `Diary`，格式 `YYYY/MM/YYYY-MM-DD`。
5. **LaTeX Suite**：正文输入 `mk` 后按 Tab 应生成行内公式；Linter 只在保存时格式化。
6. **Vault Display**：桌面端缩放回到约 1.5 级别；若没有立刻变化，重启 Obsidian 一次。
7. **图片自动上传**：默认不上传；只有本机 PicGo 服务在 `127.0.0.1:36677` 运行时才可用，
   历史列表为空是预期结果。

## 排错

| 现象 | 原因 | 处理 |
|---|---|---|
| 提示“缺少第三方资产来源” | 默认目标 `.obsidian-shared` 不存在，且未给 `--source-dir` | 用 `--source-dir` 指向可信 `.obsidian-shared`（或含它的笔记库根目录） |
| 提示“源资产缺失”或“SHA-256 不匹配” | 来源目录不是原封不动的快照、版本不同或文件损坏 | 换用完整可信快照；不要手工改来源文件；先用上面的 `sha256sum -c` 复核 |
| 安装时报 Obsidian 正在运行 | Electron 进程仍在后台 | 完全退出 Obsidian，确认 `pgrep -x obsidian` 无输出后重试 |
| 某个库提示“保留已有的本地目录” | 该库已有真实 `plugins`/`snippets`/`themes` 目录 | 脚本按安全策略不覆盖；先备份/整理该目录，或改用共享布局后重跑 |
| 打开库后插件列表为空/提示受限模式 | Obsidian 默认不加载社区插件 | 信任该库，关闭受限模式，重启 Obsidian |
| 工作区/最近文件变了 | 本模块不恢复 `workspace.json` 和 `workspaces.json` | 正常现象；Obsidian 会重新生成布局 |
| 主题列表有主题但外观没变 | 当前 `appearance.json` 的 `cssTheme` 为空 | 在 **设置 → 外观** 手动选择；或按需改配置后重启 |
| 字体回退到系统字体 | `bundled-fonts.css` 或字体未成功导入/系统没有同名字体 | 确认 `--source-dir` 有 `fonts/` 与 `snippets/bundled-fonts.css`，校验通过 |
| 图片上传失败 | PicGo/PicList 未运行或端口不是 36677 | 启动本地 PicGo HTTP 服务；不要填远程地址或把凭据写进模块 |
| `status` 显示 missing，但用了自定义 `--root` | `installed-check` 只检查默认路径 | 在自定义目录手工运行上面的验证命令 |

## 卸载

```bash
# 先预览
./scripts/module.sh uninstall obsidian --dry-run

# 正式卸载（默认目标）
./scripts/module.sh uninstall obsidian

# 自定义目标
./scripts/module.sh uninstall obsidian --root /path/to/Obsidian
```

卸载规则（安全优先）：

- 首次安装备份过的文件/符号链接（`.obsidian-shared` 内的受管配置、资产、
  `.obsidian` 条目、`.obsidian.vimrc`、`Working/.obsidian/daily-notes.json`）按备份恢复；
- 没有备份或安装前不存在的路径：只删除**内容与模块 payload 完全一致**的受管文件、
  SHA-256 与清单一致的资产，以及指向共享配置的预期符号链接；
- 内容已被用户修改的普通文件、非模块符号链接、真实目录（例如本地 plugins 目录）会保留
  并打印警告；
- **插件 `data.json` 一律不删除**（无论是否由本模块首次创建），避免误删用户设置；
- 不删除未知插件数据、无关 `.obsidian-shared` 文件、笔记正文、`workspace.json`、
  `workspaces.json`、`bookmarks.json` 等未被接管的文件；
- 不会 `rm -rf .obsidian-shared`；只移除本模块明确拥有的文件；
- 恢复完成后删除本次安装备份目录；若没有备份目录，仍按“内容完全一致才删除”的规则
  清理受管文件，不会失败退出。

## 更新 payload / manifest（维护者说明）

仓库不保存第三方源码、主题 CSS 或字体二进制，更新时请遵守：

1. 先退出 Obsidian，确认主机 `~/Documents/Github/Obsidian/.obsidian-shared` 状态；
2. 只把自写设置、变体、自写 CSS 片段、vimrc 和净化后的 `plugin-data/*/data.json`
   放进 `modules/obsidian/`；**不要**复制 `main.js`、`styles.css`、`theme.css`、
   `bundled-fonts.css`、`*.woff2` 或插件/字体许可证以外的第三方文件；
3. 若更新第三方资产版本，更新来源快照后重新生成 `manifest.tsv` 的 SHA-256，并同步
   修改 README 的版本表；维护者本地可用：

   ```bash
   src="$HOME/Documents/Github/Obsidian/.obsidian-shared"
   {
     printf '# sha256<TAB>relative path under .obsidian-shared\n'
     {
       find "$src/plugins" -type f ! -name 'data.json' -print0
       find "$src/themes" -type f -print0
       find "$src/fonts" -type f -print0
       printf '%s\0' "$src/snippets/bundled-fonts.css"
     } | while IFS= read -r -d '' f; do
       printf '%s\t%s\n' "$(sha256sum -- "$f" | awk '{print $1}')" "${f#"$src"/}"
     done | LC_ALL=C sort -t $'\t' -k2,2
   } > modules/obsidian/manifest.tsv
   ```

4. 特别检查 `plugin-data/obsidian-image-auto-upload-plugin/data.json`：必须保持
   `uploadedImages: []`，不得出现加密块、本机绝对路径、私人图片仓库 URL 或其他凭据；
5. 不要把 `workspace.json`、`workspaces.json`、`bookmarks.json`、笔记 `.md`、`.git`、
   回收站或插件缓存复制进模块；
6. 更新后在仓库根目录运行 `bash -n modules/obsidian/*.sh`、`shellcheck -S warning
   modules/obsidian/*.sh` 和 `./scripts/audit.sh`，确认没有第三方二进制和私密/凭据命中。

## 安全与许可边界

- **只读笔记，不改正文**：安装器只写 `.obsidian-shared/` 下的受管配置文件、各库
  `.obsidian/` 的受管符号链接/配置、`.obsidian.vimrc` 与
  `Working/.obsidian/daily-notes.json`，不遍历或覆盖笔记文件。
- **不重新分发第三方代码/字体**：插件 `main.js`、`styles.css`、主题 `theme.css`、
  字体二进制及内嵌字体的 `bundled-fonts.css` 不在本仓库中；安装时从用户指定的可信
  `--source-dir` 校验 SHA-256 后导入。来源中的许可证文本（插件的 `LICENSE`、字体的
  `LICENSE-*.txt` 等）随资产一并校验复制，用户仍应遵守各上游许可证。
- **第三方代码需自行评估**：社区插件是可执行代码，主题/片段是可影响界面的 CSS；本模块
  不修改其逻辑，也不为其背书。只在信任来源快照后启用社区插件。
- **不覆盖未知数据**：安装是合并式写入，不删除 `.obsidian-shared` 未知内容；插件
  `data.json` 存在即保留；卸载也不会删除插件 `data.json`。
- **备份仅本地保留一份**：路径为
  `$HOME/.local/state/cachyos-config/module-backups/obsidian`，首次安装时创建，
  重复安装保留原始备份，卸载恢复后删除，不进入仓库。
- **不包含凭据**：payload 与 manifest 中没有密码、API key、OAuth token、同步登录库、
  图片上传历史或私人站点地址。

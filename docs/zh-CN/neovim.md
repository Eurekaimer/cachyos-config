# Neovim 配置

[返回配置位置与恢复策略](configuration.md)

本文件说明仓库托管的 Neovim 配置如何从快照恢复、需要哪些系统与语言工具、默认键位以及恢复后如何验证。
配置本身的功能细节仍以快照内的文档为准：

- [快照 README](../../configs/apps/nvim/.config/nvim/README.md)
- [架构与编辑器行为](../../configs/apps/nvim/.config/nvim/docs/architecture.md)
- [完整快捷键](../../configs/apps/nvim/.config/nvim/docs/keymaps.md)
- [LSP、Java、格式化与测试](../../configs/apps/nvim/.config/nvim/docs/languages.md)
- [Markdown 渲染与图片](../../configs/apps/nvim/.config/nvim/docs/markdown.md)
- [数学 snippets 与 callouts](../../configs/apps/nvim/.config/nvim/docs/snippets.md)
- [LeetCode 刷题](../../configs/apps/nvim/.config/nvim/docs/leetcode.md)

## 1. 纳管范围

Neovim 使用复制快照，不使用软链接或自动同步。唯一副本位于 `configs/apps/nvim/`，由
`scripts/restore-user.sh` 复制回目标用户家目录。

| 快照内路径 | 恢复到 | 内容 |
| --- | --- | --- |
| `configs/apps/nvim/.config/nvim/` | `~/.config/nvim/` | 全部 Neovim 配置、文档、snippets、`lazy-lock.json`、`maven-settings.xml` |
| `configs/apps/nvim/.local/share/applications/neovim-markdown.desktop` | `~/.local/share/applications/neovim-markdown.desktop` | Markdown 桌面启动项 |

`configs/apps/nvim/paths` 声明以下路径：

```text
.config/nvim
.config/rumdl/rumdl.toml
.local/share/applications/neovim-markdown.desktop
```

`manifests/home-paths.txt` 由所有应用的 `paths` 自动生成，禁止手动修改。
MIME 关联由 `configs/apps/mimeapps/.config/mimeapps.list` 恢复：`text/markdown`、
`text/x-markdown`、`text/plain` 指向 `neovim-markdown.desktop`，因此 `.md` 文件默认由
该桌面项打开。

`neovim-markdown.desktop` 使用 Kitty 打开专用列：

```ini
Exec=kitty --class markdown-neovim --title "Markdown — Neovim" nvim %F
```

它要求 `kitty` 和 `nvim` 都在图形会话的 `PATH` 中。

下面这些内容**不在**快照里，属于插件、语言服务器或登录态运行数据，首次启动后重新生成：

| 路径 | 来源 | 是否入库 |
| --- | --- | --- |
| `~/.local/share/nvim/lazy/` | lazy.nvim 按锁文件克隆插件 | 否 |
| `~/.local/share/nvim/mason/` | Mason 下载语言服务器（含 `rumdl`、`jdtls` 启动器） | 否 |
| `~/.local/share/nvim/neotest-java/` | `:NeotestJava setup` 安装的 JUnit runner | 否 |
| `~/.local/share/nvim/leetcode/problem_lists.json` | 本地自定义 LeetCode 题单 | 否 |
| `~/.cache/nvim/` | Snacks 公式图片缓存、jdtls 索引、LeetCode Cookie 缓存等 | 否 |
| `~/.config/rumdl/rumdl.toml` | Markdown 全局规则，单文件恢复 | 是 |

LeetCode 登录 Cookie 由 `:Leet cookie update` 写到 `~/.cache/nvim/leetcode/cookie_cn`，
是登录凭据，绝不提交到仓库。`configs/apps/nvim/.config/nvim/` 下的
`lua/config/leetcode_list_store.lua` 等文件只包含题单逻辑代码，不包含题单数据或 Cookie。

## 2. 依赖

### 2.1 基础运行依赖

| 依赖 | 用途 | 要求 |
| --- | --- | --- |
| Neovim **>= 0.12** | 配置使用 `vim.lsp.config` / `vim.lsp.enable`、原生补全等 0.12 API | 必须；当前主机为 `0.13.0` |
| `git` | lazy.nvim 首次克隆插件、按 `lazy-lock.json` 恢复版本 | 必须 |
| `curl` | Mason 下载服务器、LeetCode、远程 Markdown 图片 | 必须 |
| `fd` | Snacks 文件树与文件查找 | 必须 |
| `ripgrep`（`rg`） | Snacks 全文搜索 | 必须 |
| `wl-clipboard`（`wl-copy`）或 `xclip` | 系统剪贴板；检测到任一个才设置 `clipboard=unnamedplus` | 推荐（Wayland 用 `wl-clipboard`） |
| `kitty` | 终端；Snacks/image.nvim 使用 Kitty Graphics Protocol 显示图片和公式 | 图片功能必须；桌面启动项也调用 Kitty |
| Nerd Font（如 FantasqueSansM Nerd Font Mono） | 终端与 Neovide 图标、字体 | 推荐 |
| `ttf-lxgw-wenkai`、`ttf-lxgw-wenkai-mono-nerd` | 中文显示，Neovide 字体回退 | 推荐 |
| `fcitx5-remote` | 进入/离开插入模式时自动切换中文输入法 | 可选 |
| `tree-sitter-cli` | 构建 nvim-treesitter 解析器 | 必须（`packages/required-extra.txt` 已列出） |
| Node.js / `npm` | Mason 安装部分语言服务器时的运行与构建环境 | 通常随 profile 安装 |

`packages/required-extra.txt` 已为 Neovim 明确列出：`clang`、`curl`、`ghostscript`、
`imagemagick`、`fd`、`texlive-latexextra`、`wl-clipboard`、`tree-sitter-cli`。
普通 profile 安装会一并处理，不要为了 Neovim 手动改这些共享清单；需要增删包时按
`AGENT.md` 取得用户同意。

### 2.2 图片、公式与 Markdown 工具

| 依赖 | 用途 | 缺失时表现 |
| --- | --- | --- |
| ImageMagick（`magick`） | image.nvim 处理图片；Snacks 把公式 PDF 转 PNG | 普通图片和公式图片不可用 |
| Ghostscript（`gs`） | Snacks 公式 PDF 转 PNG 的后端 | 公式退回源码显示 |
| `pdflatex` + `texlive-latexextra` | 编译 LaTeX 公式；提供 `standalone`、`preview`、`varwidth` 及 `amsmath` 系列 | 公式退回源码显示 |
| `curl` | 下载远程 Markdown 图片；配置已带重试与错误处理 | 远程图片下载失败 |
| Kitty | Kitty Graphics Protocol | 非 Kitty 终端或 Neovide 中图片不显示 |
| `rumdl`（Mason 安装） | Markdown 诊断与 `<leader>cF` 格式化器 | 无 Markdown lint 诊断/格式化 |
| `black`（可选） | Python Conform 格式化 | `<leader>cF` 对 Python 不执行格式化 |
| `stylua`（可选） | Lua Conform 格式化 | `<leader>cF` 对 Lua 不执行格式化 |

`lua/plugins/lsp.lua` 的 Mason 自动安装列表包含 `rumdl`，因此正常首次启动后
`rumdl` 位于 `~/.local/share/nvim/mason/bin/`，不需要单独安装 Arch 包。当前主机核对到
Mason 的 `rumdl 0.4.2`。

`~/.config/rumdl/rumdl.toml` 随快照恢复，内容如下：

```toml
[global]
disable = ["MD004"]

[MD007]
indent = 4
```

这表示允许混用无序列表符号（`-`、`+`、`*`），嵌套列表缩进 4 个空格；项目目录内存在
`rumdl.toml` 时项目配置优先。保存 Markdown 不会自动格式化，只有按 `<leader>cF` 才会调用
`rumdl`。

### 2.3 语言服务器、Java 与测试依赖

`lua/plugins/lsp.lua` 通过 Mason 自动安装以下服务器，并由 Neovim 0.12 原生 LSP 启用：

```text
bashls, gopls, lua_ls, pyright, rumdl, rust_analyzer, ts_ls
```

另外两类工具的管理方式不同：

- `clangd` 和 `tinymist` 由系统提供（Arch 上分别是 `clang`、`tinymist` 包），不由 Mason 安装。
- `jdtls` 由 Mason 只安装启动器，实际客户端由 `lua/plugins/java.lua` 的 `nvim-jdtls` 启动，
  这样才有 `:JdtCompile`、`:CS61B*` 等 JDT 扩展命令。

| 依赖 | 用途 | 说明 |
| --- | --- | --- |
| `clang`（`clangd`、`clang-format`） | C/C++/Java/JS 等 LSP 与外部格式化 | 系统包；`clang-format` 也可用于 Java 等类型 |
| `go`（`gofmt`） | Go 格式化与 neotest Go 测试 | 系统包 |
| `rustfmt` | Rust 外部格式化 | 随 Rust 工具链安装；`rust_analyzer` 由 Mason 安装 |
| `cargo-nextest` | neotest Rust adapter | 当前主机尚未安装；运行 Rust 测试前安装，如 `sudo pacman -S --needed cargo-nextest` |
| Python 项目依赖（`pytest` 等） | neotest Python adapter | 由具体项目提供，官方优先 pytest/django，否则 unittest |
| `python-black` | Python Conform 格式化 | 当前主机未安装；按需 `sudo pacman -S --needed python-black` |
| `stylua` | Lua Conform 格式化 | 当前主机未安装；按需 `sudo pacman -S --needed stylua` |
| JDK 21+（`jdk21-openjdk`） | jdtls 运行环境 | Java 工具必须；当前主机还装有 `jdk-openjdk` |
| `maven` | `:CS61BSync` / `:CS61BTest` 调用 `mvn` | CS61B 课程流程需要 |
| `lazygit` | `<leader>gg` 打开 Git 界面 | 可选但建议安装 |
| `tinymist` | Typst LSP 与 `typst-preview.nvim` 预览后端 | 系统包；Typst 预览还需要 `zen-browser` |
| `neotest-java` JUnit runner | Java 测试 | 首次在 Java 项目执行 `:NeotestJava setup` 下载，校验 SHA-256 |
| `maven-settings.xml` | CS61B 命令的空白 Maven 用户设置 | 随 Neovim 快照提供，不含凭据 |

### 2.4 当前主机核对（2026-12-23）

以下是当前主机实际观察到的版本或状态，仅用于快速判断环境是否一致：

- Neovim `0.13.0`；仓库 `configuration.md` 的采集版本表可能记录更早的 `0.12.6`，
  升级 Neovim 主版本后需要重新核对 `vim.lsp.config` 等接口。
- 已存在：`kitty 0.51.1`、`imagemagick 7.1.2.38`、`ghostscript 10.08.1`、
  `texlive-latexextra 2026.1`、`clang 23.1.7`、`go 1.27.5`、`wl-copy`、
  `fcitx5-remote`、`clangd`、`clang-format`、`gofmt`、`rustfmt`、`magick`、`curl`、
  `gs`、`pdflatex`、`tinymist`、`java`、`mvn`、`lazygit`。
- 由 Mason 提供：`bash-language-server`、`gopls`、`jdtls`、`lua-language-server`、
  `pyright`、`rust-analyzer`、`typescript-language-server`、`rumdl 0.4.2`。
- 当前未安装：`black`、`stylua`、`cargo-nextest`、`xclip`。
- 当前主机使用 `wl-clipboard` 的 `wl-copy`，因此 `options.lua` 会启用系统剪贴板。

## 3. 恢复与首次搭建步骤

以下命令都在仓库根目录执行，普通用户身份运行，不要用 root。

### 3.1 检查并恢复快照

```bash
./scripts/audit.sh
./scripts/sync-configs.sh --check
./scripts/restore-user.sh --dry-run
./scripts/restore-user.sh
```

- `sync-configs.sh --check` 比较 `$HOME` 与 `configs/apps/`（按采集同一套清洗规则），
  当前主机一致时应退出码 0。
- `restore-user.sh` 复制 `.config/nvim/` 和 `neovim-markdown.desktop`；被替换的旧配置
  备份到 `~/.local/state/cachyos-config/backup/home`，该目录每次恢复前清空，只保留一份。
- 恢复只复制静态配置，不安装插件、语言服务器或运行数据；这些由下一步首次启动完成。

### 3.2 安装软件包

按目标机器的 profile 执行仓库安装脚本（它会同时安装 `packages/required-extra.txt`）：

```bash
./scripts/install-packages.sh
```

可选语言工具按需安装：

```bash
sudo pacman -S --needed python-black stylua cargo-nextest
```

`jdk21-openjdk`、`maven`、`tinymist`、`lazygit` 等以实际使用的功能为准；`rumdl` 由 Mason
自动安装，不必额外装系统包。不要在这个步骤之外擅自修改 `packages/` 下的共享清单。

### 3.3 首次启动 Neovim

```bash
nvim
```

首次启动会：

1. 在 `~/.local/share/nvim/lazy/lazy.nvim` 克隆 lazy.nvim；
2. 按 `lua/plugins/` 与 `lazy-lock.json` 安装插件；
3. 由 Mason 安装 `lsp.lua` 中列出的语言服务器，包括 `jdtls` 启动器和 `rumdl`；
4. 由 nvim-treesitter 安装解析器。

需要网络连接，GitHub 受限时按 `AGENT.md` 配置代理。等待安装结束后退出并重新启动 Neovim，
再执行：

```vim
:Lazy
```

确认 `:Lazy` 中插件全部正常、没有红色错误。恢复已锁定版本使用：

```vim
:Lazy restore
```

`:Lazy sync` 会更新插件并改动 `lazy-lock.json`，只有确认要升级时才使用；
`:TSUpdate` 更新 Treesitter 解析器。`checker` 与 `change_detection` 的通知已关闭，
不主动打断编辑。

需要时再执行一次性步骤：

```vim
:Mason
:NeotestJava setup
:Leet cookie update
```

- `:Mason` 可查看/补装语言服务器。
- `:NeotestJava setup` 下载 JUnit runner 到 `~/.local/share/nvim/neotest-java/`。
- `:Leet cookie update` 粘贴浏览器 Cookie，写入 `~/.cache/nvim/leetcode/cookie_cn`；
  不要把它复制进仓库或文档。
- 单独恢复时一并复制 `configs/apps/nvim/.config/rumdl/rumdl.toml` 到 `~/.config/rumdl/rumdl.toml`。

修改任何 `lua/` 文件后要重启 Neovim；不要依赖 `:source $MYVIMRC` 完整重载，Lua 模块、
自动命令和插件状态不会全部刷新。

### 3.4 桌面启动项与 MIME

```bash
test -f ~/.local/share/applications/neovim-markdown.desktop
update-desktop-database ~/.local/share/applications 2>/dev/null || true
xdg-mime query default text/markdown
```

期望 `xdg-mime query default text/markdown` 输出 `neovim-markdown.desktop`；
`text/x-markdown` 同理由 `mimeapps.list` 指向该桌面项。`Exec` 使用 `kitty`，因此
没有 Kitty 时桌面项无法启动。

## 4. 配置结构与加载顺序

```text
~/.config/nvim/
├── init.lua                    # 入口；设置 leader 后依次加载核心模块和 lazy
├── lazy-lock.json              # 插件版本锁文件
├── maven-settings.xml          # CS61B Maven 命令使用的空用户设置
├── README.md
├── docs/                       # 架构、键位、语言、Markdown、snippets、LeetCode 文档
└── lua/
    ├── config/
    │   ├── options.lua         # 显示、缩进、剪贴板、PATH、状态栏
    │   ├── neovide.lua         # Neovide 字体、透明度、光标动画
    │   ├── keymaps.lua         # 全局键位、Tab/Enter、括号跳出
    │   ├── autocmds.lua        # 光标恢复、fcitx5、Markdown 缩进/formatoptions
    │   ├── statusline.lua      # 按 changedtick 缓存的字符数片段
    │   ├── leetcode_*.lua      # Hot100、题单界面、存储与在线导入
    │   └── lazy.lua            # lazy.nvim 引导与插件导入
    ├── plugins/
    │   ├── theme.lua           # Kanagawa Wave 与括号配色
    │   ├── ui.lua              # Snacks、Aerial、which-key、smear-cursor
    │   ├── editing.lua         # mini.pairs/surround、auto-save、Conform、LuaSnip
    │   ├── syntax.lua          # Treesitter 解析器与 rainbow-delimiters
    │   ├── markdown.lua        # render-markdown、image.nvim、公式/图片
    │   ├── java.lua            # nvim-jdtls、CS61B 命令
    │   ├── leetcode.lua        # leetcode.nvim 国内站配置
    │   ├── testing.lua         # neotest 与 Java/Python/Go/Rust adapters
    │   ├── typst.lua           # typst-preview.nvim
    │   └── lsp.lua             # Mason、原生 LSP、补全、buffer 键位
    └── snippets/
        └── markdown.lua        # TeX 公式与 Obsidian callout 片段
```

固定加载顺序：

```text
options → neovide → keymaps → autocmds → lazy.nvim → plugins
```

`<leader>` 与 `<localleader>` 都是空格键。

### 4.1 主要插件职责

| 插件 | 职责 | 加载方式 |
| --- | --- | --- |
| lazy.nvim | 插件安装、更新、懒加载、锁文件 | 启动引导 |
| kanagawa.nvim | Kanagawa Wave 主题 | 启动优先 |
| snacks.nvim | dashboard、explorer、picker、通知、终端、LazyGit、图片与公式 | 启动加载 |
| aerial.nvim | 标题/代码大纲、Markdown 正文折叠 | `<leader>a` |
| which-key.nvim | 中文快捷键分组提示 | `VeryLazy` |
| smear-cursor.nvim | 终端光标拖尾（Neovide 中禁用） | `VeryLazy` |
| nvim-treesitter | 语法高亮、Markdown/公式解析 | 启动加载 |
| mini.pairs / mini.surround | 括号成对与环绕操作 | 常驻 |
| auto-save.nvim | 离开插入模式或文本变化后自动写盘 | 事件触发 |
| conform.nvim | 外部格式化（clang-format、gofmt、rustfmt、black、stylua、rumdl） | 命令或 `<leader>cF` |
| LuaSnip / vim-repeat | Markdown 数学与 callout snippets | 仅 Markdown |
| rainbow-delimiters.nvim | 括号逐层配色 | 启动加载 |
| render-markdown.nvim | Markdown 标题、列表、表格等视觉渲染 | 仅 Markdown |
| image.nvim | Markdown 普通图片 | 仅 Kitty + Markdown |
| nvim-lspconfig / mason / mason-lspconfig | 原生 LSP 配置与服务器安装 | LSP 依赖 |
| nvim-jdtls | Java eclipse.jdt.ls 客户端与命令 | 仅 Java |
| leetcode.nvim | `leetcode.cn` 刷题面板 | `:Leet` |
| neotest | Java/Python/Go/Rust 测试与结果树 | `<leader>T…` 或 `:NeotestJava` |
| typst-preview.nvim | Typst 实时预览（Zen Browser + `tinymist`） | 仅 Typst |

## 5. 关键行为

### 5.1 编辑器基础行为

- 绝对行号 + 相对行号；当前行高亮；`scrolloff=8`；符号列常显。
- 4 空格缩进、Tab 转空格；Markdown 文件类型额外显式设置 `expandtab`、
  `tabstop=4`、`softtabstop=4`、`shiftwidth=4` 并给 `formatoptions` 加回 `r`。
- 软换行（`wrap`、`linebreak`、`breakindent`，续行标记 `↳`），不修改物理行。
- 搜索忽略大小写，包含大写字符时区分大小写；`incsearch` 与搜索高亮开启。
- 持久化撤销、关闭 swapfile；yank 高亮 150 ms；重新打开文件恢复上次光标。
- 检测到 `wl-copy` 或 `xclip` 时启用系统剪贴板。
- 状态栏保留 Neovim 默认段，并追加 `Line:当前行/总行数` 与 `Chars:字符数`；
  字符数按 `changedtick` 缓存，缓冲区超过 1.5 MiB 时跳过计数。
- 退出插入模式或文本变化后自动写盘（`auto-save.nvim`）；保存与格式化相互独立。
- 检测到 `fcitx5-remote` 时，退出插入模式切回英文，再次进入插入模式恢复之前的中文状态。
- Neovide 下禁用 smear-cursor 和图片，使用 Neovide 原生光标动画；字体为
  `FantasqueSansM Nerd Font Mono,LXGW WenKai Mono:h22`，透明度 0.85。

### 5.2 补全、括号与 snippets

- `<Tab>` 优先级：补全菜单 → LuaSnip 展开/下一跳 → 原生 snippet → Markdown 空列表项缩进
  → 当前文件关键词补全 → 普通 Tab。
- `<S-Tab>` 优先级：补全上一项 → LuaSnip/原生 snippet 后退 → Markdown 空列表项或纯缩进行
  减少缩进 → 普通 `<S-Tab>`。
- 当前文件关键词补全使用 `<C-x><C-n>`，不依赖 LSP，也不会扫描其他文件；词尾输入才会触发。
- `<C-Tab>` / `<M-l>` 跳出当前 `()`、`[]`、`{}`；有补全菜单时先接受候选再跳出。
  Kitty 的 `ctrl+tab` 已由 Kitty 配置 `map ctrl+tab no_op` 放行给 Neovim，终端标签切换使用
  `Ctrl-Shift-Right/Left`；其他终端被拦截时用 `<M-l>`。
- `mini.pairs` 自动补齐括号/引号；空对中 `<BS>` 删除整对，`<CR>` 展开缩进块；
  反斜杠后不触发，单引号前是字母时不触发。
- `<A-s>` 在插入模式显示签名帮助（Neovim 默认 `<C-s>` 被保存键占用）。
- LuaSnip 仅加载 Markdown 的 TeX 公式与 Obsidian callout snippets，详见
  [数学 snippets 与 callouts](../../configs/apps/nvim/.config/nvim/docs/snippets.md)。

### 5.3 Markdown 列表、渲染、图片与公式

- 打开 `.md` 文件自动启用 `render-markdown.nvim`；`<leader>mr` 切换文本渲染，
  `<leader>mi` 切换普通图片（仅 Kitty 中 image.nvim 启用时有效）。
- 列表续写与缩进：
  - 在 `-`、`+`、`*` 列表项末尾（光标必须位于行尾）按 `<CR>` 插入同缩进、同符号的新项；
    任务项会变成 `- [ ] `。
  - 对空列表项按 `<CR>` 逐级减少 4 个空格；已是最外层时把该空项替换为空行并退出列表。
  - 空列表项按 `<Tab>` 增加一级缩进，按 `<S-Tab>` 减少一级缩进。
  - 这些规则只在 Markdown 插入模式、非 fenced code block 内生效；代码块中的列表不拦截。
- 引用与 callout：Markdown 文件类型保留 `formatoptions` 的 `r`，正文行按 `<CR>` 自动续 `> `；
  在空 `>` 行再按 `<CR>` 会把连续空引用行折叠成一个空行并结束 callout。
  输入 `> [!` 时 render-markdown 补全源提供 callout 类型，`<Tab>` / `<S-Tab>` 选择、
  `<Enter>` 接受。
- `rumdl` 通过 Mason 安装并作为 LSP 提供诊断；`<leader>cF`（普通/可视模式）调用 Conform
  手动格式化，保存不自动格式化。`~/.config/rumdl/rumdl.toml` 可配置允许混用列表符号、子项缩进 4 空格，
  项目目录配置优先。
- 公式由 Snacks 的 `image` 模块编译成 PNG（288 DPI，缓存
  `stdpath("cache")/snacks/image-288dpi`），需要 `pdflatex`、`magick`、`gs` 与 TeX 宏包；
  缺失时退回源码显示。render-markdown 的 `latex` 渲染已关闭，避免与图片覆盖。
- Markdown 普通图片由 image.nvim 处理，要求 `KITTY_WINDOW_ID` 且不在 Neovide；本地与远程图片均可显示。
  远程下载实现带 `--retry 3`、失败清理与同一 URL 每会话只提示一次；允许下载远程图片，
  打开不可信 Markdown 时会产生网络请求。
- 直接打开 PNG/JPEG/GIF/WebP/AVIF 由 Snacks image 模块接管；`:ImageReport` 按需加载
  image.nvim 并输出诊断。
- 常见诊断命令：`:checkhealth snacks`、`:checkhealth nvim-treesitter`、`:ImageReport`。

### 5.4 LSP、格式化、Java 与测试

- 语言服务器通过 Neovim 原生 `vim.lsp.config` / `vim.lsp.enable` 启用；Mason 安装
  `bashls`、`gopls`、`lua_ls`、`pyright`、`rumdl`、`rust_analyzer`、`ts_ls`，
  系统提供 `clangd`、`tinymist`，`jdtls` 由 `nvim-jdtls` 启动。
- 通用 LSP 键位只在 LSP 附加后生效：`gd`、`gD`、`gr`、`gI`、`gy`、`K` 以及
  `<leader>ca/cr/cf/cd`、`[d`/`]d`。`<leader>cf` 走 LSP 格式化，`<leader>cF` 走 Conform
  外部格式化，两者不互相回退。
- Conform 文件类型映射：C/C++/Objective-C、Java、JavaScript/TypeScript、Proto、CUDA、Vala
  使用 `clang-format`；Go 用 `gofmt`；Rust 用 `rustfmt`；Python 用 `black`；Lua 用 `stylua`；
  Markdown 用 `rumdl`。`clang-format` 优先查找项目 `.clang-format`/`_clang-format`，
  找不到时使用 Google 风格并按 buffer `shiftwidth` 设置缩进。
- Java 使用 `jdtls`，需要 JDK 21+；项目根目录按 `gradlew`、`mvnw`、`settings.gradle{,.kts}`、
  `pom.xml`、`build.gradle{,.kts}`、`.git` 查找。Java 额外键位 `<leader>co`（整理 import）、
  `<leader>cv`/`<leader>cc`（提取变量/常量；可视模式也可用）、可视模式 `<leader>cm`（提取方法）。
- CS61B 流程：`:CS61BSetup` → `:CS61BSync` → 回到 Java/pom → `:CS61BTest`；
  `:CS61BPom` 打开当前项目 `pom.xml`。Maven 命令使用快照内空白的 `maven-settings.xml` 与
  课程库路径，不修改全局 `~/.m2/settings.xml`。
- 测试由 neotest 驱动，键位使用大写 `<leader>T`；不自动运行测试，不配置 DAP。
  - Java：需要先打开 Java 文件并等待 jdtls 导入，再执行 `:NeotestJava setup` 安装 runner。
  - Python：项目需有可用的 Python 与测试依赖。
  - Go：需要 Go 工具链与可运行模块。
  - Rust：需要 Cargo、rustc 以及 `cargo-nextest`（当前主机尚未安装）。
- 诊断命令：`:ConformInfo`、`:checkhealth neotest`、`:checkhealth neotest-java`。

### 5.5 LeetCode 与 Typst

- `lua/plugins/leetcode.lua` 将 leetcode.nvim 指向 `leetcode.cn`，默认 Java 模板、中文界面、
  题目标题与描述中文、左侧描述右侧代码、初始 50% 等分；只在执行 `:Leet` 时加载。
- 常用命令：`:Leet`、`:Leet list`、`:Leet daily`、`:Leet lists`、`:Leet lang`、`:Leet run`、
  `:Leet submit`、`:Leet cookie update`、`:Leet cache update`。
- Hot100 题号内置在 `lua/config/leetcode_hot100.lua`；自定义题单保存于
  `~/.local/share/nvim/leetcode/problem_lists.json`（运行数据，不在快照中）。
- 题图复用 image.nvim 下载器与 Kitty 后端；缺少 ImageMagick 时只显示图片链接。
- Typst 预览使用系统 `tinymist` 和 `zen-browser`；打开 `.typst` 后 `<leader>tp` 切换预览、
  `<leader>ts` 同步光标、`<leader>tf` 切换光标跟随。没有配置 Chromium 依赖。

## 6. 键位速查

`<leader>` 与 `<localleader>` 都是空格键。更完整的说明见
[快照完整快捷键](../../configs/apps/nvim/.config/nvim/docs/keymaps.md)。

### 6.1 通用编辑与补全

| 按键 | 模式 | 作用 |
| --- | --- | --- |
| `jk` | 插入 | 返回普通模式 |
| `<C-s>` / `<leader>s` | 普通/插入/可视 | 保存并返回普通模式 / 普通模式保存 |
| `<Esc>` | 普通 | 清除搜索高亮 |
| `L` | 普通/可视/操作符 | 跳到行尾（覆盖默认 `L`） |
| `<Tab>` | 插入/选择 | 补全下一项、展开/跳转 snippet、Markdown 空列表项缩进、关键词补全 |
| `<S-Tab>` | 插入/选择 | 补全上一项、snippet 后退、Markdown 空列表项退回缩进、继续后退 |
| `<CR>` | 插入 | 确认补全、折叠空引用、续写 Markdown 列表项、展开成对括号或换行 |
| `<C-Space>` | 插入 | 手动触发 LSP 补全 |
| `<A-s>` | 插入 | 显示函数签名帮助（服务器支持时） |
| `<C-Tab>` / `<M-l>` | 插入 | 跳出当前 `()` / `[]` / `{}`；补全菜单打开时先接受候选 |

### 6.2 窗口、缓冲区与文件

| 按键 | 作用 |
| --- | --- |
| `<C-h>` / `<C-j>` / `<C-k>` / `<C-l>` | 左/下/上/右窗口 |
| `<leader>wv` / `<leader>ws` | 垂直/水平分屏 |
| `<leader>wd` / `<leader>w=` | 关闭窗口 / 等分窗口 |
| `<leader>bn` / `<leader>bp` | 下一个/上一个缓冲区 |
| `<leader>bd` | 关闭当前缓冲区并保留布局 |
| `<leader>e` | 文件树（Snacks explorer） |
| `<leader>ff` / `<leader>fg` | 查找文件 / 全文搜索 |
| `<leader>fb` / `<leader>fr` | 查找缓冲区 / 最近文件 |
| `<leader><space>` | Snacks 智能查找 |
| `<leader>fh` | 查找帮助 |
| `<leader>sd` | 全部诊断 |
| `<leader>sk` | 搜索快捷键 |
| `<leader>ss` | 当前文档符号 |
| `<leader>gg` | LazyGit |
| `<leader>tt` / `<C-/>` | 打开/切换终端 |
| `<leader>z` / `<leader>n` | 专注模式 / 通知历史 |

### 6.3 Markdown、Aerial 与 UI

| 按键 | 作用 |
| --- | --- |
| `<leader>mr` | 切换 Markdown 文本渲染 |
| `<leader>mi` | 切换 Markdown 普通图片（仅 Kitty） |
| `<leader>a` | 切换右侧标题/代码大纲（Aerial） |
| `<leader>cF` | Conform 格式化文件/选区（Markdown 调用 `rumdl`） |

Aerial 窗口内：`j`/`k` 选择、`Enter` 跳转、`p` 预览滚动、`h`/`l` 收起/展开、
`zC`/`zO` 递归收起/展开、`za`/`zA` 切换、`zM`/`zR` 全部收起/展开、`q` 关闭、`?` 帮助。
大纲只读；保存正文前用 `Ctrl-h` 等返回正文。

### 6.4 LSP 与 Java

| 按键 | 作用 |
| --- | --- |
| `gd` / `gD` | 定义 / 声明 |
| `gr` / `gI` / `gy` | 引用 / 实现 / 类型定义 |
| `K` | 悬停文档 |
| `<leader>ca` / `<leader>cr` | 代码操作 / 重命名符号 |
| `<leader>cf` | LSP 异步格式化文件 |
| `<leader>cd` / `[d` / `]d` | 当前诊断 / 上一个 / 下一个诊断 |
| `<leader>co` | Java 整理 import |
| `<leader>cv` / `<leader>cc` | Java 提取变量 / 提取常量（可视模式同样可用） |
| `<leader>cm` | Java 可视模式提取方法 |

### 6.5 测试、surround 与可视模式

| 按键 | 作用 |
| --- | --- |
| `<leader>Tn` / `<leader>Tf` / `<leader>Ta` | 运行最近测试 / 当前文件测试 / 当前目录测试 |
| `<leader>Tl` / `<leader>Ts` | 重新运行上次测试 / 切换结果树 |
| `<leader>To` / `<leader>Tp` / `<leader>Tx` | 查看测试输出 / 切换输出面板 / 停止最近测试 |
| `sa` + 动作 + 字符 | mini.surround 添加环绕，如 `saiw"` |
| `sd` + 字符 | 删除环绕，如 `sd"` |
| `sr` + 旧 + 新 | 替换环绕 |
| `sf` / `sF` / `sh` / `sn` | 查找 / 高亮 / 调整搜索行数 |
| `J` / `K`（可视） | 选区下移/上移并保持选中 |
| `<` / `>`（可视） | 减少/增加缩进并保持选中 |

### 6.6 Typst 与常用命令

| 按键/命令 | 作用 |
| --- | --- |
| `<leader>tp` / `<leader>ts` / `<leader>tf` | Typst 切换预览 / 同步光标 / 切换光标跟随 |
| `:Lazy` / `:Lazy restore` | 插件管理与按锁文件恢复 |
| `:Mason` | 管理语言服务器 |
| `:checkhealth` | 环境诊断 |
| `:TSUpdate` | 更新 Treesitter 解析器 |
| `:ConformInfo` | 查看格式化器状态与日志 |
| `:ImageReport` | 查看 image.nvim 图片诊断 |
| `:RenderMarkdown toggle` | 切换 Markdown 渲染 |
| `:Leet`、`:Leet lists`、`:Leet lang`、`:Leet run`、`:Leet submit` | LeetCode 面板/题单/语言/运行/提交 |
| `:CS61BPom`、`:CS61BSetup`、`:CS61BSync`、`:CS61BTest` | CS61B Maven 流程 |
| `:JdtCompile`、`:JdtRestart`、`:JdtBytecode`、`:JdtUpdateConfig` | Java JDT 命令 |
| `:NeotestJava setup` | 安装 Java JUnit runner |
| `:AerialToggle`、`:SmearCursorToggle` | 大纲 / 光标拖尾开关 |

## 7. 验证

### 7.1 快照与恢复一致性

在仓库根目录执行：

```bash
./scripts/audit.sh
./scripts/sync-configs.sh --check
diff -rq ~/.config/nvim configs/apps/nvim/.config/nvim
test -f ~/.local/share/applications/neovim-markdown.desktop
xdg-mime query default text/markdown
```

期望：

- `audit.sh` 退出码 0，无 `FAIL`；
- `sync-configs.sh --check` 退出码 0；
- `diff -rq` 无输出（`~/.config/nvim/` 与快照逐文件一致）；
- 桌面项存在，`xdg-mime` 输出 `neovim-markdown.desktop`。

确认快照没有带入登录凭据：

```bash
find configs/apps/nvim -type f -name '*cookie*'
grep -RInE '(api[_-]?key|access[_-]?token|client[_-]?secret|password|passwd)[[:space:]]*[:=]' \
  configs/apps/nvim || true
```

第一条应无输出；第二条应只匹配文档中的说明文字，不应出现真实密钥或 Cookie。
`maven-settings.xml` 应为空设置（只有 XML 头和根 `<settings ... />`），不包含服务器或凭据。

### 7.2 启动与配置加载

1. `nvim --version` 输出应至少为 `0.12`，当前主机为 `0.13.0`。
2. 执行 `nvim` 启动应无 Lua 报错；`:Lazy` 中插件均为已安装状态。
3. `:Mason` 中应能看到 `bash-language-server`、`gopls`、`jdtls`、`lua-language-server`、
   `pyright`、`rumdl`、`rust-analyzer`、`typescript-language-server`。
4. 执行 `:checkhealth`、`:checkhealth snacks`、`:checkhealth nvim-treesitter`，
   重点确认 `pdflatex`、`magick`、`gs`、终端图形协议和 Treesitter 解析器。
5. 如需验证版本下限，可执行：

   ```bash
   nvim --headless "+lua assert(vim.fn.has('nvim-0.12') == 1)" +qa
   ```

   （该命令会加载 `init.lua`；没有 Lua 错误时退出码为 0。）

### 7.3 Markdown 功能

在 Kitty 中打开测试文件：

```bash
printf '%s\n' '- item' '- [ ] task' '> quote' > /tmp/nvim-markdown-check.md
nvim /tmp/nvim-markdown-check.md
```

依次确认：

1. `:setlocal filetype? shiftwidth? tabstop? softtabstop? expandtab? formatoptions?`
   输出应为 `markdown`、`4`、`4`、`4`、`true`，`formatoptions` 包含 `t c q j l n r`。
2. 在第一项行尾按 `<Enter>`，下一行应为 `- `；在任务项行尾按 `<Enter>`，
   下一行应为 `- [ ] `（任务框重置）。在空列表项按 `<Tab>`/`<S-Tab>` 应缩进/退回 4 个空格，
   空项按 `<Enter>` 逐级退回，最外层退出列表。
3. 在 `> quote` 行尾按 `<Enter>` 下一行应继续 `> `；在空 `>` 行再按 `<Enter>` 应折叠空引用行。
4. `:ConformInfo` 中应显示 Markdown 使用 `rumdl`，且 `:lua print(vim.fn.executable('rumdl'))`
   在 Mason 正常加载后应输出 `1`；`<leader>cF` 应调用 rumdl，保存不会自动格式化。
5. `$x^2$` 公式在 Kitty 中应显示为图片；`:checkhealth snacks` 和 `:ImageReport` 用于排查
   `magick`/`gs`/`pdflatex` 或图片后端问题。在 Ghostty 或 Neovide 中图片不显示属于预期，
   公式退回源码。
6. `:checkhealth nvim-treesitter` 确认 `markdown`、`markdown_inline`、`latex` 解析器已安装。

`~/.config/rumdl/rumdl.toml` 的 `disable = ["MD004"]` 允许混用 `-`/`+`/`*`；若目标机没有该文件，
rumdl 会使用其默认规则，不影响 Neovim 启动，但列表风格检查可能不同。

### 7.4 LSP、格式化、Java 与测试

1. 打开 `.lua`、`.py`、`.go`、`.rs` 或 `.ts` 文件，等待 LSP 附加后执行
   `:checkhealth vim.lsp`，或用 `gc`（注释）等普通编辑确认补全正常工作；`gd`、`K`、
   `<leader>ca`、`<leader>cr` 应可用。
2. 打开 `.java` 文件并等待 jdtls 导入；确认 `<leader>co`、`<leader>cv`、`<leader>cc`、
   可视模式 `<leader>cm` 可用，`:JdtCompile` 等命令存在。需要 JDK 21+。
3. `<leader>cF` 分别验证 `clang-format`、`gofmt`、`rustfmt`、`black`、`stylua`、`rumdl`
   是否在 PATH（也可在 Neovim 中用 `:lua print(vim.fn.executable('black'))` 等检查）。
   注意 `black`、`stylua`、`cargo-nextest` 在当前主机未安装，安装前对应格式化/测试会不可用。
4. 测试：先打开目标语言项目再按 `<leader>Tf` / `<leader>Tn`；Java 首次需
   `:NeotestJava setup`；`<leader>To` 查看失败输出；`:checkhealth neotest` 与
   `:checkhealth neotest-java` 检查依赖。
5. CS61B 项目按 `:CS61BSetup` → `:CS61BSync` → `:CS61BTest` 的顺序执行，
   并确认未修改全局 `~/.m2/settings.xml`。

### 7.5 LeetCode 与 Typst

- `:Leet` 能打开国内站面板；登录后 `:Leet lists` 中能看到内置 Hot100。
  登录 Cookie 只写入 `~/.cache/nvim/leetcode/cookie_cn`，不在快照和仓库中。
- 打开 `.typst` 文件，`<leader>tp` 应通过 `tinymist` 与 `zen-browser` 打开预览；
  缺少 `zen-browser` 或 `tinymist` 时预览不可用，但 Neovim 其余功能不受影响。

## 8. 维护与发布

修改配置后的标准流程：

```bash
# 1. 在本机验证 Neovim 行为并停止编辑器写入
nvim

# 2. 用快照工具采集全部托管配置（此步骤会同步 ~/.config/nvim）
./scripts/capture.sh

# 3. 发布前必须审计；通过后再提交
./scripts/audit.sh
```

只更新 Neovim 配置时，也可以先运行 `./scripts/sync-configs.sh --to-snapshot`，再运行
`./scripts/audit.sh`。不要手改 `manifests/home-paths.txt`，也不要在 `configs/home/`
创建第二份副本。`configs/apps/nvim/` 是唯一副本。

注意事项：

- 不要把 `~/.cache/nvim/`（包括 `leetcode/cookie_cn`）、`~/.local/share/nvim/` 下的插件、
  Mason 服务器、jdtls 索引、测试 runner、自制题单或会话数据复制进快照。
- `lazy-lock.json` 是版本锁文件，`:Lazy sync`/升级插件后要审查改动并随快照一起提交。
- `~/.config/rumdl/rumdl.toml` 仅纳管这一个文件，不要复制项目资料。
- `maven-settings.xml` 是 CS61B 命令专用的空白用户设置，不存放任何服务器或凭据。
- 修改 `packages/`、服务清单或恢复脚本不属于 Neovim 文档变更范围；需要变更软件包时遵循
  `AGENT.md` 的保护与审批规则。
- 公开仓库禁止提交私钥、Cookie、登录信息、个人路径、历史记录与缓存；提交前以
  `./scripts/audit.sh` 为准。

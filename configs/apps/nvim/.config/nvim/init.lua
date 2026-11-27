-- Keep startup deterministic: core configuration first, plugin loading last.
vim.g.mapleader = " "
vim.g.maplocalleader = " "

require("config.options")
require("config.neovide")
require("config.keymaps")
require("config.autocmds")
require("config.lazy")

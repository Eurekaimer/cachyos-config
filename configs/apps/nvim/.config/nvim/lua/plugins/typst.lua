-- Live Typst preview in Zen Browser (Gecko-based, no Chromium required),
-- reusing the system tinymist binary alongside the LSP setup in plugins/lsp.lua.
return {
  {
    "chomosuke/typst-preview.nvim",
    ft = "typst",
    version = "1.*",
    build = function()
      require("typst-preview").update()
    end,
    cmd = {
      "TypstPreview",
      "TypstPreviewToggle",
      "TypstPreviewStop",
      "TypstPreviewFollowCursor",
      "TypstPreviewNoFollowCursor",
      "TypstPreviewFollowCursorToggle",
      "TypstPreviewSyncCursor",
      "TypstPreviewUpdate",
    },
    keys = {
      { "<leader>tp", "<cmd>TypstPreviewToggle<CR>", ft = "typst", desc = "切换 Typst 预览" },
      { "<leader>ts", "<cmd>TypstPreviewSyncCursor<CR>", ft = "typst", desc = "同步 Typst 预览光标" },
      { "<leader>tf", "<cmd>TypstPreviewFollowCursorToggle<CR>", ft = "typst", desc = "切换 Typst 光标跟随" },
    },
    opts = {
      -- Use Zen Browser explicitly so preview never looks for Chrome/Chromium.
      open_cmd = "zen-browser %s",
      dependencies_bin = {
        tinymist = "tinymist",
      },
    },
  },
}

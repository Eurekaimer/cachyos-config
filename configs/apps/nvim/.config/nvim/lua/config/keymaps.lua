-- Global key mappings. Space is the leader key.
-- Use map as a shorter name for vim.keymap.set.
-- Usage: map(mode, key, action, options)
local map = vim.keymap.set

map("i", "jk", "<Esc>", { desc = "退出插入模式" })
map({ "n", "i", "v" }, "<C-s>", "<cmd>write<CR><Esc>", { desc = "保存文件" })
map("n", "<leader>s", "<cmd>write<CR>", { desc = "保存文件" })
map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "清除搜索高亮" })
map({ "n", "v", "o" }, "L", "$", { desc = "跳到当前行行尾" })

-- Completion owns Tab while its menu is visible; otherwise snippets can expand or jump.
local function snippet_forward()
  local luasnip = package.loaded.luasnip
  if luasnip and luasnip.expand_or_locally_jumpable() then
    return "<Plug>luasnip-expand-or-jump"
  end
  if vim.snippet.active({ direction = 1 }) then
    return "<Cmd>lua vim.snippet.jump(1)<CR>"
  end
end

local function snippet_backward()
  local luasnip = package.loaded.luasnip
  if luasnip and luasnip.locally_jumpable(-1) then
    return "<Plug>luasnip-jump-prev"
  end
  if vim.snippet.active({ direction = -1 }) then
    return "<Cmd>lua vim.snippet.jump(-1)<CR>"
  end
end

local function markdown_node(row, col)
  local parser = vim.treesitter.get_parser(0, "markdown")
  if parser then
    -- Insert-mode edits may precede the highlighter's next parse.
    parser:parse({ row, row + 1 })
    return vim.treesitter.get_node({ lang = "markdown", pos = { row, col } })
  end
end

local function markdown_item()
  if vim.bo.filetype ~= "markdown" or vim.fn.mode() ~= "i" then
    return
  end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  if col ~= #line then
    return
  end
  local indent, bullet, body = line:match("^([ \t]*)([-+*])[ \t]+(.*)$")
  if not indent then
    return
  end
  local ok, node = pcall(markdown_node, row - 1, #indent)
  if not ok or not node then
    return
  end
  while node do
    if node:type() == "fenced_code_block" then
      return
    end
    node = node:parent()
  end
  local task = body:match("^%[[ xX]%]%f[ \t%z]")
  if task then
    body = body:sub(4)
  end
  return {
    row = row,
    indent = indent,
    marker = bullet .. (task and " [ ] " or " "),
    empty = body:match("^[ \t]*$") ~= nil,
  }
end

map({ "i", "s" }, "<Tab>", function()
  if vim.fn.pumvisible() == 1 then
    return "<C-n>"
  end
  local snippet = snippet_forward()
  if snippet then
    return snippet
  end
  local item = markdown_item()
  if item and item.empty then
    return "<C-t>"
  end
  -- CTRL-X CTRL-N searches only this buffer, without needing an LSP server.
  -- Preserve literal Tab for indentation and after non-keyword characters.
  local before_cursor = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
  if vim.api.nvim_get_mode().mode == "i" and vim.fn.matchstr(before_cursor, [[\k\+$]]) ~= "" then
    return "<C-x><C-n>"
  end
  return "<Tab>"
end, { expr = true, silent = true, desc = "补全文件内关键词或展开片段" })
map({ "i", "s" }, "<S-Tab>", function()
  if vim.fn.pumvisible() == 1 then
    return "<C-p>"
  end
  local snippet = snippet_backward()
  if snippet then
    return snippet
  end
  if vim.bo.filetype == "markdown" and vim.fn.mode() == "i" then
    local item = markdown_item()
    if (item and item.empty) or vim.api.nvim_get_current_line():sub(1, vim.fn.col(".") - 1):match("^[ \t]+$") then
      return "<C-d>"
    end
  end
  return "<S-Tab>"
end, { expr = true, silent = true, desc = "补全上一项或返回片段" })

local bracket_pairs = { { "(", ")" }, { "\\[", "\\]" }, { "{", "}" } }
local function skip_string_or_comment()
  local row, col = vim.fn.line(".") - 1, vim.fn.col(".") - 1
  local ok, captures = pcall(vim.treesitter.get_captures_at_pos, 0, row, col)
  if ok then
    for _, capture in ipairs(captures) do
      if capture.capture:match("^string") or capture.capture:match("^comment") then
        return true
      end
    end
  end
  local syntax = vim.fn.synIDattr(vim.fn.synID(row + 1, col + 1, true), "name"):lower()
  return syntax:find("string", 1, true) ~= nil or syntax:find("comment", 1, true) ~= nil
end

local jump_cmd = "<Cmd>lua require('config.keymaps').jump_out_of_bracket()<CR>"

local function jump_out_of_bracket(accepted)
  if accepted and vim.snippet.active() then
    -- Native expansion queues Select-mode keys after CompleteDone.
    vim.api.nvim_feedkeys(vim.keycode(jump_cmd), "n", false)
    return
  end
  if vim.fn.mode() == "s" then
    vim.api.nvim_feedkeys(vim.keycode("<Esc>i" .. jump_cmd), "in", false)
    return
  end
  local target
  for _, pair in ipairs(bracket_pairs) do
    local pos = vim.fn.searchpairpos(pair[1], "", pair[2], "cnW", skip_string_or_comment, 0, 50)
    if pos[1] > 0 and (not target or pos[1] < target[1] or (pos[1] == target[1] and pos[2] < target[2])) then
      target = pos
    end
  end
  if target then
    -- Search columns are one-based; that same number is just past the ASCII closer.
    vim.api.nvim_win_set_cursor(0, target)
  end
end

local function accept_and_jump()
  -- Acceptance can change the text, so search only after CompleteDone.
  if vim.fn.pumvisible() == 1 then
    return "<C-y><Cmd>lua require('config.keymaps').jump_out_of_bracket(true)<CR>"
  end
  return jump_cmd
end

map("i", "<C-Tab>", accept_and_jump, { expr = true, silent = true, desc = "跳出当前括号" })
map("i", "<M-l>", accept_and_jump, { expr = true, silent = true, desc = "跳出当前括号（终端备用键）" })

-- A run of empty quote lines (`>` with nothing after it) is how an Obsidian
-- callout ends. Pressing <Enter> on one collapses the whole run into a single
-- blank line and puts the cursor on the line below, so the callout stays tidy
-- and the next paragraph starts outside the quote. Exported at the bottom of
-- this file for the <Cmd> mapping below.
local function blank_quote_line(row)
  local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
  return line ~= nil and line:match("^%s*>%s*$") ~= nil
end

local function collapse_quote_run()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  if not blank_quote_line(row) then
    return
  end

  -- The whole contiguous run counts, not just the lines above the cursor, or a
  -- second empty `>` left below would survive the collapse.
  local first, final = row, row
  while first > 1 and blank_quote_line(first - 1) do
    first = first - 1
  end
  while final < vim.api.nvim_buf_line_count(0) and blank_quote_line(final + 1) do
    final = final + 1
  end

  -- Replace the run with one blank line, then keep a line below for the cursor
  -- so the next paragraph starts outside the quote.
  vim.api.nvim_buf_set_lines(0, first - 1, final, false, { "" })
  if vim.api.nvim_buf_line_count(0) < first + 1 then
    vim.api.nvim_buf_set_lines(0, first, first, false, { "" })
  end
  vim.api.nvim_win_set_cursor(0, { first + 1, 0 })
  vim.cmd("startinsert")
end

local function list_enter()
  local item = markdown_item()
  if not item then
    return
  end
  local row = item.row
  local line
  if item.empty then
    local width = math.max(0, vim.fn.indent(".") - vim.fn.shiftwidth())
    line = item.indent == "" and "" or string.rep(" ", width) .. item.marker
    vim.api.nvim_buf_set_lines(0, row - 1, row, false, { line })
  else
    line = item.indent .. item.marker
    vim.api.nvim_buf_set_lines(0, row, row, false, { line })
    row = row + 1
  end
  vim.api.nvim_win_set_cursor(0, { row, #line })
end

map("i", "<CR>", function()
  if vim.fn.pumvisible() == 1 then
    return "<C-y>"
  end
  if vim.bo.filetype == "markdown" and blank_quote_line(vim.api.nvim_win_get_cursor(0)[1]) then
    return "<Cmd>lua require('config.keymaps').collapse_quote_run()<CR>"
  end
  if markdown_item() then
    return "<Cmd>lua require('config.keymaps').list_enter()<CR>"
  end
  -- Inside a pair registered by mini.pairs this opens an indented block;
  -- otherwise MiniPairs.cr() returns a plain <CR>.
  local ok, pairs = pcall(require, "mini.pairs")
  return ok and pairs.cr() or "<CR>"
end, { expr = true, desc = "确认补全或展开成对括号" })

-- Switch windows with Ctrl and a direction key.
map("n", "<C-h>", "<C-w>h", { desc = "左侧窗口" })
map("n", "<C-j>", "<C-w>j", { desc = "下方窗口" })
map("n", "<C-k>", "<C-w>k", { desc = "上方窗口" })
map("n", "<C-l>", "<C-w>l", { desc = "右侧窗口" })
map("n", "<leader>wv", "<cmd>vsplit<CR>", { desc = "垂直分屏" })
map("n", "<leader>ws", "<cmd>split<CR>", { desc = "水平分屏" })
map("n", "<leader>wd", "<cmd>close<CR>", { desc = "关闭窗口" })
map("n", "<leader>w=", "<C-w>=", { desc = "均分窗口" })

-- Keep buffer navigation available before Snacks loads.
map("n", "<leader>bn", "<cmd>bnext<CR>", { desc = "下一个文件" })
map("n", "<leader>bp", "<cmd>bprevious<CR>", { desc = "上一个文件" })

-- Move selected lines up or down and keep them selected.
map("v", "J", ":move '>+1<CR>gv=gv", { desc = "选区下移" })
map("v", "K", ":move '<-2<CR>gv=gv", { desc = "选区上移" })
map("v", "<", "<gv", { desc = "减少缩进" })
map("v", ">", ">gv", { desc = "增加缩进" })

return {
  collapse_quote_run = collapse_quote_run,
  jump_out_of_bracket = jump_out_of_bracket,
  list_enter = list_enter,
}

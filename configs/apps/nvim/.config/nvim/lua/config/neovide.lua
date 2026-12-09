-- Neovide-only chrome. Terminal nvim never reaches the body below.
if not vim.g.neovide then
  return
end

-- Same families as kitty: Fantasque first, LXGW WenKai Mono for CJK.
vim.o.guifont = "FantasqueSansM Nerd Font Mono,LXGW WenKai Mono:h22"

vim.g.neovide_scale_factor = 1.0
vim.g.neovide_padding_top = 8
vim.g.neovide_padding_bottom = 8
vim.g.neovide_padding_left = 8
vim.g.neovide_padding_right = 8

vim.g.neovide_opacity = 0.85
vim.g.neovide_normal_opacity = 0.85

vim.g.neovide_cursor_animation_length = 0.08
vim.g.neovide_cursor_short_animation_length = 0.04
vim.g.neovide_cursor_trail_size = 0.4
vim.g.neovide_cursor_vfx_mode = "pixiedust"
vim.g.neovide_cursor_vfx_opacity = 0.35
vim.g.neovide_cursor_vfx_particle_density = 12.0
vim.g.neovide_cursor_vfx_particle_lifetime = 0.8

vim.g.neovide_scroll_animation_length = 0.15
vim.g.neovide_refresh_rate = 0
vim.g.neovide_refresh_rate_idle = 5
vim.g.neovide_hide_mouse_when_typing = true

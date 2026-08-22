-- ~/.config/nvim/init.lua —— 极简无插件配置
-- 想加插件时再引入 lazy.nvim，日常改配置文件这些就够了。

vim.g.mapleader = " "

local o = vim.opt
o.number = true
o.signcolumn = "yes"
o.cursorline = true
o.termguicolors = true
o.scrolloff = 5
o.wrap = false
o.mouse = "a"

-- 缩进：默认 2 空格，Python/SQL 走 4 空格（见下方 autocmd）
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.softtabstop = 2
o.smartindent = true

-- 搜索
o.ignorecase = true
o.smartcase = true
o.incsearch = true
o.hlsearch = true

-- 文件与撤销
o.swapfile = false
o.backup = false
o.undofile = true          -- 持久化 undo，关掉再打开也能撤销
o.updatetime = 250
o.timeoutlen = 400

-- 内置补全：Ctrl+N / Ctrl+X Ctrl+F(路径) / Ctrl+X Ctrl+L(整行)
o.completeopt = { "menuone", "noselect" }
o.wildmode = "longest:full,full"

-- 系统剪贴板；SSH 场景下 Neovim 0.10+ 会自动用 OSC52
o.clipboard = "unnamedplus"

-- 显示不可见字符 —— 排查 YAML / TOML 缩进问题时很关键
o.list = true
o.listchars = { tab = "» ", trail = "·", nbsp = "␣" }

vim.cmd.colorscheme("habamax")   -- 内置暗色主题，不需要下载

-- ── 快捷键 ────────────────────────────────────────────────────────────────
local map = vim.keymap.set
map("n", "<leader>w", "<cmd>write<cr>",      { desc = "保存" })
map("n", "<leader>q", "<cmd>quit<cr>",       { desc = "退出" })
map("n", "<esc>",     "<cmd>nohlsearch<cr>", { desc = "清除搜索高亮" })
map("n", "<leader>e", "<cmd>Explore<cr>",    { desc = "文件浏览（内置 netrw）" })
map("t", "<esc><esc>", "<C-\\><C-n>",        { desc = "退出终端模式" })

-- ── 自动命令 ──────────────────────────────────────────────────────────────
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "python", "sql" },
  callback = function()
    vim.opt_local.shiftwidth = 4
    vim.opt_local.tabstop = 4
    vim.opt_local.softtabstop = 4
  end,
})

-- 复制后高亮一下，确认选中范围
vim.api.nvim_create_autocmd("TextYankPost", {
  callback = function()
    local hl = vim.hl or vim.highlight   -- 0.11 改名，兼容两边
    hl.on_yank({ timeout = 150 })
  end,
})

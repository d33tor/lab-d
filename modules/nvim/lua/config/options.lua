vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.expandtab = true
vim.opt.conceallevel = 2
vim.opt.showtabline = 2

vim.opt.number = true
vim.opt.relativenumber = true

vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99

vim.opt.termguicolors = true
vim.cmd.colorscheme("gruber-darker")

vim.g.mapleader = " "
vim.keymap.set("n", "<leader>w", "<cmd>write<CR>")
vim.keymap.set("n", "<leader>q", "<cmd>quit<CR>")
vim.keymap.set("n", "<leader>wq", ":wq<CR>")

vim.keymap.set("n", "H", "<C-w>h", { noremap = true, silent = true })
vim.keymap.set("n", "J", "<C-w>j", { noremap = true, silent = true })
vim.keymap.set("n", "K", "<C-w>k", { noremap = true, silent = true })
vim.keymap.set("n", "L", "<C-w>l", { noremap = true, silent = true })

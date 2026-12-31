local home = vim.env.HOME
local config_dir = vim.fn.stdpath("config")

vim.g.mapleader = ","

---------------------------------------------------------------------------
-- 基本設定
---------------------------------------------------------------------------
local opt = vim.opt

-- 表示
opt.number = true
opt.cursorline = true
opt.signcolumn = "yes"
opt.scrolloff = 10
opt.laststatus = 3
opt.title = true
opt.breakindent = true
opt.splitright = true
opt.splitbelow = true

-- 検索
opt.ignorecase = true
opt.smartcase = true
opt.inccommand = "split"

-- インデント（shiftwidth = 0 で tabstop に追従）
opt.expandtab = true
opt.tabstop = 2
opt.shiftwidth = 0
opt.softtabstop = -1
opt.smartindent = true

-- 編集
opt.clipboard = "unnamedplus"
opt.fileencodings = { "utf-8", "euc-jp", "cp932" }
opt.updatetime = 300
opt.swapfile = false
opt.undofile = true

---------------------------------------------------------------------------
-- キーマップ
---------------------------------------------------------------------------
local map = vim.keymap.set

map("i", "jj", "<Esc>")
map("n", "<Esc>", "<Cmd>nohlsearch<CR>")
map("n", "<F1>", "<Cmd>edit $MYVIMRC<CR>", { desc = "設定ファイルを開く" })

-- 折り返し行は表示行単位で移動する（5j のような件数指定時は通常どおり）
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true })

-- 画面分割と移動
map("n", "ss", "<Cmd>split<CR>")
map("n", "sv", "<Cmd>vsplit<CR>")
map("n", "sh", "<C-w>h")
map("n", "sj", "<C-w>j")
map("n", "sk", "<C-w>k")
map("n", "sl", "<C-w>l")

---------------------------------------------------------------------------
-- ファイル一覧（netrw）
---------------------------------------------------------------------------
vim.g.netrw_banner = 0
vim.g.netrw_liststyle = 3

local opening_explorer = false

local function resize_explorer()
  local width = math.max(1, math.floor(vim.o.columns * 0.1))
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "netrw" then
      vim.api.nvim_win_set_width(win, width)
    end
  end
end

local function toggle_explorer()
  opening_explorer = true
  vim.cmd("Lexplore")
  vim.schedule(function()
    resize_explorer()
    opening_explorer = false
  end)
end

map("n", "<C-e>", toggle_explorer, { silent = true, desc = "ファイル一覧の開閉" })
map("n", "<leader>e", toggle_explorer, { silent = true, desc = "ファイル一覧の開閉" })

---------------------------------------------------------------------------
-- 自動処理
---------------------------------------------------------------------------
local group = vim.api.nvim_create_augroup("UserConfig", { clear = true })
local autocmd = vim.api.nvim_create_autocmd

autocmd("VimResized", { group = group, callback = resize_explorer })

-- 最後のファイルを閉じたら、ファイル一覧だけを残さず終了する
autocmd("BufDelete", {
  group = group,
  callback = function(args)
    if opening_explorer or vim.bo[args.buf].buftype ~= "" or vim.api.nvim_buf_get_name(args.buf) == "" then
      return
    end
    vim.schedule(function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted then
          local ft = vim.bo[buf].filetype
          local is_explorer = ft == "netrw" or ft == "TelescopePrompt"
          if not is_explorer and (vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf) ~= "") then
            return
          end
        end
      end
      vim.cmd("quitall")
    end)
  end,
})

autocmd("TextYankPost", {
  group = group,
  callback = function()
    vim.hl.on_yank()
  end,
})

-- 前回のカーソル位置に戻る
autocmd("BufReadPost", {
  group = group,
  callback = function(args)
    if vim.bo[args.buf].filetype:match("^git") then
      return
    end
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(args.buf) then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

---------------------------------------------------------------------------
-- プラグイン（dpp.vim）: 一覧は plugins.toml、読み込み処理は dpp.ts
---------------------------------------------------------------------------
local function setup_dpp()
  local base = home .. "/.cache/dpp"
  local repos = base .. "/repos/github.com/"
  local config = config_dir .. "/dpp.ts"

  if vim.fn.isdirectory(repos .. "Shougo/dpp.vim") == 0 then
    vim.notify("dpp.vim が見つかりません: " .. repos .. "Shougo/dpp.vim", vim.log.levels.WARN)
    return
  end

  -- IDE などから起動すると PATH に ~/.local/bin がないことがある
  local deno = vim.fn.exepath("deno")
  if deno == "" then
    deno = home .. "/.local/bin/deno"
  end
  if vim.fn.executable(deno) == 0 then
    vim.notify("Deno が見つからないため、プラグインを読み込みません", vim.log.levels.WARN)
    return
  end
  vim.g["denops#deno"] = deno

  -- state は load_state() を呼んだ時点の runtimepath を保存・復元するため、
  -- dpp 関連のプラグインはすべて先に登録しておく
  for _, repo in ipairs({
    "denops/denops.vim",
    "Shougo/dpp.vim",
    "Shougo/dpp-ext-installer",
    "Shougo/dpp-ext-lazy",
    "Shougo/dpp-ext-toml",
    "Shougo/dpp-protocol-git",
  }) do
    opt.runtimepath:prepend(repos .. repo)
  end
  local dpp = require("dpp")

  -- state には Neovim 本体の絶対パスも入る。brew upgrade 後に古い state を
  -- 読まないよう、本体のパスごとに名前を分ける
  local state_name = "nvim-" .. vim.fn.sha256(vim.env.VIMRUNTIME):sub(1, 8)

  local function make_state()
    dpp.make_state(base, config, state_name)
  end

  -- load_state() は読み込みに「失敗した」とき true を返す
  if dpp.load_state(base, state_name) then
    autocmd("User", { group = group, pattern = "DenopsReady", once = true, callback = make_state })
  end

  -- 設定を保存したら state を作り直す（反映は次回起動時）
  autocmd("BufWritePost", {
    group = group,
    pattern = { "*/nvim/init.lua", "*/nvim/dpp.ts", "*/nvim/plugins.toml" },
    callback = make_state,
  })
  autocmd("User", {
    group = group,
    pattern = "Dpp:makeStatePost",
    callback = function()
      vim.notify("dpp: state を更新しました")
    end,
  })

  local command = vim.api.nvim_create_user_command
  command("DppMakeState", make_state, {})
  command("DppInstall", function()
    dpp.async_ext_action("installer", "install")
  end, {})
  command("DppUpdate", function()
    dpp.async_ext_action("installer", "update")
  end, {})
end

setup_dpp()
require("plugins")

-- dpp の state は読み込み時に filetype を無効化するため、必ず最後に戻す
vim.cmd("filetype plugin indent on")
vim.cmd("syntax enable")

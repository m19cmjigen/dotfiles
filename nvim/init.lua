local dpp_src = "$HOME/.cache/dpp/repos/github.com/Shougo/dpp.vim"
-- プラグイン内のLuaモジュールを読み込むため、先にruntimepathに追加する
vim.opt.runtimepath:prepend(dpp_src) 
local dpp = require("dpp")

local dpp_base = "~/.cache/dpp/"
local dpp_config = "~/.config/nvim/dpp.ts"

local denops_src = "$HOME/.cache/dpp/repos/github.com/vim-denops/denops.vim"

local ext_toml = "$HOME/.cache/dpp/repos/github.com/Shougo/dpp-ext-toml"
local ext_lazy = "$HOME/.cache/dpp/repos/github.com/Shougo/dpp-ext-lazy"
local ext_installer = "$HOME/.cache/dpp/repos/github.com/Shougo/dpp-ext-installer"
local ext_git = "$HOME/.cache/dpp/repos/github.com/Shougo/dpp-protocol-git"

vim.opt.number = true

-- Keep the window focused on the first file passed on the command line.
-- Opening netrw here would take focus away from that file and leave an
-- explorer buffer behind after the last file is closed.
vim.api.nvim_create_autocmd("BufDelete", {
  callback = function(args)
    if vim.g.opening_explorer or vim.bo[args.buf].buftype ~= "" or vim.api.nvim_buf_get_name(args.buf) == "" then
      return
    end

    vim.schedule(function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted then
          local is_explorer = vim.bo[buf].filetype == "netrw" or vim.bo[buf].filetype == "TelescopePrompt"
          if not is_explorer and (vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf) ~= "") then
            return
          end
        end
      end
      vim.cmd("quitall")
    end)
  end,
})

local function resize_explorer()
  local width = math.max(1, math.floor(vim.o.columns * 0.1))
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "netrw" then
      vim.api.nvim_win_set_width(win, width)
    end
  end
end

vim.api.nvim_create_autocmd("VimResized", { callback = resize_explorer })

vim.keymap.set("n", "<C-e>", function()
  vim.g.opening_explorer = true
  vim.cmd("Lexplore")
  vim.schedule(function()
    resize_explorer()
    vim.g.opening_explorer = false
  end)
end, { noremap = true, silent = true })

vim.opt.runtimepath:append(ext_toml)
vim.opt.runtimepath:append(ext_git)
vim.opt.runtimepath:append(ext_lazy)
vim.opt.runtimepath:append(ext_installer)

-- denops shared serverの設定
-- vim.g.denops_server_addr = "127.0.0.1:34141"

-- denopsのデバッグフラグ
-- denopsプラグインの開発をしない場合は0(デフォルト)にしてください
-- vim.g["denops#debug"] = 1

if dpp.load_state(dpp_base) then
  vim.opt.runtimepath:prepend(denops_src)

  vim.api.nvim_create_autocmd("User", {
	  pattern = "DenopsReady",
  	callback = function ()
		vim.notify("vim load_state is failed")
  		dpp.make_state(dpp_base, dpp_config)
  	end
  })
end

-- これはなくても大丈夫です。
vim.api.nvim_create_autocmd("User", {
	pattern = "Dpp:makeStatePost",
	callback = function ()
		vim.notify("dpp make_state() is done")
	end
})

-- プラグインの設定。未インストールのものは何もせず読み飛ばす。
local map = vim.keymap.set

local function with(name, fn)
  local ok, mod = pcall(require, name)
  if ok then
    fn(mod)
  end
end

---------------------------------------------------------------------------
-- 外部ツール（:DevToolsInstall でまとめて導入）
-- Java の jdtls と、検索に使う ripgrep は Homebrew で入れる
---------------------------------------------------------------------------
local tools = {
  "vtsls", -- TypeScript / JavaScript
  "eslint-lsp",
  "json-lsp",
  "yaml-language-server",
  "prettier",
  "vscode-spring-boot-tools",
  "tree-sitter-cli",
}

local parsers = {
  "java", "javadoc", "properties", "xml", "groovy", "kotlin", "sql",
  "typescript", "tsx", "javascript", "jsdoc", "html", "css",
  "json", "yaml", "toml", "dockerfile", "bash",
}

with("mason", function(mason)
  mason.setup()
  vim.api.nvim_create_user_command("DevToolsInstall", function()
    vim.cmd("MasonInstall " .. table.concat(tools, " "))
  end, { desc = "言語サーバーなどをまとめて導入" })
end)

---------------------------------------------------------------------------
-- 構文ハイライト
---------------------------------------------------------------------------
-- パーサーの導入先。dpp の state が古いと runtimepath から漏れるため明示する
vim.opt.runtimepath:prepend(vim.fn.stdpath("data") .. "/site")

with("nvim-treesitter", function(ts)
  vim.api.nvim_create_user_command("DevParsersInstall", function()
    ts.install(parsers, { summary = true })
  end, { desc = "構文解析パーサーをまとめて導入" })
end)

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("UserTreesitter", { clear = true }),
  callback = function(args)
    pcall(vim.treesitter.start, args.buf)
  end,
})

---------------------------------------------------------------------------
-- 補完
---------------------------------------------------------------------------
with("blink.cmp", function(blink)
  blink.setup({
    -- Enter で確定、Tab / S-Tab で選択
    keymap = {
      preset = "enter",
      ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
      ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
    },
    completion = {
      list = { selection = { preselect = false } },
      documentation = { auto_show = true },
      -- 専用フォントが必要なアイコンの代わりに、種類を文字で表示する
      menu = { draw = { columns = { { "label", "label_description", gap = 1 }, { "kind" } } } },
    },
    signature = { enabled = true },
    -- ビルド済みバイナリをダウンロードしない
    fuzzy = { implementation = "lua" },
  })
  vim.lsp.config("*", { capabilities = blink.get_lsp_capabilities() })
end)

---------------------------------------------------------------------------
-- 言語サーバー
---------------------------------------------------------------------------
vim.diagnostic.config({
  virtual_text = true,
  severity_sort = true,
  float = { source = true },
})

local mason_packages = vim.fn.stdpath("data") .. "/mason/packages"

-- インストール済みの JDK を、プロジェクトの Java バージョンに応じて使わせる
local function java_runtimes()
  local runtimes = {}
  local newest, newest_home = 0, nil
  for _, jdk in ipairs(vim.fn.glob("/Library/Java/JavaVirtualMachines/*/Contents/Home", true, true)) do
    local release = io.open(jdk .. "/release")
    if release then
      local major = release:read("*a"):match('JAVA_VERSION="(%d+)')
      release:close()
      if major and tonumber(major) >= 9 then
        table.insert(runtimes, { name = "JavaSE-" .. major, path = jdk })
        -- jdtls 自体は Java 21 以上で動く
        if tonumber(major) >= 21 and tonumber(major) > newest then
          newest, newest_home = tonumber(major), jdk
        end
      end
    end
  end
  return runtimes, newest_home
end

-- Lombok が生成するコードを jdtls に認識させるための jar。
-- Gradle / Maven のキャッシュにある中で最も新しいものを使う
local function find_lombok()
  local home = vim.env.HOME
  local newest, newest_version
  for _, pattern in ipairs({
    home .. "/.gradle/caches/modules-2/files-2.1/org.projectlombok/lombok/*/*/lombok-*.jar",
    home .. "/.m2/repository/org/projectlombok/lombok/*/lombok-*.jar",
  }) do
    for _, jar in ipairs(vim.fn.glob(pattern, true, true)) do
      local version = vim.version.parse(jar:match("lombok%-([%d%.]+)%.jar$") or "")
      if version and (not newest_version or version > newest_version) then
        newest, newest_version = jar, version
      end
    end
  end
  return newest
end

with("lspconfig", function()
  vim.lsp.config("vtsls", {
    settings = {
      typescript = {
        preferences = { importModuleSpecifier = "non-relative" },
        updateImportsOnFileMove = { enabled = "always" },
      },
      vtsls = { autoUseWorkspaceTsdk = true },
    },
  })

  -- vim.lsp.enable() より先に登録し、jdtls の起動前に環境変数を設定する
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "java",
    once = true,
    callback = function()
      -- .project などをプロジェクト直下ではなくキャッシュ側に作らせる
      local args = { "-Djava.import.generatesMetadataFilesAtProjectRoot=false" }
      local lombok = find_lombok()
      if lombok then
        table.insert(args, "-javaagent:" .. lombok)
      end
      vim.env.JDTLS_JVM_ARGS = table.concat(args, " ")
    end,
  })

  -- Homebrew の JDK は OS に追加した証明書を信頼せず、Gradle の取得に失敗することがある。
  -- /Library/Java に JDK があれば、そちらで Java 系のサーバーを起動する
  local runtimes, server_java_home = java_runtimes()

  local bundles = {}
  if vim.fn.isdirectory(mason_packages .. "/vscode-spring-boot-tools") == 1 then
    with("spring_boot", function(spring)
      -- nvim-jdtls の同名ハンドラーは戻り値なしのコマンドでエラーになるため、先に登録する
      vim.lsp.handlers["workspace/executeClientCommand"] = spring.execute_client_command
      spring.setup({
        java_cmd = server_java_home and (server_java_home .. "/bin/java") or nil,
        -- 使わない MCP サーバー（ローカルの待受ポート）を起動させない
        jvm_args = { "-Dspring.main.web-application-type=NONE" },
        project_filter = function(root)
          return require("spring_boot.util").has_spring_boot_dependency(root)
        end,
      })
      bundles = spring.java_extensions()
    end)
  end

  vim.lsp.config("jdtls", {
    cmd_env = server_java_home and { JAVA_HOME = server_java_home } or nil,
    init_options = { bundles = bundles },
    settings = {
      java = {
        configuration = {
          runtimes = runtimes,
          updateBuildConfiguration = "interactive",
        },
        eclipse = { downloadSources = true },
        maven = { downloadSources = true },
        signatureHelp = { enabled = true },
      },
    },
  })

  for server, command in pairs({
    vtsls = "vtsls",
    eslint = "vscode-eslint-language-server",
    jsonls = "vscode-json-language-server",
    yamlls = "yaml-language-server",
    jdtls = "jdtls",
  }) do
    if vim.fn.executable(command) == 1 then
      vim.lsp.enable(server)
    end
  end
end)

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup("UserLsp", { clear = true }),
  callback = function(args)
    local function bmap(lhs, rhs, desc)
      map("n", lhs, rhs, { buffer = args.buf, desc = desc })
    end
    -- K / grn / gra / grr / gri は Neovim 標準のまま使う
    bmap("gd", vim.lsp.buf.definition, "定義へ移動")
    bmap("gy", vim.lsp.buf.type_definition, "型定義へ移動")

    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client and client.name == "jdtls" then
      with("jdtls", function(jdtls)
        bmap("<leader>o", jdtls.organize_imports, "import を整理")
      end)
    elseif client and client.name == "vtsls" then
      bmap("<leader>o", function()
        vim.lsp.buf.code_action({
          context = { only = { "source.organizeImports" }, diagnostics = {} },
          apply = true,
        })
      end, "import を整理")
    end
  end,
})

---------------------------------------------------------------------------
-- 整形（保存時の自動整形はしない）
---------------------------------------------------------------------------
with("conform", function(conform)
  local prettier = { "prettier" }
  conform.setup({
    formatters_by_ft = {
      typescript = prettier,
      typescriptreact = prettier,
      javascript = prettier,
      javascriptreact = prettier,
      json = prettier,
      css = prettier,
      html = prettier,
    },
    default_format_opts = { lsp_format = "fallback" },
  })
  map({ "n", "x" }, "<leader>m", function()
    conform.format({ async = true })
  end, { desc = "整形" })
end)

---------------------------------------------------------------------------
-- 検索・Git
---------------------------------------------------------------------------
with("telescope", function(telescope)
  telescope.setup({
    defaults = {
      sorting_strategy = "ascending",
      layout_config = { height = 0.9, prompt_position = "top" },
      file_ignore_patterns = { "^%.git/", "node_modules/", "^target/", "/target/", "^build/", "/build/" },
    },
  })
  local builtin = require("telescope.builtin")
  map("n", "<leader>f", function()
    builtin.find_files({ hidden = true })
  end, { desc = "ファイル検索" })
  map("n", "<leader>r", builtin.live_grep, { desc = "全文検索" })
  map("n", "<leader>b", builtin.buffers, { desc = "開いているファイル" })
  map("n", "<leader>s", builtin.lsp_dynamic_workspace_symbols, { desc = "クラス・関数を検索" })
  map("n", "<leader>d", builtin.diagnostics, { desc = "エラー・警告の一覧" })
end)

with("gitsigns", function(gitsigns)
  gitsigns.setup()
end)

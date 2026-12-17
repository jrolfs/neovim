local config = require('plugins.lsp.nvim-lspconfig')

require('lazy-lsp').setup {
  use_vim_lsp_config = true,
  excluded_servers = {
    'denols',        -- TypeScript: if I ever start using Deno, I'll need to figure out how to load this selectively
    'rls',           -- Rust: no longer supported (prefer `rust-analyzer`
    'rust_analyzer', -- Letting 'rustaceanvim' manage this
    'sqls',          -- Deprecated (prefer `sqlls`)
    -- Getting errors for these after latest nvim plugin update
    'dolmenls',
    'gdscript',
    'jqls',
    -- Getting errors for these after latest nvim plugin update (part 2)
    'jdtls',
    -- Prefer Ruby LSP + standardrb
    'solargraph',
    -- Not yet in lspconfig
    'ty',
    'quick_lint_js',
    'oxlint', -- Managed manually with node_modules binary detection
    'oxfmt',  -- Using conform.nvim instead
    'ts_ls',  -- Managed manually in typescript.lua (prefers the project's native compiler)
  },
  default_config = {
    on_attach = config.on_attach
  },
  configs = {
    lua_ls = {
      on_attach = function(client, bufnr)
          -- Opt out of semantic token highlighting.
          client.server_capabilities.semanticTokensProvider = nil
          config.on_attach(client, bufnr)
      end
    },
    jsonls = {
      cmd = { 'vscode-json-language-server', '--stdio' },
      root_markers = {},
      root_dir = function(bufnr, on_dir)
        local fname = vim.api.nvim_buf_get_name(bufnr)
        on_dir(vim.fs.root(bufnr, '.git') or vim.fs.dirname(fname))
      end,
      settings = {
        json = {
          validate = { enable = true },
          schemas = {
            -- Zed serves its schema only as zed://schemas/settings, generated
            -- from the running install, so this is a snapshot exported from
            -- Zed. Mapped here rather than with `$schema` so Zed keeps its
            -- live one.
            {
              fileMatch = { '**/.config/zed/settings.json' },
              url = 'file://' .. vim.fn.expand('~/.config/zed/settings.schema.json'),
            },
          },
        },
      },
    },
    tailwindcss = {
      root_dir = function(bufnr, on_dir)
        local fname = vim.api.nvim_buf_get_name(bufnr)
        local root = vim.fs.dirname(vim.fs.find({
          'tailwind.config.js',
          'tailwind.config.cjs',
          'tailwind.config.mjs',
          'tailwind.config.ts',
          'postcss.config.js',
          'postcss.config.cjs',
          'postcss.config.mjs',
          'postcss.config.ts',
        }, { path = fname, upward = true })[1])
        if root then
          on_dir(root)
        end
      end,
    },
    ltex = {
      filetypes = {
        "bib",
        -- "gitcommit", -- Spelling goes nuts on the diff
        "markdown",
        "org",
        "plaintex",
        "rst",
        "rnoweb",
        "tex",
      }
    },
  },
}

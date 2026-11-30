---@module "lazy"
---@type LazySpec
return {
  { "nvim-lua/plenary.nvim", lazy = false, priority = 1000 },

  -- Format-on-save engine
  {
    "stevearc/conform.nvim",
    event = { "BufReadPre", "BufNewFile" },
    keys = {
      {
        "<leader>cf",
        function()
          require("conform").format({ async = true, lsp_fallback = true })
        end,
        mode = { "n", "v" },
        desc = "Format buffer",
      },
    },
    opts = function()
      local cfg = require("xishell.config")
      local disabled_ft = cfg.get("format_disabled_ft") or {}

      -- Prettier-based filetypes (DRY)
      local biome = { "biome", "prettierd", "prettier", stop_after_first = true }
      local biome_fts = {
        "javascript", "typescript", "javascriptreact", "typescriptreact",
        "vue", "svelte", "css", "json", "jsonc",
      }
      local prettier = { "prettierd", "prettier", stop_after_first = true }
      local prettier_fts = {
        "scss", "less", "html",
        "yaml", "markdown", "markdown.mdx",
      }

      local formatters_by_ft = {
        lua = { "stylua" },
        sh = { "shfmt" },
        bash = { "shfmt" },
        zsh = { "shfmt" },
        python = { "ruff_fix", "ruff_format" },
        c = { "clang-format" },
        cpp = { "clang-format" },
        java = { "google-java-format" },
        go = { "gofumpt", "goimports-reviser" },
        rust = { "rustfmt" },
        toml = { "taplo" },
        sql = { "sql-formatter" },
      }

      -- Add biome filetypes (falls back to prettier if no biome config found)
      for _, ft in ipairs(biome_fts) do
        formatters_by_ft[ft] = biome
      end
      -- Add prettier-only filetypes
      for _, ft in ipairs(prettier_fts) do
        formatters_by_ft[ft] = prettier
      end

      return {
        -- Run formatting on save (falls back to LSP if none configured)
        format_on_save = function(bufnr)
          local ft = vim.bo[bufnr].filetype
          -- Skip disabled filetypes from config
          if vim.tbl_contains(disabled_ft, ft) then
            return nil
          end
          -- cubemx regenerates these and vendor code keeps its own style
          local name = vim.api.nvim_buf_get_name(bufnr)
          if (ft == "c" or ft == "cpp") and name:match("/vendor/") then
            return nil
          end
          local ioc = vim.fs.find(function(n) return n:match("%.ioc$") end,
            { path = vim.fs.dirname(name), upward = true, type = "file" })[1]
          if ioc then
            local rel = name:sub(#vim.fs.dirname(ioc) + 2)
            for _, dir in ipairs({ "Core/", "Drivers/", "Middlewares/" }) do
              if vim.startswith(rel, dir) then return nil end
            end
          end
          -- Disable for very large files
          local ok, stats = pcall(vim.loop.fs_stat, name)
          if ok and stats and stats.size > 1024 * 1024 then
            return nil
          end
          return { timeout_ms = 2000, lsp_fallback = true }
        end,

        formatters_by_ft = formatters_by_ft,

        -- Per-formatter args (optional)
        formatters = {
          shfmt = { prepend_args = { "-i", "2", "-ci" } },
          stylua = { prepend_args = { "--search-parent-directories" } },
          ["google-java-format"] = {
            prepend_args = { "--aosp" },
          },
        },
      }
    end,
  },
}

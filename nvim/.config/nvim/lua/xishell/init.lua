vim.g.mapleader = " "
vim.g.maplocalleader = "'"
vim.opt.termguicolors = true

-- Load central config (before plugins)
local config = require("xishell.config")

local function apply_local_config(path, chunk, err)
  if not chunk then
    vim.notify("Error loading " .. path .. ": " .. tostring(err), vim.log.levels.WARN)
    return
  end
  local ok, user_config = pcall(chunk)
  if ok and type(user_config) == "table" then
    config.setup(user_config)
  elseif not ok then
    vim.notify("Error loading " .. path .. ": " .. tostring(user_config), vim.log.levels.WARN)
  end
end

-- home first so project .nvim.lua wins
local function load_local_config()
  local home = vim.fn.expand("~/.nvim.lua")
  local cwd = vim.fn.getcwd() .. "/.nvim.lua"
  if vim.fn.filereadable(home) == 1 then
    apply_local_config(home, loadfile(home))
  end
  if cwd ~= home and vim.fn.filereadable(cwd) == 1 then
    -- cloned repos can ship .nvim.lua, run only once trusted (:trust)
    local src = vim.secure.read(cwd)
    if type(src) == "string" then
      apply_local_config(cwd, load(src, "@" .. cwd))
    end
  end
end
load_local_config()

-- Custom filetype detection
vim.filetype.add({
  extension = {
    typ = "typst",
  },
})

require("xishell.lazy_init")
require("xishell.options")
require("xishell.keymaps")
require("xishell.auto")
require("xishell.c_projects")

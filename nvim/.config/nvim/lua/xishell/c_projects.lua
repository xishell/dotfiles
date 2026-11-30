-- C/C++ Project Configuration
-- Auto-detect and add include directories for C projects

local group = vim.api.nvim_create_augroup("CProjectIncludes", { clear = true })

vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  group = group,
  pattern = { "*.c", "*.h", "*.cpp", "*.hpp" },
  callback = function()
    -- Get the directory containing the current file
    local file_dir = vim.fn.expand("%:p:h")

    -- Try to find project root (directory with 'include' folder)
    local project_root = file_dir
    for _ = 1, 5 do  -- Search up to 5 levels up
      local include_dir = project_root .. "/include"
      if vim.fn.isdirectory(include_dir) == 1 then
        -- Add include directory to path
        vim.opt_local.path:append(include_dir)
        break
      end
      -- Go up one directory
      project_root = vim.fn.fnamemodify(project_root, ":h")
    end

    -- Always add current directory and parent to path
    vim.opt_local.path:append(file_dir)
    vim.opt_local.path:append(vim.fn.fnamemodify(file_dir, ":h"))

    -- :make uses meson, then the nearest Makefile above, else single-file clang
    local ext = vim.fn.expand("%:e")
    local meson_root = vim.fs.find("meson.build", { path = file_dir, upward = true, type = "file" })[1]
    local makefile = vim.fs.find("Makefile", { path = file_dir, upward = true, type = "file" })[1]

    local lima = require("xishell.lima")
    local in_vm = lima.owns(vim.fn.expand("%:p"))

    if in_vm then
      if makefile then
        local make_dir = vim.fn.fnamemodify(makefile, ":h")
        vim.opt_local.makeprg = lima.wrap("make -C " .. vim.fn.shellescape(lima.to_guest(make_dir)), file_dir)
      else
        -- binaries go to build/ which gitignore covers, QuickFixCmdPre creates it
        local src = lima.to_guest(vim.fn.expand("%:p"))
        local out = lima.to_guest(file_dir) .. "/build/" .. vim.fn.expand("%:t:r")
        vim.opt_local.makeprg = lima.wrap(
          string.format("cc %s -o %s -Wall -Wextra -g", vim.fn.shellescape(src), vim.fn.shellescape(out)),
          file_dir
        )
      end
    elseif meson_root then
      local meson_dir = vim.fn.fnamemodify(meson_root, ":h")
      local builddir = meson_dir .. "/builddir"
      if vim.fn.isdirectory(builddir) == 0 then
        builddir = meson_dir .. "/build"
      end
      vim.opt_local.makeprg = "ninja -C " .. vim.fn.fnameescape(builddir)
    elseif makefile then
      -- make -C so targets like :make test work from any subdir
      vim.opt_local.makeprg = "make -C " .. vim.fn.fnameescape(vim.fn.fnamemodify(makefile, ":h"))
    else
      local compiler = (ext == "cpp" or ext == "hpp") and "clang++" or "clang"
      vim.opt_local.makeprg = compiler .. " % -o %< -Wall -Wextra -g"
    end

    -- unity prints file:line:test:PASS for every test, keep only failures in quickfix
    -- string concat since opt:prepend splits the escaped commas in the default
    local unity_efm = "%-G%f:%l:%*[^:]:PASS,%E%f:%l:%o:FAIL: %m,%E%f:%l:%o:FAIL"
    if not vim.startswith(vim.bo.errorformat, unity_efm) then
      vim.bo.errorformat = unity_efm .. "," .. vim.go.errorformat
    end


    -- Build only
    vim.keymap.set("n", "<leader>mb", "<cmd>w<cr><cmd>make<cr>", {
      buffer = true,
      desc = "Build C/C++ file",
    })

    -- Build and run
    vim.keymap.set("n", "<leader>mr", function()
      vim.cmd("w")
      vim.cmd("make")
      local qf = vim.fn.getqflist()
      local has_errors = false
      for _, item in ipairs(qf) do
        if item.type == "E" or item.type == "e" then
          has_errors = true
          break
        end
      end
      if not has_errors then
        if meson_root then
          -- For meson projects, prompt user since executable name varies
          vim.ui.input({ prompt = "Executable to run: " }, function(exe)
            if exe and exe ~= "" then
              vim.cmd("!" .. vim.fn.fnameescape(exe))
            end
          end)
        elseif in_vm then
          -- elf binary only runs in the vm
          local exe = (makefile and "./" or "./build/") .. vim.fn.expand("%:t:r")
          vim.cmd("!limactl shell --workdir " .. vim.fn.shellescape(lima.to_guest(file_dir)) .. " " .. lima.instance .. " " .. exe)
        else
          vim.cmd("!./%<")
        end
      else
        vim.cmd("copen")
      end
    end, {
      buffer = true,
      desc = "Build and run C/C++ file",
    })
  end,
})

-- shared folder so mkdir on the host is visible to cc in the vm
vim.api.nvim_create_autocmd("QuickFixCmdPre", {
  group = group,
  pattern = "make",
  callback = function()
    local file = vim.fn.expand("%:p")
    if require("xishell.lima").owns(file) then
      vim.fn.mkdir(vim.fs.dirname(file) .. "/build", "p")
    end
  end,
})

-- Run `make qemu` / `make qemu-gdb` in a reusable terminal split, and kill it with one key.
-- Uses a plain :terminal instead of toggleterm: toggleterm schedules a startinsert whenever its
-- terminal is opened or entered, which raced with jumping back and left the code window in insert mode.

local buf, job -- terminal buffer and job of the current/last run

local function running() return job ~= nil and vim.fn.jobwait({ job }, 0)[1] == -1 end

local function qemu_win()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(w) == buf then return w end
  end
end

-- killing the job only stops make and orphans qemu, so send qemu's own quit (Ctrl-a x) and wait for it
local function stop_qemu()
  if running() then
    vim.fn.chansend(job, "\1x")
    if vim.fn.jobwait({ job }, 1000)[1] == -1 then vim.fn.jobstop(job) end
  end
end

-- show the qemu buffer in a bottom split without moving the cursor out of the current window
local function show()
  if qemu_win() or not (buf and vim.api.nvim_buf_is_valid(buf)) then return end
  local cur = vim.api.nvim_get_current_win()
  vim.cmd "botright 12split"
  vim.api.nvim_win_set_buf(0, buf)
  vim.api.nvim_set_current_win(cur)
end

local function run(target)
  vim.cmd "silent! wall" -- make rebuilds the kernel, so save first
  stop_qemu()
  local old = buf
  local cur = vim.api.nvim_get_current_win()
  local win = qemu_win()
  if win then
    vim.api.nvim_set_current_win(win)
  else
    vim.cmd "botright 12split"
  end
  buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(0, buf)
  job = vim.fn.termopen("make " .. target, { cwd = vim.fn.getcwd() })
  vim.keymap.set({ "n", "t" }, "<C-q>", stop_qemu, { buffer = buf, desc = "Kill QEMU" })
  vim.keymap.set("n", "q", stop_qemu, { buffer = buf, desc = "Kill QEMU" })
  if old and vim.api.nvim_buf_is_valid(old) then vim.api.nvim_buf_delete(old, { force = true }) end
  vim.api.nvim_set_current_win(cur)
end

local function toggle()
  local win = qemu_win()
  if win then
    vim.api.nvim_win_hide(win)
  elseif buf and vim.api.nvim_buf_is_valid(buf) then
    show()
  else
    run "qemu"
  end
end

---@type LazySpec
return {
  "AstroNvim/astrocore",
  opts = function(_, opts)
    opts.mappings = opts.mappings or {}
    local maps = opts.mappings
    maps.n = maps.n or {}
    maps.n["<Leader>m"] = { desc = "Make / QEMU" }
    maps.n["<Leader>mq"] = { function() run "qemu" end, desc = "make qemu (restart)" }
    maps.n["<Leader>mg"] = { function() run "qemu-gdb" end, desc = "make qemu-gdb" }
    maps.n["<Leader>mb"] = { function() run "" end, desc = "make (build only)" }
    maps.n["<Leader>mx"] = { stop_qemu, desc = "Kill QEMU" }
    maps.n["<Leader>mt"] = { toggle, desc = "Toggle QEMU window" }

    -- quitting nvim would otherwise leave make + qemu running in the background
    opts.autocmds = opts.autocmds or {}
    opts.autocmds.qemu_cleanup = {
      { event = "VimLeavePre", desc = "Quit QEMU when leaving Neovim", callback = stop_qemu },
    }
  end,
}

-- Send visual selection context to a coding agent
-- If kitty remote control is available, sends directly to an agent pane in the
-- same kitty tab. Otherwise, copies to the system clipboard.
--
-- Two modes:
--   <leader>cr  Send file reference (path:lines) so the agent reads the file itself
--   <leader>cc  Send full code content with file:line header
--
-- Both commands accept an agent name to target a specific agent, otherwise the
-- first supported agent found in the tab is used:
--   :AgentContext opencode absolute nofocus

local map = require('utilities').map

-- Patterns are matched against each argument of a window's foreground process
-- command lines
local agents = {
  claude = { name = 'Claude Code', patterns = { 'claude$', 'claude%-code$' } },
  opencode = { name = 'OpenCode', patterns = { 'opencode$' } },
}

local agent_keys = vim.tbl_keys(agents)
table.sort(agent_keys)

local function location_string(filepath, start_line, end_line)
  if start_line == end_line then
    return filepath .. ':' .. start_line
  end

  return filepath .. ':' .. start_line .. '-' .. end_line
end

local function window_runs_agent(win, agent)
  for _, proc in ipairs(win.foreground_processes or {}) do
    for _, arg in ipairs(proc.cmdline or {}) do
      for _, pattern in ipairs(agent.patterns) do
        if arg:match(pattern) then
          return true
        end
      end
    end
  end

  return false
end

local function find_agent_window_in_tab(candidates)
  local ok, result = pcall(vim.fn.system, 'kitty @ ls')

  if not ok or vim.v.shell_error ~= 0 then
    return nil
  end

  local decode_ok, data = pcall(vim.fn.json_decode, result)

  if not decode_ok or not data then
    return nil
  end

  local my_window_id = tonumber(vim.env.KITTY_WINDOW_ID)

  if not my_window_id then
    return nil
  end

  -- Find the tab containing this neovim instance, then look for an agent in the same tab
  for _, os_win in ipairs(data) do
    for _, tab in ipairs(os_win.tabs or {}) do
      local windows = tab.windows or {}
      local tab_has_me = vim.iter(windows):any(function(win)
        return win.id == my_window_id
      end)

      if tab_has_me then
        for _, key in ipairs(candidates) do
          for _, win in ipairs(windows) do
            if window_runs_agent(win, agents[key]) then
              return win.id, agents[key]
            end
          end
        end

        return nil
      end
    end
  end

  return nil
end

local function send_to_kitty_window(window_id, text)
  vim.fn.system(
    string.format('kitty @ send-text --match id:%d --stdin', window_id),
    text
  )
  return vim.v.shell_error == 0
end

local function focus_kitty_window(window_id)
  vim.fn.system(string.format('kitty @ focus-window --match id:%d', window_id))
end

local function send_or_copy(text, label, opts)
  local candidates = opts.agent and { opts.agent } or agent_keys

  local agent_window, agent = find_agent_window_in_tab(candidates)
  if agent_window and send_to_kitty_window(agent_window, text) then
    vim.notify(label .. ' sent to ' .. agent.name, vim.log.levels.INFO)
    if opts.focus then
      focus_kitty_window(agent_window)
    end
  else
    vim.fn.setreg('+', text)
    vim.notify(label .. ' copied to clipboard', vim.log.levels.INFO)
  end
end

local function resolve_filepath(mode)
  local absolute = vim.fn.expand('%:p')
  if mode == 'absolute' then
    return absolute
  end
  local git_root = vim.fn.systemlist('git -C ' ..
        vim.fn.shellescape(vim.fn.expand('%:p:h')) ..
        ' rev-parse --show-toplevel')
      [1]
  if vim.v.shell_error == 0 and git_root then
    return absolute:sub(#git_root + 2) -- strip root + trailing slash
  end
  return absolute
end

local function send_reference(opts)
  local filepath = resolve_filepath(opts.path)
  local start_line = vim.fn.line("'<")
  local end_line = vim.fn.line("'>")
  local location = location_string(filepath, start_line, end_line)

  send_or_copy(location, location, opts)
end

local function send_context(opts)
  local filepath = resolve_filepath(opts.path)
  local start_line = vim.fn.line("'<")
  local end_line = vim.fn.line("'>")
  local lines = vim.fn.getline(start_line, end_line)
  local location = location_string(filepath, start_line, end_line)
  local text = location .. '\n' .. table.concat(lines, '\n')

  send_or_copy(text, location, opts)
end

local options = vim.list_extend({ 'relative', 'absolute', 'nofocus' }, agent_keys)

local function complete(arg_lead)
  return vim.tbl_filter(function(option)
    return vim.startswith(option, arg_lead)
  end, options)
end

local function parse_args(args)
  local tokens = vim.split(args, '%s+', { trimempty = true })
  local opts = { path = 'relative', focus = true }
  for _, token in ipairs(tokens) do
    if token == 'absolute' then
      opts.path = 'absolute'
    elseif token == 'relative' then
      opts.path = 'relative'
    elseif token == 'nofocus' then
      opts.focus = false
    elseif agents[token] then
      opts.agent = token
    else
      vim.notify('Unknown argument: ' .. token, vim.log.levels.WARN)
    end
  end
  return opts
end

vim.api.nvim_create_user_command('AgentContext', function(cmd)
  send_context(parse_args(cmd.args))
end, { range = true, nargs = '*', complete = complete })

vim.api.nvim_create_user_command('AgentReference', function(cmd)
  send_reference(parse_args(cmd.args))
end, { range = true, nargs = '*', complete = complete })

map('v', '<leader>cc', ':AgentContext<CR>',
  { silent = true, desc = 'Send code context to agent pane' })
map('v', '<leader>cr', ':AgentReference<CR>',
  { silent = true, desc = 'Send file reference to agent pane' })

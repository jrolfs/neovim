-- First, set up the highlight groups
vim.api.nvim_set_hl(0, 'GitSignsAdd', { link = 'DiffAdd' })
vim.api.nvim_set_hl(0, 'GitSignsChange', { link = 'DiffChange' })
vim.api.nvim_set_hl(0, 'GitSignsDelete', { link = 'DiffDelete' })

vim.api.nvim_set_hl(0, 'GitSignsAddNr', { link = 'GitSignsAdd' })
vim.api.nvim_set_hl(0, 'GitSignsChangeNr', { link = 'GitSignsChange' })
vim.api.nvim_set_hl(0, 'GitSignsDeleteNr', { link = 'GitSignsDelete' })

vim.api.nvim_set_hl(0, 'GitSignsAddLn', { link = 'GitSignsAdd' })
vim.api.nvim_set_hl(0, 'GitSignsChangeLn', { link = 'GitSignsChange' })
vim.api.nvim_set_hl(0, 'GitSignsDeleteLn', { link = 'GitSignsDelete' })

-- gruvbox-material links the blame text to `Grey`, and `:colorscheme` clears
-- custom groups, so these are reapplied whenever the colorscheme loads.
vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('GitSignsBlameHighlights', { clear = true }),
  callback = function()
    local conceal = vim.api.nvim_get_hl(0, { name = 'Conceal', link = false })

    vim.api.nvim_set_hl(0, 'GitSignsCurrentLineBlame', { link = 'Conceal' })
    vim.api.nvim_set_hl(0, 'GitSignsCurrentLineBlameAuthor', vim.tbl_extend('force', conceal, { bold = true }))
    vim.api.nvim_set_hl(0, 'GitSignsCurrentLineBlameSummary', vim.tbl_extend('force', conceal, { italic = true }))
  end,
})

--- Render the current line's blame as `you, 4 months ago, “summary”`, with the
--  author in bold and the summary in italics.
local function blame_formatter(name, info)
  -- `gitsigns.util` is internal, but it's what `<author_time:%R>` uses, so the
  -- wording matches the rest of gitsigns. If it ever breaks, gitsigns reports
  -- the error once and falls back to its default formatter.
  local time = require('gitsigns.util').get_relative_time(info.author_time)

  return {
    { ' ' .. (info.author == name and 'you' or info.author), 'GitSignsCurrentLineBlameAuthor' },
    { ', ' .. time .. ', ', 'GitSignsCurrentLineBlame' },
    { '“' .. info.summary .. '”', 'GitSignsCurrentLineBlameSummary' },
  }
end

-- Then, update the gitsigns configuration
require('gitsigns').setup {
  signs = {
    add          = {text = '│'},
    change       = {text = '│'},
    delete       = {text = '_'},
    topdelete    = {text = '‾'},
    changedelete = {text = '~'},
  },
  signcolumn = true,  -- Toggle with `:Gitsigns toggle_signs`
  numhl      = false, -- Toggle with `:Gitsigns toggle_numhl`
  linehl     = false, -- Toggle with `:Gitsigns toggle_linehl`
  word_diff  = false, -- Toggle with `:Gitsigns toggle_word_diff`
  watch_gitdir = {
    interval = 1000,
    follow_files = true
  },
  attach_to_untracked = true,
  current_line_blame = false, -- Toggle with `:Gitsigns toggle_current_line_blame`
  current_line_blame_opts = {
    virt_text = true,
    virt_text_pos = 'eol', -- 'eol' | 'overlay' | 'right_align'
    delay = 1000,
    ignore_whitespace = false,
  },
  current_line_blame_formatter = blame_formatter,
  sign_priority = 6,
  update_debounce = 100,
  status_formatter = nil, -- Use default
  max_file_length = 40000, -- Disable if file is longer than this (in lines)
  preview_config = {
    -- Options passed to nvim_open_win
    border = 'single',
    style = 'minimal',
    relative = 'cursor',
    row = 0,
    col = 1
  },
  -- Remove the yadm configuration as it's not valid

  -- Mappings + Object
  on_attach = function(bufnr)
    local gs = package.loaded.gitsigns

    local function map(mode, l, r, opts)
      opts = opts or {}
      opts.buffer = bufnr
      vim.keymap.set(mode, l, r, opts)
    end

    -- Navigation
    map('n', ']c', function()
      if vim.wo.diff then return ']c' end
      vim.schedule(function() gs.next_hunk() end)
      return '<Ignore>'
    end, {expr=true})

    map('n', '[c', function()
      if vim.wo.diff then return '[c' end
      vim.schedule(function() gs.prev_hunk() end)
      return '<Ignore>'
    end, {expr=true})

    -- Actions
    map({'n','v'}, '<leader>hs', ':Gitsigns stage_hunk<CR>')
    map({'n','v'}, '<leader>hr', ':Gitsigns reset_hunk<CR>')
    map('n',       '<leader>hS', gs.stage_buffer)
    map('n',       '<leader>hu', gs.undo_stage_hunk)
    map('n',       '<leader>hR', gs.reset_buffer)
    map('n',       '<leader>hp', gs.preview_hunk)
    map('n',       '<leader>hb', function() gs.blame_line{full=true} end)
    map('n',       '<leader>tb', gs.toggle_current_line_blame)
    map('n',       '<leader>hd', gs.diffthis)
    map('n',       '<leader>hD', function() gs.diffthis('~') end)
    map('n',       '<leader>td', gs.toggle_deleted)

    -- Text object
    map({'o', 'x'}, 'ih', ':<C-U>Gitsigns select_hunk<CR>')
  end
}

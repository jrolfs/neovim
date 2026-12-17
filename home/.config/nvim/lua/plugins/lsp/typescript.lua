local config = require('plugins.lsp.nvim-lspconfig')

--- TypeScript + JavaScript language server setup
--
--  The latest **lazy-lsp** does support delegating to project local TypeScript
--  installations, but I still want more control. This works slightly differently and
--  ultimately still falls back to `nix-shell`. Essentially, for any languages I'm serious
--  about, I'll most likely configure them manually, reserving lazy-lsp for ad-hoc stuff.
--
--  Server preference, resolved per project root:
--    1. Project-local native compiler: `tsc` from TypeScript 7 or later,
--       otherwise the `tsgo` prerelease (@typescript/native-preview)
--    2. Project-local `typescript-language-server`
--    3. The native compiler, then `typescript-language-server`, on `$PATH`
--    4. Nix-provided `tsc` (nixpkgs `typescript`), via lazy-lsp's shell helper

local root_markers = { 'tsconfig.json', 'jsconfig.json', 'package.json', '.git' }

--- Advertise nvim-cmp's completion capabilities to the server.
local capabilities = vim.lsp.protocol.make_client_capabilities()
local cmp_ok, cmp_lsp = pcall(require, 'cmp_nvim_lsp')

if cmp_ok then
  capabilities = cmp_lsp.default_capabilities(capabilities)
end

--- The native Go compiler registers a watcher with a `bundled:///libs/**/*` glob
--  that Neovim's glob parser rejects, erroring on every attach. Opt out of dynamic
--  watched-file registration for it to silence that, which is harmless because the
--  bundled libs never change. `typescript-language-server` is unaffected.
local compiler_capabilities = vim.deepcopy(capabilities)

compiler_capabilities.workspace = compiler_capabilities.workspace or {}
compiler_capabilities.workspace.didChangeWatchedFiles = { dynamicRegistration = false }

--- `tsc --version` majors keyed by executable path, so each global compiler is
--  spawned at most once per session.
local version_cache = {}

--- Read the TypeScript major version behind a `tsc` executable.
--
--  @param tsc string Path to a `tsc` executable.
--  @return integer|nil Major version, or nil if it can't be determined.
local function typescript_major(tsc)
  -- pnpm writes `node_modules/.bin` entries as shell scripts instead of
  -- symlinks, so read the `typescript` package that sits beside `.bin` rather
  -- than resolving the link.
  local manifest_path = vim.fs.joinpath(vim.fs.dirname(vim.fs.dirname(tsc)),
    'typescript', 'package.json')
  local ok, major = pcall(function()
    local manifest = vim.json.decode(table.concat(vim.fn.readfile(manifest_path),
      '\n'))
    return tonumber(manifest.version:match('^(%d+)'))
  end)
  if ok then
    return major
  end

  -- Global installs (nix, Homebrew, npm -g) don't share a layout, so ask the
  -- compiler itself.
  if version_cache[tsc] == nil then
    local result = vim.system({ tsc, '--version' }, { text = true }):wait(5000)
    version_cache[tsc] = tonumber((result.stdout or ''):match('Version (%d+)')) or
    false
  end
  return version_cache[tsc] or nil
end

--- Choose the native compiler from candidate executables.
--
--  @param tsc string|nil Path to a `tsc` executable.
--  @param tsgo string|nil Path to a `tsgo` executable.
--  @return string|nil `tsc` if it's TypeScript 7 or later, otherwise `tsgo`.
local function pick_compiler(tsc, tsgo)
  -- TypeScript 6 and earlier ship the JavaScript `tsc`, which has no `--lsp`.
  if tsc and (typescript_major(tsc) or 0) >= 7 then
    return tsc
  end
  return tsgo
end

--- Find an executable in the nearest `node_modules/.bin` at or above `root`.
local function find_local(root, name)
  return vim.fs.find('node_modules/.bin/' .. name, { path = root, upward = true })
  [1]
end

local function find_global(name)
  local path = vim.fn.exepath(name)
  return path ~= '' and path or nil
end

local function compiler_server(executable)
  return {
    -- Named after the executable so the statusline shows whether a project is
    -- on `tsc` or still on the `tsgo` prerelease.
    name = vim.fs.basename(executable),
    cmd = { executable, '--lsp', '--stdio' },
    capabilities = compiler_capabilities,
  }
end

local function language_server(executable)
  return { name = 'ts_ls', cmd = { executable, '--stdio' }, capabilities =
  capabilities }
end

--- Resolve the language server to launch for a given project root.
--
--  @param root string Project root directory.
--  @return table|nil `{ name, cmd, capabilities }` for `vim.lsp.start`, or nil if none found.
local function resolve_server(root)
  local local_compiler = pick_compiler(find_local(root, 'tsc'),
    find_local(root, 'tsgo'))
  if local_compiler then
    return compiler_server(local_compiler)
  end

  local local_server = find_local(root, 'typescript-language-server')
  if local_server then
    return language_server(local_server)
  end

  local global_compiler = pick_compiler(find_global('tsc'), find_global('tsgo'))
  if global_compiler then
    return compiler_server(global_compiler)
  end

  local global_server = find_global('typescript-language-server')
  if global_server then
    return language_server(global_server)
  end

  -- Last resort: let nix provide `tsc`, reusing lazy-lsp's own `in_shell`
  -- helper so the wrapping matches this machine (it decides between `nix shell`
  -- and `nix-shell -p` based on whether the flake registry maps nixpkgs).
  -- nixpkgs replaced `typescript-go` with `typescript` 7, so this needs a
  -- nixpkgs where `typescript` is at least 7.
  if vim.fn.executable('nix') == 1 or vim.fn.executable('nix-shell') == 1 then
    local ok, helpers = pcall(require, 'lazy-lsp.helpers')
    if ok then
      local server = compiler_server('tsc')
      server.cmd = helpers.in_shell({ 'typescript' }, server.cmd)
      return server
    end
  end

  return nil
end

vim.api.nvim_create_autocmd('FileType', {
  pattern = { 'javascript', 'javascriptreact', 'typescript', 'typescriptreact' },
  callback = function(args)
    local fname = vim.api.nvim_buf_get_name(args.buf)
    if fname == '' then
      return
    end

    local root = vim.fs.root(args.buf, root_markers) or vim.fs.dirname(fname)
    if not root then
      return
    end

    local server = resolve_server(root)
    if not server then
      return
    end

    vim.lsp.start({
      name = server.name,
      cmd = server.cmd,
      root_dir = root,
      capabilities = server.capabilities,
      on_attach = config.on_attach,
    })
  end,
})

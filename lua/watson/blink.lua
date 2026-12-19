-- blink.cmp source: complete paths inside datadir("...") / plotsdir("...") etc.
-- Supports multi-arg form: datadir("sims", "run1", "<cursor>")
local M = {}

local DIR_FUNCS = { datadir = "data", plotsdir = "plots", scriptsdir = "scripts", srcdir = "src", papersdir = "papers" }

-- DrWatson's projectdir = folder holding Project.toml (not git root)
local function projectdir(bufnr)
  return vim.fs.root(bufnr or 0, "Project.toml")
end

--- Parse text before cursor. Returns func name, list of completed string args, current partial arg.
function M.parse(before)
  -- last `xxxdir(` opening on this line
  local start, fname
  for s, name in before:gmatch("()(%w+dir)%(") do
    if DIR_FUNCS[name] then start, fname = s, name end
  end
  if not start then return nil end
  local args_str = before:sub(start + #fname + 1)
  if args_str:find("%)") then return nil end -- call already closed

  -- must currently be inside an open string: odd number of quotes
  local _, nquotes = args_str:gsub('"', "")
  if nquotes % 2 == 0 then return nil end

  local parts = {}
  for lit in args_str:gmatch('"([^"]*)"') do table.insert(parts, lit) end
  local partial = args_str:match('"([^"]*)$')
  return fname, parts, partial
end

function M.new(opts)
  return setmetatable({ opts = opts or {} }, { __index = M })
end

function M:enabled()
  return vim.bo.filetype == "julia"
end

function M:get_trigger_characters()
  return { '"', "/" }
end

function M:get_completions(ctx, callback)
  local col = ctx.cursor[2] -- 0-based byte col
  local before = ctx.line:sub(1, col)
  local fname, parts, partial = M.parse(before)
  local root = fname and projectdir(ctx.bufnr)
  if not root then
    callback({ items = {}, is_incomplete_forward = false, is_incomplete_backward = false })
    return
  end

  -- partial "exp_raw/sub/fi" -> dir part "exp_raw/sub", typed "fi"
  local dir_part = partial:match("^(.*)/") or ""
  local typed = partial:sub(#dir_part + (dir_part ~= "" and 2 or 1))

  local segs = { root, DIR_FUNCS[fname] }
  vim.list_extend(segs, parts)
  if dir_part ~= "" then table.insert(segs, dir_part) end
  local dir = table.concat(segs, "/")

  local kinds = require("blink.cmp.types").CompletionItemKind
  local items = {}
  local row = ctx.cursor[1] - 1
  for name, type in vim.fs.dir(dir) do
    local is_dir = type == "directory"
    table.insert(items, {
      label = is_dir and (name .. "/") or name,
      kind = is_dir and kinds.Folder or kinds.File,
      filterText = name,
      textEdit = {
        newText = is_dir and (name .. "/") or name,
        range = {
          start = { line = row, character = col - #typed },
          ["end"] = { line = row, character = col },
        },
      },
    })
  end
  callback({ items = items, is_incomplete_forward = false, is_incomplete_backward = false })
end

return M

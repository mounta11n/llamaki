-- Flags a call to a `llamaki` (or `maki`) function that returns `(nil, err)` on failure when the
-- call is a statement of its own, so nothing ever sees the error.
local query = require("@std/syntax/query")
local utils = require("@std/syntax/utils")

local fallible = require("@self/fallible")

local name = "dropped_maki_error"

-- Both namespaces: `maki` is what every plugin wrote before the rename, and the same table still
-- answers to it, so a dropped error there is exactly as lost.
local ROOTS = { llamaki = true, maki = true }

local function api_path(expr): string?
  local parts = {}
  while expr.tag == "indexname" do
    table.insert(parts, 1, expr.index.text)
    expr = expr.expression
  end
  if expr.tag ~= "global" or not ROOTS[expr.name.text] then
    return nil
  end
  table.insert(parts, 1, expr.name.text)
  return table.concat(parts, ".")
end

local function lint(cst, sourcepath)
  return query.findAllFromRoot(cst, utils.isStatExpr):mapToArray(function(stat)
    local call = utils.isExprCall(stat.expression)
    local path = call and api_path(call.func)
    if not path or not fallible[path] then
      return nil
    end
    return {
      lintname = name,
      location = stat.location,
      message = `{path} returns (nil, err) on failure. Check the error, or assign the call to _ to drop it on purpose.`,
      severity = "warning",
      sourcepath = sourcepath,
    }
  end)
end

return table.freeze({ name = name, lint = lint })

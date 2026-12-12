return {
  luau = {
    languagemode = "nonstrict",
    -- `luau-analyze` reports `#` on untyped strings as `TableOperations`, and `ImplicitReturn` is style.
    lint = { TableOperations = false, ImplicitReturn = false },
  },
  lute = {
    -- `llamaki` is the primary global; `maki` is the same table under the name every older plugin
    -- uses, so both definitions are generated and either spelling type-checks.
    check = { definitions = { llamaki = "./llamaki.d.luau", maki = "./maki.d.luau" } },
    lint = {
      rulepaths = { "./lint" },
      ruleconfigs = {
        -- Test setup calls fail the test anyway, at the assertion that needed them.
        dropped_maki_error = { ignores = { "**/tests/**", "lib/llamaki/test_helpers.lua" } },
      },
    },
  },
}

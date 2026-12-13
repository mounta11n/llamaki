Llamaki is an AI coding agent (like Claude Code and opencode), a standalone fork of [maki](https://github.com/tontinton/maki), built bottom up to optimize costs and number of tokens used, while not sacrificing performance too much.

## This is a fork, not a contribution branch

This repo is Yazan's own fork of [tontinton/maki](https://github.com/tontinton/maki), and it is an opinionated, standalone version by now. Treat it that way:

- **No upstream PRs.** The `custom` branch has drifted far enough that a PR would not apply. Do not write code for upstream review, do not worry about matching upstream's PR scope rules, and do not try to keep diffs minimal for someone else's review.
- **Breaking UI changes are fine.** Look, wording, colors and layout are deliberate choices here, not something to soften into a config option unless it actually needs one.
- **`origin` is your own fork, `upstream` is tontinton.** `custom` is the GitHub default branch. `origin/main` is a plain mirror of upstream and stays untouched: never commit work there, it would only collide with the next fetch. All work goes on `custom`, and a build of it is usually far from upstream's `main`.
- **Rebasing onto upstream is a merge job, not a rebase job.** Expect conflicts in `llamaki-ui/src/components/status_bar.rs` first (it is a rewrite), then `tool_display.rs`, `theme.rs`, `llamaki-config/src/lib.rs` and the generated docs. Do not resolve a conflict by taking upstream's side wholesale, that silently deletes fork behavior.
- Upstream's `CONTRIBUTING.md` still describes upstream's rules. It is not this fork's contract. The rules in this file are.

## Releases and upstream sync

Read `UPSTREAM.md` before touching versioning, self-update or upstream remotes. Short version:

- Own version line, started at `0.1.0`; upstream's 0.7.x means nothing here. Fork point and sync state live in `UPSTREAM.md`.
- Self-update and the startup version check talk to **mounta11n/llamaki** releases only, and the installer comes from this repo (`custom` branch), never from maki.sh. The binary is `llamaki`, and so are the crates.
- Upstream is tracked selectively: cherry-pick provider/security/agent fixes with `-x`, skip UI changes, record the last reviewed SHA in `UPSTREAM.md`.
- Release = bump `workspace.package.version`, refresh `Cargo.lock`, tag `vX.Y.Z` on `custom`, push. The workflow rejects tags that mismatch the Cargo version. Normal releases use plain numeric tags; the update check follows SemVer precedence for prereleases and ignores build metadata, with no automatic prerelease channel.

## Identity invariants after the rename

- **Paths** (`llamaki-storage/src/paths.rs`): per base dir an existing `llamaki` dir wins, an existing `maki` dir keeps being used, otherwise `llamaki`. Nothing moves automatically. `state/` and `logs/` always share one name (`state_logs`), so sessions and logs never split across names.
- **Project dir**: `.llamaki/` first, `.maki/` still read. `permissions.toml` is merged from both, and the merge may only ever restrict more: a legacy `deny = true` survives any `.llamaki` overlay, and an overlay cannot retract a legacy deny (`merge_scope_set`). Writes go to `.llamaki/`. The builtin cwd write allow excludes both project dirs and the active global config; explicit allow rules still work, and saved allow answers there stay file-exact (`writes_llamaki_config`).
- **Lua**: `llamaki` is the primary global and `maki` is the same table (`llamaki == maki`, `build_env` in `llamaki-lua/src/runtime.rs`). Keep the alias. The primary names are `require("llamaki.*")`, `min_llamaki_version`, the `llamaki-plugin-dev` skill and the generated `plugins/llamaki.d.luau` + `#llamaki-…` docs anchors; every old spelling still works as an alias, see "Lua names" below.
- **Env**: read `LLAMAKI_*` first, `MAKI_*` as fallback; variables we set for child processes go out under both names. `LLAMAKI_DISABLE_UPDATE` or `MAKI_DISABLE_UPDATE` at build time disables self-update.
- **Left at maki on purpose**: provider identifiers (`originator=maki`, xAI client id, Copilot `editor-version`, OpenRouter/Requesty referer) because external auth systems see them, OTel metric/event names (`maki.*`; only `service.name`/scope changed), and `MakiId` (serde is name-free, no `LOG_FORMAT_VERSION` bump).


## Code guidelines

- No trivial comments
- Minimal bloat (KISS, DRY, SRP)
- No unnecessary state (variables, fields, arguments)
- Each line of code should justify its existence
- Follow Rust idioms and best practices
- Latest Rust features can be used
- Descriptive variable and function names
- No wildcard imports
- Import types at top of file and use short names everywhere (e.g. `use std::sync::Arc;` then `Arc<T>`, never `std::sync::Arc<T>` inline)
- Keep consts at top of file, right after imports
- Explicit error handling with `Result<T, E>` over panics
- Use `color_eyre` when the specific error is not as important
- Use custom error types using `thiserror` for domain-specific errors
- Place unit tests in the same file using `#[cfg(test)]` modules
- Add dependencies to global `Cargo.toml`, and then set workspace=true in specific package
- Try solving with existing dependencies before adding new ones
- Prefer well-maintained crates from crates.io
- Be mindful of allocations in hot paths
- Prefer structured logging (wide logs with a bunch of useful fields)
- Provide helpful error messages
- Use #[test_case] when writing tests, and use snake_case for naming the tests
- No need for bullshit tests (e.g. tautology)
- Make sure tests are not flaky (no weird sleeps)
- No inline magic numbers or strings
- In tests const error/status messages and assert against the shared constant
- Add #[derive(Copy)] only on structs with 1 primitive field
- NO TRIVIAL COMMENTS

## Testing

Cheapest first, and scope to the crate you touched while iterating:

- `just check` (or `cargo check -p <crate> --all-targets`)
- `just lint` - `cargo clippy --all --all-targets -- -D warnings`
- `just test` - `cargo nextest run --workspace`

Read `justfile` for more.

**Use `cargo nextest`, not `cargo test`.** The theme is one process-wide `LazyLock`, so plain `cargo test` leaks theme state between tests and fails on things nextest passes. nextest's process-per-test is the only way these tests are trustworthy.

The toolchain is pinned to `1.99.0` in `rust-toolchain.toml` (fork-only file). If the machine's default toolchain is older, `cargo check` fails on `edition = "2024"` features: use `cargo +1.99.0 …` or let rustup's override pick it up by running from the repo root.

Known unrelated failure on macOS: `plugin_host::bash_cd_hint_steps_aside…::plain_hint_still_applies` compares `/var/…` against `/private/var/…` (tempdir symlink). Not our bug.

Dev builds skip debug info for deps and vendored C (our crates keep it); to debug into a dep set `[profile.dev.package.<name>] debug = true`.

## Nix

`nix develop` (dev shell), `nix build`, `nix fmt` (nixfmt), `nix flake check` (includes git-dep-hashes drift).

## Build setup (fork-only)

- `.cargo/config.toml` sets `[build] incremental = false` on purpose: sccache only caches our crates without incremental artifacts. The swap costs some edit-cycle speed and the ~9 GB incremental dir. Do not turn it back on to "fix" a slow build, look at `just clean-stale` / `just clean-size` instead (`cargo sweep`, keeping `target/` under 10 GB).
- `just clean-stale` drops artifacts unused for 14 days, `just clean-size` shrinks `target/` below 10 GB. sccache makes the rebuild cheap.

## Architecture

Rust workspace, key crates in root dir:

- llamaki-ui: Uses ratatui for an interactive UI (elm like architecture)
- llamaki-providers: Integration with LLM providers via APIs (e.g. Anthropic, Z.AI, xAI)
- llamaki-agent: An async agent loop that runs on tokio
- llamaki-interpreter: code_execution tool implementation using pydantic/monty (a minimal python sandbox)
- llamaki-storage: Persistent state across runs (e.g. sessions, auth)
- llamaki-config: User config
- llamaki-lua: Lua plugin system (API mirrored from neovim for plugin compatibility), built-in plugins in ./plugins dir, shared modules in `plugins/lib/llamaki`
- llamaki-acp: ACP ndjson stdio server

Built-in lua plugins in ./plugins: index (return a compact skeleton of a source file using tree-sitter), bash, glob, question, skill, memory, webfetch, websearch, todo_write, read, write, edit, task, code_execution (python sandbox), batch.

Invariant: requests are append-only. Never rebuild `system`/`tools` or edit earlier messages mid-session: it voids the prompt cache everywhere and invalidates (or 400s) Anthropic thinking blocks bound to the prefix. Use a context update (`context_update` in `llamaki-agent/src/agent/frame.rs`) or an announced new frame. Contract tests: `assert_append_only` in `llamaki-agent/src/agent/run.rs`.

Invariant: the serde of `Message`, `ContentBlock`, `FactsUpdate` and `PromptFacts` is public API (session files, `maki session export`, Lua). Fields are only added, with defaults. Variants are only added. Content an older build must not lose goes in a new `ContentBlock` variant, never a field. Only `ContentBlock` keeps a variant it does not know, so a new variant of any other enum in them (`Role`, `MessageKind`, `PlanChange`) needs a `LOG_FORMAT_VERSION` bump, or an older build drops the whole message.

Invariant: no `Drop` in llamaki-lua touches the Lua VM. Anything Lua owns can be dropped inside a Luau GC sweep, where any `Lua` call aborts the process: a `UserData` field, a closure capture, or a local held across an `.await` in a Lua-callable async fn. Such a type holds no `Lua` (move the `Drop` onto a field, like `ScopeEnd`), takes no lock that is ever held across a Lua call, and leaves VM work for a safe point (like `JobReaper`). Dropping a `RegistryKey` is fine, because `collect_turn_garbage` frees its value at turn end. Run Lua callbacks with `Function::call_async` (clippy bans `Thread::into_async`), so a dropped call ends at once instead of waiting for the GC. Each such type gets a case in `dropped_by_collector_releases_its_hold` (`llamaki-lua/src/runtime.rs`).

### Lua names (`llamaki-lua`)

Step 3 of the rename. `llamaki` is the spelling to write; `maki` is a working alias, not a leftover to delete. Each alias is deliberate:

- **Global**: one table under both names (`build_env`). Never build a second.
- **`require`**: `require("llamaki.x")` and `require("maki.x")` are one module in one cache slot. `plugins/lib/llamaki/` is the only physical copy of the shared modules, `plugins/lib/maki/` does not exist; `canonical_bundled_module` / `lib_module_path` in `runtime.rs` do the mapping. Only the bundled namespace maps: a user module or a package that really is `llamaki.x` keeps loading as itself.
- **Bundled plugin `require`**: a bundled plugin requires its own files too (`require("thinking_window")` in `plugins/thinking`). That root is the plugin's embedded dir, taken from `plugin_tree` / `plugins/lib/llamaki` statically, never built at runtime from a name.
- **Manifest**: `min_llamaki_version` is read first, `min_maki_version` only when it is absent, and the primary field wins when both are set. Both refuse the plugin with their own field name in the message (`MakiVersionTooOld { field }`).
- **Skill**: builtin `llamaki-plugin-dev`, with `maki-plugin-dev` as an alias on the same skill (`skills[name] = skill` for both keys). The tool listing shows one line; the extra name rides in `(also: …)`.
- **Docgen**: `plugins/llamaki.d.luau` (`declare llamaki`) and `plugins/maki.d.luau` (`declare maki`) are both generated from the one `api_docs()`, which stays stored under the `maki.` names; `ModuleDoc::renamed` / `primary_id` in `docs_render.rs` render the primary spelling and its `#llamaki-…` ids. Both files are registered in `plugins/.config.luau`, so type checking accepts either. `gen-docs-check` fails on a link to an anchor the Lua API page does not carry.
- **Lint**: `dropped_maki_error` keeps its id (user configs name it) and matches both roots (`ROOTS` in `plugins/lint/dropped_maki_error/init.luau`); `fallible.luau` carries the paths under both. The permission scanner in `loader.rs` resolves a required module by either namespace.
- **Still maki on purpose**: the `maki.*` OTel names and provider identifiers above. The README banner and standalone website use llamaki branding. The website uses `https://llamaki.1o.si/` and identifies llamaki as a standalone fork. DNS is verified and HTTPS is enforced. GitHub Pages deploys on site-affecting pushes to `custom` and by manual dispatch; `main` remains the untouched upstream mirror.

## Fork differences (vs upstream `main`)

Everything below exists only here. When touching one of these, keep the surrounding fork behavior intact instead of reverting toward upstream.

### Status bar (`llamaki-ui/src/components/status_bar.rs`)

This file is effectively a rewrite; upstream's version is no longer recognizable.

- One flowing line: `[tab]` (only with more than one chat), spinners, `[mode]`, thinking meter, model, context, cache, cost, badges, plugin segments, then **one flexible gap**, then the notice cluster and the folder cluster.
- Movement drives the gap, not a spacer: `[tab]` and the working spinner take no leading space, `[mode]` keeps one. Inserting the spinner must not shift the whole bar sideways, so keep the space inside the span it belongs to.
- Notices (`auto-scroll paused`, retry banner, flash) sit at the right edge, not in the left flow, so they cannot shove the cost off the bar. Error messages stay in the left flow while `[YOLO]` and the folder still render.
- `[YOLO]` is glued to the folder on the right (`the_yolo_badge_sits_on_the_folder`, `an_error_does_not_hide_yolo`). The badge is uppercase and uses `status_yolo`, which defaults to `error` dimmed 15% toward the background (`YOLO_DIM_FACTOR`) so it stays quiet all session.
- The folder cluster is notices, then `[YOLO]`, then `cwd`, with the single gap landing before all of it. A `[YOLO]` that drifts to the left edge or a folder on the left is a regression.
- Mode labels are lowercase: `[build]`, `[plan]`, `[bash]`.
- Thinking is a four-bar meter (`THINKING_BARS` = `▁▂▃▄`), not a text label: `Off` = none lit, `Adaptive` = 2, `Minimal`/`Low` = 1, `Medium` = 2, `High` = 3, `XHigh`/`Max`/`Budget` = 4. Empty bars use `status_dim`, so a meter reads as empty rather than missing. Upstream's `ThinkingConfig::status_label()` is still there and still used elsewhere, it just is not what the bar shows.
- Context is `used/window` in compact form (`223k/1m`, truncating, never rounding up). Cache is `↻ 87.3%` = `cache_read / total_input` (`UsageStats::cache_hit`, computed in `app/view.rs`).
- Cost: chat cost, then `Σ$total` only when there is more than one chat (subagent tab or a call moved with Ctrl+B).
- cwd is the **folder name only** plus `:branch`, not the collapsed full path (`cwd_branch_label`). `collapse_home` is still the fallback when there is no file name.
- Width budget: notices count into the reserved width, and model and cwd split what is left (half each when both show). A long model name or path truncates from the tail (`..` prefix) and never pushes the notices or the folder off-screen.

### Config switches (`llamaki-config/src/lib.rs`)

- `ui.tool` (`ToolRow`: `command`, `usage`, `timestamp`, `annotation`) and `ui.status` (`StatusLine`: `mode`, `model`, `thinking`, `context`, `cache`, `cost`, `cwd`) are `#[config(skip)]` tables generated by the `bool_toggles!` macro. All default to `true`.
- One list per struct drives the file struct (`Option<bool>` fields), the resolved struct, `DEFAULT` and `FIELD_DEFAULTS`. To add a switch: add it to the macro invocation and give it a description in `write_tool_row_section` / `write_status_section` in `llamaki-docgen/src/gen_config.rs`. The docgen iterates `FIELD_DEFAULTS`, so a field with no description renders an empty cell, and a missing entry in `FIELD_DEFAULTS` means the docs silently skip a working key.
- `[YOLO]` deliberately has no switch: an approval-free session must never look like a prompting one.
- These are UI-only. `llamaki-lua`'s `ToolContext.config` is an `AgentConfig`, so `ui.tool`/`ui.status` are not visible to plugins via `maki.config()`. If a plugin needs them, that is new plumbing, not a free read.

### Tool rows (`llamaki-ui/src/components/tool_display.rs`)

- `RenderCtx` carries `tool_row: ToolRow`. `command=false` drops the echoed command/code *and* the `──────` rule below it (`without_head`), so a row keeps its title and output only.
- Dropping the head means a live-buffer snapshot no longer starts at buffer line 0, so `ToolLines::snapshot_head` records how many lines went away and click rows map back to the right buffer line. Anything that adds a click row off `snapshot_base` must add `snapshot_head`.
- A write cap of `0` is the shared "no body until a click" convention, and it is the only cap that hides an edit diff: a partial diff would lie. A hidden diff still sets `truncation.output`, so the row stays clickable to unfold the whole change (`loaded_edit_diff_follows_the_zero_budget`, `edit_restore_hides_the_diff_at_a_zero_write_cap`).
- `usage` and `timestamp` gate `append_right_info`; `annotation` gates the count behind a title.

### Thinking blocks (`llamaki-ui/src/components/thinking.rs`)

- The collapsed header says `▸ (12 lines)` and nothing more. Fork policy: no "click to expand" hint in thinking blocks. `collapsed_view` lost its `expandable` argument and `CLICKABLE` is gone. `EXPAND_HINT` still exists in `markdown.rs` and is still asserted *absent* in thinking tests (`messages/tests.rs`, `btw_modal.rs`), so do not reintroduce it there. Tool output truncation (`markdown.rs:137`) still appends it, and those tests assert it *present*: leave that path alone.
- Singular/plural is correct: `(1 line)` vs `(2 lines)`. Tests and the btw modal assert on the string, so a change there means updating `HIDDEN_COUNT` in `btw_modal.rs` too.
- The btw modal passes `CLICK_EXPANDED = false`: clicks never reach it, so all its thinking draws collapsed.

### Theme (`llamaki-ui/src/theme.rs`)

- Bundled fork theme `calm` (`themes/calm.toml`): muted purple flow, single-tone tool calls. `~/.config/maki/themes/calm.toml` may differ slightly (a user override wins for a bundled name).
- Fork-only style keys, all optional with fallbacks to what they replaced: `assistant_bg` (full-width background behind assistant segments, including live streaming via `Segment::assistant`), `status_model`, `status_thinking`, `status_context`, `status_cache`, `status_cost`, `status_cwd`, `status_badge`, `status_yolo`, plus `status_mode` and `status_spinner` which stay `Option<Style>` because unset must keep the mode's palette color and the shared `spinner` style.
- **Deadlock gotcha:** `Theme::from_toml` must not call `theme::current()` or `dim_style` (which reads it) while the `THEME` `LazyLock` is initializing. Use `dim_toward(style, color("background"), factor)` inside the loader. `dim_style` is now a thin wrapper over `dim_toward`.
- `ui.theme` is read once at startup, before warmup. `/reload` does not switch themes; use `/theme` or restart.
- A partial theme file loses **every** unset color (there is no `inherits` despite the reserved key). Copy a full theme and edit it.

### Docs

`llamaki-docgen/src/gen_config.rs` writes the fork's config text: the theme-key paragraph, `### ui.tool` and `### ui.status` tables (rendered from `FIELD_DEFAULTS`), and the `calm` theme in the theme list. `site/docs/content/configuration/_index.md` and `permissions/_index.md` are generated/updated to match. `just gen-docs-check` fails if you skip regeneration after a config change.

## Docs

Homepage: ./site/. User docs: ./site/docs/.

Generated by `llamaki-docgen` (`just gen-docs` / `just gen-docs-check`): tools, providers, configuration, lua-api, plugins, keybindings, commands, folder-trust.

Hand-written: quick-start, permissions, skills, mcp, cli, headless, acp, token-economy, context, and the docs index.

Style, tone, and structure rules: `site/docs/AGENTS.md`. Read it before writing any docs.

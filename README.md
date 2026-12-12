<img src="./banner.png">

Llamaki is an AI coding agent optimized for minimal use of context tokens, while providing a great user experience.

It is a standalone, opinionated fork of [maki](https://github.com/tontinton/maki) by Tony Solomonik. The agent itself, the token tricks and the benchmarks below come from upstream maki. This fork carries its own name, its own version line (starting at 0.1.0) and its own release channel, and it changes the UI and the default theme. Upstream work is cherry-picked selectively, and nothing here goes back upstream as a PR.

maki exists because its author got frustrated with existing coding agents and hitting hourly/weekly token limits. Llamaki keeps that core: a single Rust binary with a TUI, a bunch of tricks to keep junk out of the context window, and a Neovim style Lua plugin system.

```sh
curl -fsSL https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.sh | sh
```

Other platforms and ways to install are [below](#installation). [Docs](./site/docs/content/_index.md) · [Release and upstream notes](./UPSTREAM.md)

## Benchmarks

<img src="./site/bench.svg" alt="Maki 0.5.5 at 70% pass rate and $2.06 per pass, against the FrontierHarness Eval baselines">

[FrontierHarness Eval](https://frontierharness.org/) benchmark of upstream maki 0.5.5, run by the maki author, [click here to download report.zip](https://github.com/tontinton/maki/releases/download/v0.5.5/frontierharness-report-2026-09-21.zip). Llamaki did not run its own benchmark, and upstream's version numbers do not match this repo's.

## Features

### Context efficiency

The whole conversation is re-sent to the model on every turn, so anything that lands in context is paid for again and again until the session ends. Most of Llamaki is about keeping stuff out of there. The long version is in [Token Economy](./site/docs/content/token-economy/_index.md).

* `index` tool - uses [tree-sitter](https://tree-sitter.github.io/tree-sitter) to parse supported programming languages to produce a high level skeleton of a file, with exact start-end lines of each item (e.g. a function's implementation is in lines 150-165). Encouraged to be used before reads. For maki's author it added 59 tok/turn and saved 224 tok/turn on read calls, saving 165 tok/turn.
* `code_execution` tool - uses [monty](https://github.com/pydantic/monty) to run an interpreter that has all other tools available as async functions. The agent uses it to filter / summarize / transform / pipe data to other tools as input, without it ever reaching and polluting the context window. MCP tools are callable from it too, and `open()` reads files through the agent. Sandbox limited by time & memory.
* `task` tool - when delegating work to subagents, the AI chooses whether to run weak / medium / strong model of used provider. Think haiku / sonnet / opus. The subagent burns its own context on greps and dead ends, only the summary comes back to yours.
* MCP tools are deferred behind a single `tool_search` tool. Datadog's MCP server alone has over 100 tools, and you don't want all of those definitions in every request when the model uses maybe two.
* Background tasks - press Ctrl-B on a slow build, test run or subagent, and the model gets a short receipt and keeps working. The result arrives as a message when it's done, so no turns are wasted on polling. The model can also start things in the background on its own.
* Interrupting isn't a waste. Press Escape on a long running tool and whatever it printed so far still goes to the model, marked as partial, so the next turn doesn't run it all again.
* Long bash output keeps both the start and the end, since the errors and the test summary are usually at the end.
* System prompt, tool descriptions, and tool examples are all concise, kept tight on purpose.
* Uses [rtk](https://github.com/rtk-ai/rtk) if you have it installed, disable with `llamaki.setup({ agent = { rtk = false } })` in your `init.lua`. Saves ~50% of bash output tokens. Bash is just 12% of total token usage, so 6% is nice, but saving on reads (65% of total) by using `index` gave more benefit.

### User experience

* SUPER fast startup, 60 FPS, and light on memory. Not running any JavaScript, using [ratatui](https://ratatui.rs) for TUI. Even the splash screen animation uses SIMD.
* Philosophy of not hiding anything - while other coding agents hide information as models improve (e.g. not showing number of lines read), Llamaki leaves you in control. Tokens, cost and model are always in the status bar, and `/usage` breaks it down per model.
* Calm by default. One flowing status line, lowercase `[build]` / `[plan]` / `[bash]` modes, tool rows that keep the title and drop the echoed command if you want them shorter, and a bundled `calm` theme. The status bar, tool rows and thinking blocks here are rewritten and differ from upstream maki.
* UI fits everything well on a small screen laptop.
* Full visibility of subagents - each subagent gets their own "chat window" you can easily navigate between using `/tasks` (Ctrl-X). You can type into a running subagent's window to queue a message for it, or stop it with Ctrl-S.
* Rewind on Escape-Escape (no code rewind yet, only chat history). Ctrl-F in the rewind picker forks the session at that prompt instead, and `/fork` copies the whole session.
* Resume sessions with `-c` / `-r <id>`, or browse them with Ctrl-P. `llamaki session export` / `import` moves one to another machine.
* A `memory` tool to keep long term context, just tell the agent to remember something (sometimes it uses it automatically). Managed via `/memory` (view / edit / delete memories).
* Plan mode. Ctrl-T shows the plan, Ctrl-O opens it in your editor.
* `/btw` to run a command with the chat history without interfering with the current session.
* Run bash commands using `!`, or `!!` if you want the agent to not know about it.
* Fuzzy search with Ctrl-F.
* Attach images in prompts, rendered inline in terminals that support it.
* 33 themes, plus a `system` one that uses your terminal's own colors. Give it a light and a dark theme and it picks by your terminal's background.
* Notifications when a turn ends or the agent needs your answer (OSC 9, terminal bell, or a desktop notification).
* Skills & MCPs (stdio or HTTP, with OAuth).
* `/cd` to change dir.
* `llamaki update` to get the latest release from [this repo](https://github.com/mounta11n/llamaki/releases), `llamaki rollback` if it broke something. Self-update only ever reads releases of `mounta11n/llamaki`, never upstream.
* The original `maki` name remains in compatibility aliases and some external provider and telemetry identifiers.

### Safety

* Sensible permission system - when the agent runs `git diff && rm -rf /`, what do you think will happen in your current coding agent? It will treat it as `git *`. Llamaki uses tree-sitter to parse the bash command and figure out the permissions requested are `git *` and `rm *`. Disable using `--yolo`.
* Folder trust - a repo you just cloned can ship a `.llamaki/` dir (`.maki/` is still read) with an `init.lua`, MCP servers and a `.env`. None of it loads until you trust the folder. Its permission `deny` rules apply anyway, so a repo can only make the agent more restricted. See [Folder Trust](./site/docs/content/folder-trust/_index.md).
* SSRF protection on `webfetch` calls.

### Lua plugins

* Extend with neovim like Lua plugins - [Builtin plugins](./plugins), [community plugins](https://llamaki.1o.si/plugins/), [upstream plugin showcase](https://github.com/tontinton/maki/discussions/452), [Lua API reference](./site/docs/content/lua-api/_index.md).
* Every builtin tool (`read`, `bash`, `edit`, even `batch`) is itself a Lua plugin, so anything the agent does out of the box your plugin can do too. Tools, slash commands, keymaps, UI, providers.
* The API table answers to both `llamaki` and `maki`, so existing configs and plugins run unchanged. `require("maki.*")` modules keep their path.
* Install packages from git with `llamaki.pack.add`. They get locked to a commit in `pack-lock.json`, so you can commit it with your dotfiles. See [Lua Packages](./site/docs/content/packages/_index.md).
* [Hooks](./site/docs/content/hooks/_index.md) to rewrite a tool call before it runs, or filter its output before the model sees it (e.g. redacting secrets).

### Outside the TUI

* Use `--print --output-format stream-json` to run UI-less. Output is compatible with Claude Code, so you can easily replace your existing solutions. Same goes for `--input-format stream-json`, which speaks the Claude Code SDK protocol. See [Headless Mode](./site/docs/content/headless/_index.md).
* ACP, for editors like Zed. See [below](#acp).
* Opt-in [OpenTelemetry](./site/docs/content/telemetry/_index.md) export, same format as Claude Code's.

## Fork differences

If you come from upstream maki, these are the parts this fork owns:

* Status bar, tool rows, thinking blocks and the theme are carried rewrites, see [AGENTS.md](./AGENTS.md) for the details. `ui.tool` and `ui.status` config switches let you turn individual parts off.
* `~/.config/llamaki`, `~/.local/state/llamaki` and the project dir `.llamaki/` are the new locations. An existing `maki` directory keeps being read and written, so no session, auth key or log is lost. Nothing moves automatically.
* `MAKI_*` environment variables still work as a fallback under their `LLAMAKI_*` names.
* Releases are tagged from `custom` on `mounta11n/llamaki` with this repo's own version numbers.

## Supported providers

| Provider | How to auth |
|---|---|
| Anthropic | `ANTHROPIC_API_KEY` only (using OAuth is against TOS). Bedrock supported via `CLAUDE_CODE_USE_BEDROCK=1`. |
| OpenAI | `OPENAI_API_KEY`, or OAuth via `llamaki auth login openai` |
| xAI | `XAI_API_KEY`, or OAuth via `llamaki auth login xai` |
| Google | `GEMINI_API_KEY` |
| Copilot | `GH_COPILOT_TOKEN`, an existing GitHub Copilot sign-in at `~/.config/github-copilot/`, or `llamaki auth login copilot` to import one |
| Ollama | `OLLAMA_HOST` for local (e.g. `http://localhost:11434`), or `OLLAMA_API_KEY` for cloud |
| llama.cpp | `LLAMA_CPP_HOST` (e.g. `http://localhost:8080`), optionally `LLAMA_CPP_API_KEY` |
| Mistral | `MISTRAL_API_KEY` |
| Z.AI | `ZHIPU_API_KEY` |
| DeepSeek | `DEEPSEEK_API_KEY` |
| OpenRouter | `OPENROUTER_API_KEY` |
| Requesty | `REQUESTY_API_KEY`. Set `REQUESTY_BASE_URL=https://router.eu.requesty.ai/v1` for the EU region. |
| Synthetic | `SYNTHETIC_API_KEY` |
| Regolo | `REGOLO_API_KEY`. EU-hosted open-weight models. |
| TensorX | `TENSORX_API_KEY` |
| OpenCode Zen | `OPENCODE_API_KEY`, or the free `public` key for zero-cost models. Models from the models.dev catalog. |
| OpenCode Go | `OPENCODE_API_KEY`. Models from the models.dev catalog. |
| Aperture | `APERTURE_HOST` (e.g. `https://your-host.tailnet.ts.net`). No API key needed, Tailscale handles auth. |

Anything else that speaks the OpenAI or Anthropic API can be added as a custom provider in config.

**Plugin providers** - a Lua plugin can register a provider with `llamaki.provider.register`, and its models behave like any built-in provider's. Handy for a company gateway behind SSO. See [Providers](./site/docs/content/providers/_index.md#plugin-providers) for details.

## Installation

```sh
# Linux / macOS / Git Bash on Windows
curl -fsSL https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.sh | sh

# Windows (PowerShell)
irm https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.ps1 | iex

# Homebrew
# Upstream maki has a formula. Llamaki does not ship one yet, build from source below.

# Nix
nix run github:mounta11n/llamaki

# From a clone
cargo install --path . --locked
```

Don't blindly trust shell scripts, download it first (`curl -fsSL https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.sh -o install.sh`, or `irm https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.ps1 -OutFile install.ps1`), read it, then run it.

The scripts install a binary called `llamaki` to `~/.local/bin`, or `%LOCALAPPDATA%\llamaki` on Windows (added to your user PATH). Override with `LLAMAKI_INSTALL_DIR` / `$env:LLAMAKI_INSTALL_DIR`.

Or download a pre-built binary from [GitHub Releases](https://github.com/mounta11n/llamaki/releases/latest).

Then set an API key for one of the [providers](#supported-providers) and run `llamaki` in your project. Config lives in `~/.config/llamaki/init.lua`, and the [Quick Start](./site/docs/content/quick-start/_index.md) goes through the rest. If you already have `~/.config/maki/`, it is read as before and nothing goes missing.

Packaging Llamaki? Build with `LLAMAKI_DISABLE_UPDATE=1` to turn off self-update, see [`llamaki update`](./site/docs/content/cli/_index.md#update--rollback).

## ACP

Run `llamaki acp` or configure your ACP supporting editor to use Llamaki, e.g. in [Zed](https://zed.dev/)'s `settings.json`:

```json
"agent_servers": {
  "Llamaki": {
    "default_config_options": {
      "model": "deepseek/deepseek-flash"
    },
    "type": "custom",
    "command": "llamaki",
    "args": ["acp"],
    "env": {}
  }
}
```

## Example config

[tontinton/makiconf](https://github.com/tontinton/makiconf) - upstream's config repo, includes a [semble](https://github.com/MinishLab/semble) tool (Lua code) for semantic code search, and an [ast-grep](https://ast-grep.github.io) MCP server for AST-based search and replace. It works unchanged here, `maki.*` and `llamaki.*` name the same table.

## Community

This fork has no community server of its own. Bugs in Llamaki belong in [this repo's issues](https://github.com/mounta11n/llamaki/issues). For maki itself there is the upstream [Discord](https://discord.gg/8VKuA4naC3).

## Acknowledgements and transparency

Thank you to [Tony Solomonik](https://tontinton.com) for imagining and building maki. His idea and the quality of his implementation deserve enormous credit. Llamaki exists because that foundation is useful, inspiring and a pleasure to build on. I am deeply grateful for the work Tony and the upstream contributors have shared.

Thank you also to [DeepSeek](https://www.deepseek.com/) and [Moonshot AI](https://www.moonshot.ai/) for their language models. This fork would not have been possible for me without them.

Nearly all of the code written for this fork was produced with the help of language models, specifically `deepseek-flash` and `kimi-k3.1-pro`. My role is primarily high-level direction and supervision: I choose the goals, review the results and guide the work. Direct, targeted interventions in the code by me are rare in practice.

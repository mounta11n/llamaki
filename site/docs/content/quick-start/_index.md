+++
title = "Quick Start"
weight = 1
[extra]
group = "Getting Started"
+++

# Quick Start

Install Llamaki, connect a provider, run a first session. A few minutes, start to finish.

## Install

### Linux / macOS

```sh
# Download and read the script first (don't blindly trust shell scripts).
curl -fsSL https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.sh -o install.sh
cat install.sh

# Then run.
chmod +x install.sh && sh install.sh
```

One-liner:

```sh
curl -fsSL https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.sh | sh
```

Installs to `~/.local/bin`. Override with `LLAMAKI_INSTALL_DIR`.

### Windows (PowerShell)

```powershell
# Download and read the script first (don't blindly trust remote scripts).
irm https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.ps1 -OutFile install.ps1
Get-Content install.ps1

# Then run.
.\install.ps1
```

One-liner:

```powershell
irm https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.ps1 | iex
```

### Windows (Git Bash)

```sh
curl -fsSL https://raw.githubusercontent.com/mounta11n/llamaki/custom/install.sh | sh
```

Both install to `%LOCALAPPDATA%\llamaki` and add it to your user PATH. Override with `LLAMAKI_INSTALL_DIR` / `$env:LLAMAKI_INSTALL_DIR`.

### From source

```sh
git clone https://github.com/mounta11n/llamaki
cd llamaki
cargo install --path . --locked
```

### With Nix

```sh
nix run github:mounta11n/llamaki
```

Or download a pre-built binary from [GitHub Releases](https://github.com/mounta11n/llamaki/releases/latest).

## Connect a provider

```bash
llamaki auth login              # interactive picker (OAuth or API key)
export ANTHROPIC_API_KEY=... # or just export a key
```

Anthropic, OpenAI, Google, Ollama, and friends all work; multiple keys in one var rotate on rate limits. Every env var and model catalog is in [Providers](/docs/providers/).

## First session

From a repo:

```bash
llamaki
```

Type what you want done, press Enter, watch it work. Worth knowing on day one:

- **Permissions.** File edits inside the repo run freely. `bash` and web tools ask first: `y` allows once, `s` for the session, `a` for the project. Deny rules always win; `/yolo` skips the prompts. Details in [Permissions](/docs/permissions/).
- **Plan mode.** `Tab` toggles it. The agent may only write the plan file until you approve, then back to build mode. Each time its turn ends with a changed plan, the plan is shown for approval. `Ctrl+T` brings the form back.
- **Models.** `/model` switches mid-session.
- **Sessions.** `Ctrl+N` in `/sessions` starts a second session while the first keeps working, and `/sessions` jumps between them. `/new` replaces the current one. Tomorrow, `llamaki --continue` resumes where you left off.
- **Slow commands.** `Ctrl+B` moves a running build or subagent to the background and the agent carries on. See [Background Tasks](/docs/background-tasks/).
- **Your shell.** Prefix input with `!` to run a command yourself (`!cargo test`). `!!` hides command and output from the agent.
- **Escape hatch.** `Esc Esc` cancels a streaming response. When idle, it rewinds instead.
- **Help.** `Ctrl+H` lists every keybinding, or see [Keybindings](/docs/keybindings/).

## Default model (optional)

```lua
-- ~/.config/llamaki/init.lua
llamaki.setup({
    provider = {
        default_model = "anthropic/claude-sonnet-4-6",
    },
})
```

Without it, Llamaki remembers the last model you used.

## Teach it your project

Llamaki loads `AGENTS.md` (or `CLAUDE.md`, `.cursorrules`, and friends) from your repo automatically. Per-project settings live under `.llamaki/` (an existing `.maki/` is still read):

```
.llamaki/
├── init.lua           # overrides global config
├── permissions.toml   # permission rules
├── mcp.toml           # MCP server config
├── commands/          # custom slash commands (.md files)
└── skills/            # project skills (each dir has a SKILL.md)
AGENTS.md              # always in context
AGENTS.local.md        # personal per-project instructions (gitignored)
```

A project `.llamaki` directory can run code, so Llamaki asks once per folder before
loading it. `AGENTS.md`, commands and skills load either way. See
[Folder Trust](/docs/folder-trust/).

Llamaki is a fork of [maki](https://github.com/tontinton/maki). If you have a
`~/.config/maki/` directory, it keeps being read where it is, so your config,
sessions and auth keys carry over without any step. New files land in
`~/.config/llamaki/` once no `maki` directory is there. The Lua API answers to
both `llamaki` and `maki`, so an `init.lua` that says `llamaki.setup` keeps working.

Which instruction file wins, when subdirectory rules load, and how skills and memory fit together: [Context](/docs/context/). All settings: [Configuration](/docs/configuration/).

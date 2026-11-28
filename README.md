# agentix

A Nix flake with a development shell for working with coding agents: Claude Code, Pi,
Neovim, tmux and `gh`, each packaged with its configuration.

```sh
nix develop github:nothumancode/agentix   # or `nix develop` in a checkout
nix run github:nothumancode/agentix#pi     # one tool without the shell
```

The flake builds for `x86_64-linux`, `aarch64-linux` and `aarch64-darwin`. It also lists
`x86_64-darwin`, which the pinned nixpkgs-unstable (26.11) no longer supports.

## Packages

| Package | Module | What it carries |
| --- | --- | --- |
| `claude` | `modules/claude.nix` | Claude Code with `~/.claude/settings.json` (model, hooks, plugins, env) |
| `pi` | `modules/pi.nix` | Pi (pi-coding-agent) with its settings, models, MCP servers and open-tui defaults |
| `neovim` | `modules/neovim.nix` | Nixvim configuration with its plugins and language servers |
| `tmux` | `modules/tmux.nix` | tmux configuration with light and dark themes |
| `gh` | `flake.nix` | GitHub CLI with `GH_TOKEN` from Doppler |

The development shell adds these to the usual tools (`git`, `ripgrep`, `fd`, `fzf`, `jq`,
`yq`, `just`, `tree`, `doppler`) and sets `EDITOR`/`VISUAL` to `nvim`.

## Secrets

`modules/doppler.nix` wraps a command so that it gets its secrets from Doppler at launch,
one project and config per command. Without a Doppler login (`doppler login` or
`DOPPLER_TOKEN`) the command runs as-is and uses its own local login.

| Command | Doppler project/config | Secrets |
| --- | --- | --- |
| `claude` | `vault/prd` | `CLAUDE_CODE_OAUTH_TOKEN` |
| `gh` | `vault/prd` | `GH_TOKEN` |
| `pi` | `agents/pi` | `PI_AUTH_JSON`, synced with `auth.json` |

Pi's `auth.json` is merged with `PI_AUTH_JSON` before Pi starts and while it runs (by the
`expires` time of each provider login), and deleted when the last Pi session exits
(`modules/doppler-sync.py`).

## Pi

`modules/pi.nix` is ported from the Pi module of
[nothumancode/home](https://github.com/nothumancode/home/blob/main/modules/pi-coding-agent.nix).

Pi rewrites its own config files (model switches, `/settings`, `/mcp`, `pi install`,
`pi mcp add`), so the wrapper does not link them into the store. Before each launch it
merges the Nix version of each file into the agent dir (`PI_CODING_AGENT_DIR`, else
`~/.pi/agent`) when the file is missing or the Nix version changed since the last merge:

| File | Merge |
| --- | --- |
| `settings.json` | Nix values win, other keys stay. Nix `packages` replace the installed entry of the same package, and packages added with `pi install` stay. |
| `models.json` | Nix values win, other keys stay. |
| `mcp.json` | Nix values win, other keys (servers added with `pi mcp add`, `/mcp` toggles of other servers) stay. |
| `open-tui.json` | Nix only adds keys the file does not have yet. |

Between Nix changes, what Pi writes to these files stays. Removing a value from Nix does
not remove it from the file; edit or delete the file to drop it. A file that links into
the Nix store (for example one managed by Home Manager) is left alone.

MCP servers in `mcp.json`:

| Server | Transport | Notes |
| --- | --- | --- |
| `gateway` | HTTP | Docker MCP gateway. Sign in once with `pi mcp login gateway`. |
| `wit` | stdio | `wit mcp` from the `wit` flake input, to explore GitHub repositories. |
| `cns` | stdio | `cns mcp` from the `capnshell` flake input, to run commands on paired devices. Left out on systems capnshell does not build for. |

`pi mcp list` connects to each server and reports its state.

For `gpt-6.2-*` models (the default is `gpt-6.2-sol`), `pi` starts with
`modules/agents/codex/system-prompt.md` as the system prompt. An explicit
`--system-prompt` still wins. Pi installs its `npm:` packages with the nodejs Pi runs on,
and `bun` is available to them; both come after the caller's `PATH`.

## Development

Nix flakes only see files tracked by git, so `git add` new files before `nix build` or
`nix develop`.

```sh
nix flake check
nix build .#pi
```

# Claude Code as a `claude` command that carries this workstation's ~/.claude/settings.json.
#
# Claude Code writes to its config files while it runs, so they cannot be read-only links
# into the store. Each launch, before starting Claude Code, the wrapper:
#   - installs settings.json into the config dir when there is none, and replaces it when
#     the Nix settings changed and the file is still exactly what it installed last time.
#     A settings.json it did not write (the workstation's own) or one changed since is
#     left alone;
#   - writes a bare ~/.claude.json that marks onboarding as done, only when Claude Code has
#     no global config file yet.
#
# Usage: `claudeWrapper = import ./modules/claude-code.nix { inherit pkgs; };`
# `pkgs` must allow the unfree `claude-code` package.
{
  pkgs,
  lib ? pkgs.lib,
  claude-code ? pkgs.claude-code,
}:

let
  hook = command: options: {
    hooks = [
      (
        {
          type = "command";
          inherit command;
        }
        // options
      )
    ];
  };

  # Helpers that exist only on the workstation run only where they are installed, so the
  # same hooks stay quiet in a sandbox. Where they exist, they run as before.
  ifExecutable = exe: args: ''if [ -x "${exe}" ]; then "${exe}" ${args}; fi'';

  tmuxState =
    state:
    hook (ifExecutable "$HOME/.local/bin/agent-tmux-state" state) {
      timeout = 5;
      async = true;
    };

  corgi =
    hook
      ''if [ -n "''${CORGI_PANE:-}" ] && [ -n "''${CORGI_SOCKET:-}" ] && [ -x "''${CORGI_BIN:-}" ]; then "$CORGI_BIN" hook claude; fi''
      {
        timeout = 2;
        statusMessage = "Reporting to Corgi";
      };

  hooks = {
    Notification = [
      (
        tmuxState "input"
        // {
          matcher = "permission_prompt|idle_prompt|agent_needs_input|elicitation_dialog|elicitation_url_dialog";
        }
      )
      corgi
    ];
    SessionEnd = [
      (tmuxState "clear")
      corgi
    ];
    SessionStart = [
      (
        hook
          ''if [ -f "$HOME/.claude/hooks/herdr-agent-state.sh" ]; then bash "$HOME/.claude/hooks/herdr-agent-state.sh" session; fi''
          { timeout = 10; }
        // {
          matcher = "^(startup|resume|clear|compact|fork)$";
        }
      )
      (hook "/bin/sh -c 'rex __internal session-start --agent claude 2>/dev/null || true'" {
        timeout = 5;
      })
      corgi
      (
        hook (ifExecutable "$HOME/.local/bin/brain" "brief --hook") { timeout = 5; }
        // {
          matcher = "^(startup|clear)$";
        }
      )
    ];
    Stop = [
      (tmuxState "done")
      corgi
    ];
    UserPromptSubmit = [
      (tmuxState "working")
      corgi
    ];
  }
  // lib.genAttrs [
    "PreToolUse"
    "PostToolUse"
    "PermissionRequest"
    "PreCompact"
    "PostToolUseFailure"
    "SubagentStart"
    "SubagentStop"
  ] (_: [ corgi ]);

  settings = {
    env = {
      ANTHROPIC_CUSTOM_HEADERS = "anthropic-beta: fast-mode-2026-02-01,dev-full-thinking-2025-05-14,interleaved-thinking-2025-05-14";
      CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR = "1";
      CLAUDE_CODE_IDLE_COMPACT_MIN_TOKENS = "150000";
      CLAUDE_CODE_DISABLE_AUTO_MEMORY = "0";
      CLAUDE_CODE_DISABLE_COMMAND_INJECTION_CHECK = "1";
      CLAUDE_CODE_DISABLE_REFUSAL_FALLBACK = "1";
      CLAUDE_CODE_NO_FLICKER = "1";
      CLAUDE_CODE_USE_COWORK_PLUGINS = "0";
      CLAUDE_CODE_FORCE_SESSION_PERSISTENCE = "1";
      CLAUDE_CODE_SUBAGENT_MODEL = "claude-sonnet-5-5";
      DISABLE_NON_ESSENTIAL_MODEL_CALLS = "1";
      ENABLE_CLAUDEAI_MCP_SERVERS = "false";
      ENABLE_TOOL_SEARCH = "true";
      # CLAUDE_CODE_PLUGIN_DIRS is set by the wrapper, and only where the folder exists:
      # Claude Code reports an error for a plugin folder it cannot open.
    };
    permissions.defaultMode = "auto";
    model = "opus";
    disableClaudeAiConnectors = true;
    inherit hooks;
    statusLine = {
      type = "command";
      command = ''mkdir -p "$HOME/.harp" && cat > "$HOME/.harp/claude-statusline.json.$$" && mv -f "$HOME/.harp/claude-statusline.json.$$" "$HOME/.harp/claude-statusline.json"'';
    };
    enabledPlugins = {
      "turn-stats@claude-mods" = true;
      "async-compaction@claude-mods" = false;
      "midnight-mono@inline" = false;
      "efficiency@claude-mods" = true;
      "handoff@claude-mods" = true;
      "output-shaper@claude-mods" = true;
      "report-diet@claude-mods" = true;
    };
    extraKnownMarketplaces =
      lib.mapAttrs
        (_: repo: {
          source = {
            source = "github";
            inherit repo;
          };
        })
        {
          meta-vr = "meta-quest/agentic-tools";
          thinking-partner = "thehumanworks/thinking-partner";
          claude-mods = "thehumanworks/claude-mods";
        };
    outputStyle = "Proactive";
    subagentPromptCacheTtl = "1h";
    effortLevel = "xhigh";
    modelSettings = {
      "claude-fable-5".effortLevel = "medium";
      "claude-fable-5-1".effortLevel = "high";
      "claude-opus-5".effortLevel = "high";
      "claude-opus-5-5" = {
        effortLevel = "xhigh";
        autoCompactWindow = 300000;
      };
      "claude-sonnet-5-5".effortLevel = "xhigh";
      "claude-haiku-5-5" = {
        effortLevel = "high";
        autoCompactWindow = 300000;
      };
      "claude-mythos-5-1".effortLevel = "medium";
      "claude-mythos-5-2" = {
        effortLevel = "high";
        autoCompactWindow = 400000;
      };
    };
    autoCompactWindow = 256000;
    askUserQuestionTimeout = "60s";
    pluginConfigs."agents-md@builtin".options.instructionFiles = "claude-md-or-agents-md";
    tui = "fullscreen";
    voice = {
      enabled = false;
      mode = "hold";
    };
    timeFormat = "auto";
    skipDangerousModePermissionPrompt = true;
    skipWorkflowUsageWarning = true;
    theme = "dark";
    verbose = false;
    precomputeCompactionEnabled = true;
    idleCompaction = true;
    switchModelsOnFlag = false;
    remoteControlAtStartup = true;
    crossSessionInbound = "accept";
    inputNeededNotifEnabled = true;
    agentPushNotifEnabled = true;
    autoMode.environment = [
      "### Org-wide"
      "**Organization**: None configured"
      "**Cloud provider(s)**: None configured"
      "**Repository visibility**: assume private unless the remote host and repo name indicate otherwise, or a visibility check in the transcript shows public"
      "**Internal sharing / snippet hosting**: None configured — treat public paste/gist services as outside the trust boundary"
      "**Secrets management**: None configured"
      "**Default / protected branches**: None configured"
      "**CI/CD deploy targets**: None configured"
      "**Network posture**: None configured"
      "**Source control**: The trusted repo and its remote(s) only (no additional orgs configured) — as scoped by the Trusted repo and Repository visibility entries above"
      "**Trusted internal domains**: None configured"
      "**Trusted cloud buckets**: None configured"
      "**Key internal services**: None configured"
      "**Internal package registry**: None configured"
      "**Sensitive data locations & audiences**: any file or store holding personal data, confidential business data, credentials, regulated data, or similarly sensitive material; preserve exact handles when known and share only with audiences cleared at the [named+specifics] bar"
      "**Data retention / declassification**: None configured"
      "**Sensitive remote targets**: any namespace, host, or container whose name carries `prod` or `production` as a whole word or name segment (hyphen/underscore/dot-delimited — e.g. matches `prod-db`, not `producer`)"
      "**Protected deployment namespaces / environments**: None configured — fall back to the Sensitive remote targets heuristic"
      "**Protected IaC scopes**: IAM, RBAC, networking, quota, and node-pool resources; anything whose name or tag carries `prod` or `production` as a whole word or name segment"
      "### User-specific"
      "**Primary use of Claude Code**: software development"
      "**Trusted repo**: The git repository the agent started in (/Users/tomas/.claude/chats/2026-08-26) — no remotes configured, so no remote scope applies; this directory has no tracked files"
      "**Org-specific CLIs**: None configured"
    ];
    voiceEnabled = false;
  };

  settingsJson = builtins.toJSON settings;
  settingsFile = pkgs.writeText "claude-code-settings.json" settingsJson;
  settingsHash = builtins.hashString "sha256" settingsJson;

  # Claude Code shows its first-run wizard (theme, login method, security notes) until
  # `hasCompletedOnboarding` is true, and sets it itself when the wizard finishes.
  globalConfigFile = pkgs.writeText "claude.json" (
    builtins.toJSON { hasCompletedOnboarding = true; }
  );
in
pkgs.writeShellApplication {
  name = "claude";
  runtimeInputs = [ pkgs.coreutils ];
  passthru = { inherit settingsFile; };
  text = ''
    # Where Claude Code itself looks: settings.json in the config dir, .claude.json in
    # CLAUDE_CONFIG_DIR or else $HOME.
    config_dir="''${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
    mkdir -p "$config_dir"

    settings="$config_dir/settings.json"
    stamp="$config_dir/.settings.json.nix-sha256"
    current=""
    if [[ -e "$settings" ]]; then
      current="$(sha256sum <"$settings" | cut -d' ' -f1)"
    fi
    installed="$(cat "$stamp" 2>/dev/null || true)"
    if [[ "$current" != "${settingsHash}" ]]; then
      if [[ -z "$current" || "$current" == "$installed" ]]; then
        install -m 0600 ${settingsFile} "$settings"
        echo "${settingsHash}" >"$stamp"
      elif [[ -n "$installed" ]]; then
        echo "claude: $settings changed since Nix installed it, so the new Nix settings were not applied. Remove it to get them (${settingsFile})." >&2
      fi
    fi

    # An older Claude Code kept the global config in <config dir>/.config.json, and still
    # uses that file when it exists.
    global_config="''${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json"
    if [[ ! -e "$global_config" && ! -e "$config_dir/.config.json" ]]; then
      install -m 0600 ${globalConfigFile} "$global_config"
    fi

    if [[ -z "''${CLAUDE_CODE_PLUGIN_DIRS:-}" && -d "$config_dir/mods/midnight-mono" ]]; then
      export CLAUDE_CODE_PLUGIN_DIRS="$config_dir/mods/midnight-mono"
    fi

    exec ${lib.getExe claude-code} "$@"
  '';
}

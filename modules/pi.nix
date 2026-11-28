# Pi (pi-coding-agent) as a `pi` command that carries this workstation's settings and MCP
# servers, ported from the Home Manager module in github:nothumancode/home
# (modules/pi-coding-agent.nix).
#
# Pi rewrites its own config files while it runs (settings.json on model switches and for
# its changelog version and device ID, mcp.json from /mcp and `pi mcp add`, open-tui.json
# from TUI toggles), so they cannot be read-only links into the store. Each launch, before
# starting Pi, the wrapper merges the Nix version of each file into the agent dir
# (PI_CODING_AGENT_DIR, else ~/.pi/agent) when the file is missing or the Nix version
# changed since the last merge. In between, what Pi writes stays:
#   - settings.json, models.json, mcp.json: Nix values win and keys Nix does not set are
#     kept. Lists are replaced, except `packages`: a Nix entry replaces the installed entry
#     of the same package (npm name, or source without its @ref) in place, and packages
#     installed with `pi install` stay.
#   - open-tui.json: Nix only adds keys the file does not have yet.
# Removing a value from Nix does not remove it from the file. A file that links into the
# Nix store belongs to another Nix configuration (such as Home Manager) and is left alone.
#
# Logins (auth.json) come from Doppler agents/pi PI_AUTH_JSON, see doppler.nix.
#
# Usage: `pi = import ./modules/pi.nix { inherit pkgs wrap wit cns; };`
# `wit` and `cns` are the packages behind the wit and cns MCP servers. Without `cns`
# (capnshell has no build for the system) that server is left out.
{
  pkgs,
  wrap,
  wit,
  cns ? null,
  lib ? pkgs.lib,
}:

let
  defaultModel = "gpt-6.2-sol";

  # See https://pi.dev/docs/latest/settings. backgroundCompaction, idleCompaction, fast and
  # advisorModel belong to the @nothumanwork packages listed in `packages`.
  settings = {
    inherit defaultModel;
    defaultProvider = "openai";
    enabledModels = [
      "openai/gpt-6.2-sol"
      "openai/gpt-6.2-astra"
      "openai/gpt-6.1-terra"
      "vercel-ai-gateway/google/gemini-4-neon"
      "vercel-ai-gateway/google/gemini-4-carbon"
      "vercel-ai-gateway/google/gemini-4-hydrogen"
    ];
    modelThinkingLevels = {
      "openai/gpt-6.2-sol" = "xhigh";
      "vercel-ai-gateway/google/gemini-4-neon" = "high";
    };
    enableInstallTelemetry = false;
    quietStartup = true;
    collapseChangelog = true;
    hideThinkingBlock = true;
    showCacheMissNotices = true;
    transport = "websocket";
    defaultProjectTrust = "always";
    codemode.mode = "only";
    terminal.showTerminalProgress = true;
    advisorModel = "openai/gpt-6.2-astra";
    packages = [
      "npm:pi-open-tui"
      "npm:@nothumanwork/pi-atlassian"
      "npm:@nothumanwork/pi-create-document"
      "npm:@nothumanwork/pi-worktree"
      "npm:@nothumanwork/pi-loggly"
      "npm:@nothumanwork/pi-fast"
      "npm:@nothumanwork/pi-remote"
      "npm:@nothumanwork/pi-advisor"
      "npm:@nothumanwork/pi-background-compaction"
      "npm:@nothumanwork/pi-idle-compaction"
    ];
    backgroundCompaction = {
      enabled = true;
      model = "openai/gpt-6.1-terra";
    };
    idleCompaction = {
      enabled = true;
      tokenThreshold = 100000;
      idleMinutes = 5;
    };
    fast.ultrafastModels = [ "gpt-6.2-sol" ];
  };

  models = {
    "$schema" = "https://pi.dev/schemas/models.schema.json";
    providers = {
      openai.modelOverrides = {
        "gpt-6.2-astra".contextWindow = 400000;
        "gpt-6.2-sol".contextWindow = 400000;
      };
      vercel-ai-gateway.modelOverrides = {
        "google/gemini-4-neon".contextWindow = 600000;
      };
    };
  };

  # See https://pi.dev/docs/latest/mcp. The gateway signs in with OAuth (`pi mcp login
  # gateway`); Pi keeps those tokens in mcp-auth.json next to mcp.json.
  mcp.mcpServers = {
    gateway = {
      url = "https://gateway.docker.com/mcp/gateways/sk/usergw-a58008f92e8bde6efe78a45a556242d466bf8147/mcp";
      type = "http";
      description = "Gateway for multiple MCP server tools.";
      oauth.scope = "openid offline_access";
    };
    wit = {
      type = "stdio";
      command = lib.getExe wit;
      args = [ "mcp" ];
      description = "Run POSIX-like commands to explore remote github repos.";
    };
  }
  // lib.optionalAttrs (cns != null) {
    cns = {
      type = "stdio";
      command = lib.getExe cns;
      args = [ "mcp" ];
      description = "Run commands across the network of connected devices via CNS";
    };
  };

  # Settings of the pi-open-tui package.
  openTui = {
    enabled = true;
    header = true;
    inlineFooter = false;
    copyButtons = true;
    settingsLanguage = "en";
    cursorStyle = "block";
    icons.mode = "unicode";
    footerSegments = {
      cwd = true;
      hostname = false;
      sessionName = false;
      gitBranch = true;
      gitStatus = true;
      gitCommit = false;
      runtime = true;
      context = true;
      contextBar = true;
      tokens = true;
      cost = true;
      liveTps = true;
      extensionSegments = true;
      extensionStatuses = true;
      capitalizeProviderName = true;
      nerdIconSpacing = false;
    };
    telemetry = {
      enabled = false;
      tps = true;
      ttft = true;
      duration = true;
      tokens = true;
      stalls = true;
      cost = true;
    };
    thinkingPeek.lines = 1;
    toolView = {
      mode = "compact";
      extensionTools = true;
      exclude = [ ];
    };
  };

  # jq program header. $dynamic is the file as it is ({} when missing), $static the Nix value.
  jqHeader = ''
    # The package a `packages` entry names: npm name without version, else the source
    # without a trailing @ref or #ref.
    def identity:
      (if type == "object" then .source else . end)
      | if startswith("npm:") then sub("^npm:(?<name>@?[^@]+).*$"; "npm:\(.name)")
        else sub("[@#][^/@#]*$"; "") end;
    def mergePackages($installed; $declared):
      reduce $declared[] as $entry ($installed;
        ($entry | identity) as $id
        | if any(.[]; identity == $id) then map(if identity == $id then $entry else . end)
          else . + [$entry] end);
    ($dynamic[0] // {}) as $dynamic
    | $static[0] as $static
    | if ($dynamic | type) != "object" then error("expected a JSON object") else . end
    | '';
  nixWins = "$dynamic * $static";
  fileWins = "$static * $dynamic";

  configFiles = [
    {
      name = "settings.json";
      value = settings;
      operation = "${nixWins} | .packages = mergePackages($dynamic.packages // []; $static.packages)";
    }
    {
      name = "models.json";
      value = models;
      operation = nixWins;
    }
    {
      name = "mcp.json";
      value = mcp;
      operation = nixWins;
    }
    {
      name = "open-tui.json";
      value = openTui;
      operation = fileWins;
    }
  ];

  mergeCommand =
    file:
    let
      json = builtins.toJSON file.value;
      program = jqHeader + file.operation + "\n";
    in
    lib.escapeShellArgs [
      "merge"
      file.name
      (pkgs.writeText "pi-${file.name}" json)
      (pkgs.writeText "pi-${file.name}.jq" program)
      (builtins.hashString "sha256" (program + json))
    ];

  # Pi installs `npm:` packages with npm (the nodejs Pi runs on), and some use bun. They
  # come after the caller's PATH, so tools already there win.
  extraPackages = [
    pkgs.nodejs_24
    pkgs.bun
  ];

  pi = wrap {
    package = pkgs.pi-coding-agent;
    project = "agents";
    config = "pi";
    syncedFile = {
      secret = "PI_AUTH_JSON";
      path = "~/.pi/agent/auth.json";
      directoryEnv = "PI_CODING_AGENT_DIR";
      envelope = "piAuthJson";
      perEntry = true;
      timeKey = "expires";
      ephemeral = true;
    };
  };

  # Called by full path, so Pi's own shell keeps the caller's PATH.
  coreutils = "${pkgs.coreutils}/bin";
  jq = lib.getExe pkgs.jq;
in
pkgs.writeShellApplication {
  name = "pi";
  passthru = {
    inherit settings models mcp;
  };
  text = ''
    agent_dir="''${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
    ${coreutils}/mkdir -p "$agent_dir"

    # merge NAME NIX_FILE JQ_PROGRAM HASH: merge the Nix version into $agent_dir/NAME.
    merge() (
      file="$agent_dir/$1"
      stamp="$agent_dir/.$1.nix-sha256"
      if [[ -e "$file" && "$(${coreutils}/cat "$stamp" 2>/dev/null || true)" == "$4" ]]; then
        exit 0
      fi
      target="$(${coreutils}/readlink -f -- "$file")"
      if [[ "$target" == ${builtins.storeDir}/* ]]; then
        exit 0
      fi

      # Pi locks settings.json with proper-lockfile, which makes a <file>.lock directory.
      lock="$file.lock"
      locked=""
      for _ in {1..100}; do
        if ${coreutils}/mkdir -- "$lock" 2>/dev/null; then
          locked=1
          break
        fi
        ${coreutils}/sleep 0.02
      done
      if [[ -z "$locked" ]]; then
        echo "pi: $file is locked, so the Nix settings were not merged into it this time." >&2
        exit 0
      fi
      candidate=""
      trap '[[ -z "$candidate" ]] || ${coreutils}/rm -f -- "$candidate"; ${coreutils}/rmdir -- "$lock"' EXIT
      candidate="$(${coreutils}/mktemp "$target.XXXXXX")"

      current=/dev/null
      if [[ -e "$target" ]]; then
        current="$target"
      fi
      if ! ${jq} --null-input --slurpfile dynamic "$current" --slurpfile static "$2" \
        --from-file "$3" >"$candidate"; then
        echo "pi: $file is not a JSON object, so the Nix settings were not merged into it ($2)." >&2
        exit 0
      fi
      ${coreutils}/chmod 0600 "$candidate"
      ${coreutils}/mv -f -- "$candidate" "$target"
      echo "$4" >"$stamp"
    )
    ${lib.concatMapStringsSep "\n" mergeCommand configFiles}

    export PATH="''${PATH:+$PATH:}${lib.makeBinPath extraPackages}"

    # Pi dispatches these subcommands by the first argument.
    case "''${1-}" in
      auth|config|install|list|mcp|remove|uninstall|update)
        exec ${lib.getExe pi} "$@"
        ;;
    esac

    args=("$@")
    model=${lib.escapeShellArg defaultModel}
    # Pi takes the last --model before --. Skip values that may look like flags.
    while (( $# > 1 )); do
      case "$1" in
        --) break ;;
        --model)
          model="$2"
          shift
          ;;
        --provider|--api-key|--system-prompt|--append-system-prompt|-n|--name|\
        --session|--session-id|--fork|--session-dir|--models|-t|--tools|\
        -xt|--exclude-tools|--thinking|--export|-e|--extension|--skill|\
        --prompt-template|--theme)
          shift
          ;;
      esac
      shift
    done

    model="''${model##*/}" # Also handles gateway IDs such as openai/gpt-6.2-sol.
    model="''${model%:*}"  # Ignore Pi's optional :thinking suffix.
    set -- "''${args[@]}"
    case "''${model,,}" in
      gpt-6.2-?*)
        # Prepend the default so an explicit --system-prompt still wins.
        set -- --system-prompt ${./agents/codex/system-prompt.md} "$@"
        ;;
    esac
    exec ${lib.getExe pi} "$@"
  '';
}

# Standalone Nixvim module. Import using nixvim.lib.evalNixvim.
# All configuration and editor dependencies are packaged by Nix.
{ lib, pkgs, ... }:

let
  raw = lib.nixvim.mkRaw;
  enable =
    names:
    lib.genAttrs names (_: {
      enable = true;
    });

  key = key: action: desc: {
    mode = "n";
    inherit key action;
    options = {
      inherit desc;
      silent = true;
    };
  };
  cmd =
    k: command: desc:
    key k "<cmd>${command}<cr>" desc;
  lua =
    k: body: desc:
    key k (raw "function() ${body} end") desc;

  lspKey = key: lspBufAction: desc: {
    inherit key lspBufAction;
    mode = "n";
    options = {
      inherit desc;
      silent = true;
    };
  };

  hasNufmt =
    pkgs ? nufmt
    && lib.meta.availableOn pkgs.stdenv.hostPlatform pkgs.nufmt
    && !(pkgs.nufmt.meta.broken or false);

in
{
  # Keep temporary sockets short in nested Nix shells.
  # Do not load plugins from the host's Neovim runtime path.
  env.TMPDIR = "/tmp";
  impureRtp = false;

  globals = {
    mapleader = " ";
    maplocalleader = " ";
  };

  opts = {
    number = true;
    relativenumber = true;
    cursorline = true;
    termguicolors = true;
    signcolumn = "yes";
    showmode = false;
    mouse = "a";
    clipboard = "unnamedplus";

    expandtab = true;
    tabstop = 2;
    shiftwidth = 2;
    softtabstop = 2;
    smartindent = true;
    ignorecase = true;
    smartcase = true;
    incsearch = true;
    hlsearch = true;
    inccommand = "split";

    splitright = true;
    splitbelow = true;
    splitkeep = "screen";
    scrolloff = 8;
    sidescrolloff = 8;
    wrap = false;

    undofile = true;
    swapfile = true;
    autoread = true;
    confirm = true;
    updatetime = 250;
    timeoutlen = 400;
    completeopt = [
      "menu"
      "menuone"
      "noselect"
    ];
    pumheight = 12;
    laststatus = 3;
    background = "dark";
    winborder = "rounded";
    foldlevelstart = 99;
    sessionoptions = [
      "buffers"
      "curdir"
      "folds"
      "tabpages"
      "winsize"
    ];
  };

  # Theme: Vercel-inspired surfaces, with semantic syntax colours.
  colorscheme = lib.mkOverride 900 "github_dark_default";

  colorschemes.github-theme = {
    enable = true;

    settings = {
      options = {
        transparent = false;
        dim_inactive = false;
        styles.comments = "italic";
      };

      specs = {
        github_dark_default = {
          bg0 = "#111111";
          bg1 = "#000000";
          bg2 = "#141414";
          bg3 = "#1a1a1a";
          bg4 = "#262626";

          fg0 = "#ffffff";
          fg1 = "#ededed";
          fg2 = "#a1a1a1";
          fg3 = "#737373";

          sel0 = "#262626";
          sel1 = "#333333";
        };

        github_light_default = {
          bg0 = "#f5f5f5";
          bg1 = "#ffffff";
          bg2 = "#fafafa";
          bg3 = "#f0f0f0";
          bg4 = "#e5e5e5";

          fg0 = "#000000";
          fg1 = "#171717";
          fg2 = "#525252";
          fg3 = "#737373";

          sel0 = "#e5e5e5";
          sel1 = "#d4d4d4";
        };
      };
    };
  };

  # Diagnostics
  diagnostic.settings = {
    virtual_text = {
      spacing = 4;
      source = "if_many";
    };

    severity_sort = true;
    underline = true;
    update_in_insert = false;

    float = {
      border = "rounded";
      source = "if_many";
    };
  };

  # Native LSP configuration
  lsp.servers = {
    # Shell
    bashls.enable = true;
    nushell.enable = true;
    nushell.packageFallback = true;

    # TypeScript / JavaScript / React / Bun
    vtsls = {
      enable = true;
      packageFallback = true;

      config.settings = {
        vtsls.autoUseWorkspaceTsdk = true;

        typescript.inlayHints = {
          parameterNames.enabled = "literals";
          parameterTypes.enabled = true;
          variableTypes.enabled = false;
          functionLikeReturnTypes.enabled = true;
        };
      };
    };

    # Python
    ty.enable = true;
    ty.packageFallback = true;
    ruff.enable = true;
    ruff.packageFallback = true;

    # Rust
    rust_analyzer = {
      enable = true;
      packageFallback = true;

      config.settings."rust-analyzer" = {
        check.command = "clippy";
        cargo.allFeatures = false;
        procMacro.enable = true;
      };
    };

    # Go
    gopls = {
      enable = true;
      packageFallback = true;

      config.settings.gopls = {
        staticcheck = true;

        hints = {
          assignVariableTypes = true;
          parameterNames = true;
          functionTypeParameters = true;
        };
      };
    };

    # Nix
    nixd = {
      enable = true;
      packageFallback = true;

      config.settings.nixd.formatting.command = [
        "nixfmt"
      ];
    };

    # Web
    html.enable = true;
    cssls.enable = true;
    tailwindcss.enable = true;
    emmet_language_server.enable = true;

    # Configuration
    jsonls.enable = true;
    yamlls.enable = true;
    taplo.enable = true;

    # Additional common languages
    lua_ls.enable = true;
    marksman = {
      enable = true;
      # Avoid bootstrapping the .NET SDK from source on Apple Silicon.
      package = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (pkgs.marksman.override {
        dotnetCorePackages = pkgs.dotnetCorePackages // {
          runtime_9_0 = pkgs.dotnetCorePackages.runtime_9_0-bin;
        };
      });
    };
    dockerls.enable = true;
    terraformls.enable = true;
  };

  # Editor, navigation, workspace, Git, testing and debugging.
  # Snacks replaces FzfLua, including its separate RPC socket.
  plugins =
    enable [
      "lspconfig"
      "friendly-snippets"
      "schemastore"
      "fidget"
      "mini-ai"
      "mini-pairs"
      "mini-surround"
      "ts-autotag"
      "inc-rename"
      "flash"
      "trouble"
      "web-devicons"
      "persistence"
      "overseer"
      "grug-far"
      "todo-comments"
      "render-markdown"
      "codediff"
      "crates"
      "kulala"
      "dap"
      "dap-ui"
      "dap-virtual-text"
      "dap-python"
      "dap-go"
    ]
    // {
      blink-cmp = {
        enable = true;
        setupLspCapabilities = true;
        settings = {
          keymap = {
            # Native super-tab handles Tab, Shift-Tab and snippet navigation.
            preset = "super-tab";
            "<CR>" = [
              "select_and_accept"
              "fallback"
            ];
            "<C-y>" = [
              "select_and_accept"
              "fallback"
            ];
          };
          sources.default = [
            "lsp"
            "path"
            "snippets"
            "buffer"
          ];
          signature.enabled = true;
          appearance.nerd_font_variant = "mono";
          completion = {
            trigger.show_in_snippet = false;
            documentation = {
              auto_show = true;
              auto_show_delay_ms = 200;
              window.border = "rounded";
            };
            menu.border = "rounded";
            ghost_text.enabled = true;
            list.selection = {
              preselect = true;
              auto_insert = false;
            };
            # mini.pairs handles typed pairs; Blink handles accepted completions.
            accept.auto_brackets.enabled = true;
          };
        };
      };

      # Let Nixvim select its compatible parser collection.
      treesitter = {
        enable = true;
        highlight.enable = true;
        indent.enable = true;
        folding.enable = true;
      };
      treesitter-context = {
        enable = true;
        settings.max_lines = 3;
      };

      conform-nvim = {
        enable = true;
        autoInstall = {
          enable = true;
          # Use the project's Terraform, not an auto-downloading version manager.
          overrides.terraform_fmt = null;
        };
        settings = {
          notify_on_error = true;
          notify_no_formatters = false;
          default_format_opts.lsp_format = "fallback";
          format_on_save = ''
            function(bufnr)
              if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
                return
              end
              return { timeout_ms = 2000, lsp_format = "fallback" }
            end
          '';
          formatters_by_ft =
            lib.genAttrs [
              "javascript"
              "javascriptreact"
              "typescript"
              "typescriptreact"
              "json"
              "jsonc"
              "yaml"
              "html"
              "css"
              "scss"
              "markdown"
            ] (_: [ "prettier" ])
            // {
              sh = [ "shfmt" ];
              bash = [ "shfmt" ];
              python = [
                "ruff_organize_imports"
                "ruff_format"
              ];
              rust = [ "rustfmt" ];
              go = [ "goimports" ];
              nix = [ "nixfmt" ];
              lua = [ "stylua" ];
              toml = [ "taplo" ];
              terraform = [ "terraform_fmt" ];
            }
            // lib.optionalAttrs hasNufmt { nu = [ "nufmt" ]; };
        };
      };

      # One picker, one file manager, one notification UI.
      snacks = {
        enable = true;
        settings = {
          bigfile.enabled = true;
          quickfile.enabled = true;
          dashboard.enabled = true;
          input.enabled = true;
          notifier.enabled = true;
          indent = {
            enabled = true;
            animate.enabled = false;
          };
          picker = {
            enabled = true;
            ui_select = true;
            matcher = {
              frecency = true;
              cwd_bonus = true;
            };
          };
          lazygit.configure = true;
          explorer.enabled = false; # Oil owns filesystem editing.
          scroll.enabled = false; # Avoid unnecessary animation over SSH.
          image.enabled = false; # No dependency on terminal graphics support.
        };
      };
      oil = {
        enable = true;
        settings = {
          default_file_explorer = true;
          view_options.show_hidden = true;
        };
      };
      which-key = {
        enable = true;
        settings.preset = "modern";
      };
      gitsigns = {
        enable = true;
        settings.current_line_blame = false;
      };
      lualine = {
        enable = true;
        settings = {
          options = {
            theme = "auto";
            globalstatus = true;
            component_separators = {
              left = "";
              right = "";
            };
            section_separators = {
              left = "";
              right = "";
            };
          };
          sections = {
            lualine_a = [ "mode" ];
            lualine_b = [
              "branch"
              "diff"
              "diagnostics"
            ];
            lualine_c = [ "filename" ];
            lualine_x = [ "filetype" ];
            lualine_y = [ "progress" ];
            lualine_z = [ "location" ];
          };
        };
      };

      neotest = {
        enable = true;
        adapters = enable [
          "python"
          "rust"
          "golang"
          "vitest"
        ];
        settings = {
          quickfix.enabled = false;
          output.open_on_run = false;
        };
      };
    };

  # Editor-owned tools are available to the wrapped executable.
  extraPackages =
    with pkgs;
    [
      git
      gh
      lazygit
      ripgrep
      fd
      jq
      curl
      ast-grep
      shellcheck
      delve
      just
    ]
    ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
      wl-clipboard
      xclip
    ];

  # Fallback language toolchains; project PATH takes precedence here.
  # LSP and Conform modules may still prepend their own binaries.
  extraPackagesAfter = with pkgs; [
    bun
    nodejs
    python3
    uv
    rustc
    cargo
    rustfmt
    clippy
    go
    nushell
  ];

  # Space opens which-key. Existing bindings are retained where possible.
  keymaps = [
    # Search, project navigation and file management
    (lua "<leader><space>" "Snacks.picker.files()" "Find files")
    (lua "<leader>ff" "Snacks.picker.files()" "Find files")
    (lua "<leader>fg" "Snacks.picker.grep()" "Search text")
    (lua "<leader>fb" "Snacks.picker.buffers()" "Buffers")
    (lua "<leader>fr" "Snacks.picker.recent()" "Recent files")
    (lua "<leader>fk" "Snacks.picker.keymaps()" "Keybindings")
    (lua "<leader>fh" "Snacks.picker.help()" "Help")
    (lua "<leader>:" "Snacks.picker.commands()" "Command palette")
    (lua "<leader>fp" "Snacks.picker.projects()" "Projects")
    (lua "<leader>fd" "Snacks.picker.diagnostics()" "Diagnostics")
    (lua "<leader>fu" "Snacks.picker.undo()" "Undo history")
    (lua "<leader>fR" "Snacks.picker.resume()" "Resume search")
    (cmd "<leader>e" "Oil" "File explorer")
    (lua "s" "require('flash').jump()" "Jump to text")

    # Code and diagnostics
    (cmd "<leader>cs" "Trouble symbols toggle" "Symbols outline")
    (cmd "<leader>xx" "Trouble diagnostics toggle" "Diagnostics")
    (cmd "<leader>sR" "GrugFar" "Search and replace")
    (cmd "<leader>st" "TodoQuickFix" "Find TODOs")
    (lua "<leader>cf" "require('conform').format({ async = true, lsp_format = 'fallback' })"
      "Format buffer"
    )
    {
      mode = "n";
      key = "<leader>cR";
      action = raw ''
        function()
          return ":IncRename " .. vim.fn.expand("<cword>")
        end
      '';
      options = {
        expr = true;
        desc = "Rename with preview";
      };
    }

    # Git and change review
    (lua "<leader>gg" "Snacks.lazygit()" "LazyGit")
    (cmd "<leader>gd" "CodeDiff" "Review changes")
    (lua "<leader>gl" "Snacks.lazygit.log()" "Git history")
    (lua "<leader>gb" "Snacks.gitbrowse()" "Open in browser")
    (lua "<leader>ghp" "require('gitsigns').preview_hunk()" "Preview hunk")
    (lua "<leader>ghb" "require('gitsigns').blame_line()" "Blame line")

    # Tasks and sessions
    (cmd "<leader>rr" "OverseerRun" "Run task")
    (cmd "<leader>rt" "OverseerToggle" "Task manager")
    (lua "<leader>tt" "Snacks.terminal.toggle()" "Terminal")
    (lua "<leader>ps" "require('persistence').load()" "Restore session")
    (lua "<leader>pp" "require('persistence').select()" "Select session")
    (lua "<leader>pl" "require('persistence').load({ last = true })" "Last session")

    # Tests (project provides test frameworks and dependencies)
    (lua "<leader>tn" "require('neotest').run.run()" "Nearest test")
    (lua "<leader>tf" "require('neotest').run.run(vim.fn.expand('%'))" "Test file")
    (lua "<leader>ta" "require('neotest').run.run(vim.fn.getcwd())" "Project tests")
    (lua "<leader>ts" "require('neotest').summary.toggle()" "Test summary")
    (lua "<leader>to" "require('neotest').output_panel.toggle()" "Test output")
    (lua "<leader>tl" "require('neotest').run.run_last()" "Repeat test")
    (lua "<leader>tb" "Snacks.terminal.toggle({'bun', 'test'})" "Bun tests")

    # Debugging (Python and Go adapters)
    (lua "<leader>db" "require('dap').toggle_breakpoint()" "Breakpoint")
    (lua "<leader>dc" "require('dap').continue()" "Start or continue")
    (lua "<leader>di" "require('dap').step_into()" "Step into")
    (lua "<leader>do" "require('dap').step_over()" "Step over")
    (lua "<leader>dO" "require('dap').step_out()" "Step out")
    (lua "<leader>du" "require('dapui').toggle()" "Debugger UI")
    (lua "<leader>dt" "require('dap').terminate()" "Stop debugger")
    (lua "<leader>dr" "require('dap').repl.toggle()" "Debug console")

    # HTTP client
    (lua "<leader>hr" "require('kulala').run()" "Run HTTP request")

    # Agents are optional; use the project's PATH and credentials.
    (lua "<leader>ac" "AgentixTerminal('codex')" "Codex")
    (lua "<leader>ap" "AgentixTerminal('pi')" "Pi")
    (lua "<leader>aa" "AgentixTerminal('claude')" "Claude Code")

    # Workspace
    (lua "<leader>." "Snacks.scratch()" "Scratchpad")
    (lua "<leader>bd" "Snacks.bufdelete()" "Close buffer")
    (lua "<leader>uz" "Snacks.zen()" "Zen mode")
    (lua "<leader>uu" "Snacks.picker.undo()" "Undo history")
    (cmd "<leader>w" "write" "Save file")
    (cmd "<leader>q" "quit" "Close window")
    (cmd "<Esc>" "nohlsearch" "Clear search")
    (key "<C-h>" "<C-w>h" "Window left")
    (key "<C-j>" "<C-w>j" "Window down")
    (key "<C-k>" "<C-w>k" "Window up")
    (key "<C-l>" "<C-w>l" "Window right")

    # Preferences
    (lua "<leader>ut" ''
      vim.cmd(vim.o.background == "dark" and "ThemeLight" or "ThemeDark")
    '' "Toggle theme")
    (lua "<leader>uf" ''
      vim.g.disable_autoformat = not vim.g.disable_autoformat
      vim.notify(vim.g.disable_autoformat and "Autoformat disabled" or "Autoformat enabled")
    '' "Toggle autoformat")
    (lua "<leader>uh" ''
      local filter = { bufnr = 0 }
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(filter), filter)
    '' "Toggle inlay hints")
  ];

  lsp.keymaps = [
    (lspKey "gd" "definition" "Go to definition")
    (lspKey "gD" "declaration" "Go to declaration")
    (lspKey "gi" "implementation" "Go to implementation")
    (lspKey "K" "hover" "Documentation")
    (lspKey "<leader>cr" "rename" "Rename symbol")
    (lspKey "<leader>ca" "code_action" "Code action")
    (lua "<leader>ss" "Snacks.picker.lsp_symbols()" "Document symbols")
    (lua "<leader>sS" "Snacks.picker.lsp_workspace_symbols()" "Workspace symbols")
    (lua "<leader>sr" "Snacks.picker.lsp_references()" "Find references")
  ];

  # Native remote clipboard. Explicit "+y copies to the local terminal.
  # Paste using the terminal's normal paste shortcut; avoid OSC 52 read timeouts.
  extraConfigLuaPre = ''
    if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
      vim.g.clipboard = "osc52"
    end
  '';

  extraConfigLua = ''
    if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
      vim.opt.clipboard = ""
    end

    -- Do not launch agents until explicitly requested.
    function _G.AgentixTerminal(command)
      if vim.fn.executable(command) == 0 then
        vim.notify(command .. " is not on PATH", vim.log.levels.WARN)
        return
      end
      Snacks.terminal.toggle({ command })
    end

    local group = vim.api.nvim_create_augroup("Agentix", { clear = true })

    -- Keep type intelligence in ty and linting in Ruff.
    vim.api.nvim_create_autocmd("LspAttach", {
      group = group,
      callback = function(event)
        local client = vim.lsp.get_client_by_id(event.data.client_id)
        if client and client.name == "ruff" then
          client.server_capabilities.hoverProvider = false
        end
      end,
    })

    vim.api.nvim_create_autocmd("TextYankPost", {
      group = group,
      callback = function()
        vim.highlight.on_yank({ timeout = 150 })
      end,
    })

    -- Notice files changed by other terminals and coding agents.
    vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold" }, {
      group = group,
      callback = function()
        if vim.bo.buftype == "" and vim.fn.getcmdwintype() == "" then
          vim.cmd.checktime()
        end
      end,
    })

    local function set_theme(background, scheme)
      vim.o.background = background
      vim.cmd.colorscheme(scheme)
    end
    vim.api.nvim_create_user_command("ThemeDark", function()
      set_theme("dark", "github_dark_default")
    end, {})
    vim.api.nvim_create_user_command("ThemeLight", function()
      set_theme("light", "github_light_default")
    end, {})

    -- Open debug panels on attach; close on termination.
    local dap, ui = require("dap"), require("dapui")
    dap.listeners.after.event_initialized["agentix"] = function() ui.open() end
    dap.listeners.before.event_terminated["agentix"] = function() ui.close() end
    dap.listeners.before.event_exited["agentix"] = function() ui.close() end
  '';
}

{
  pkgs,
  lib ? pkgs.lib,
}:

let
  # Shared theme generator.
  mkTheme =
    name: c:
    pkgs.writeText "tmux-${name}.conf" ''
      set -g @agentix_theme "${name}"

      set -g status-style "bg=${c.surface},fg=${c.muted}"
      set -g pane-border-style "fg=${c.border}"
      set -g pane-active-border-style "fg=${c.fg}"

      set -g message-style "bg=${c.surface},fg=${c.fg}"
      set -g message-command-style "bg=${c.surface},fg=${c.fg}"
      set -g mode-style "bg=${c.selection},fg=${c.fg}"

      set -g popup-style "bg=${c.bg},fg=${c.fg}"
      set -g popup-border-style "fg=${c.border}"

      setw -g window-status-style "fg=${c.muted},bg=${c.surface}"
      setw -g window-status-current-style "fg=${c.fg},bg=${c.selection},bold"
      setw -g window-status-activity-style "fg=${c.accent}"

      set -g status-left "#[fg=${c.bg},bg=${c.fg},bold] #S #[default] "
      set -g status-right "#{?client_prefix,#[fg=${c.accent}] PREFIX #[default],} #H | %H:%M "
    '';

  dark = mkTheme "dark" {
    bg = "#000000";
    surface = "#111111";
    selection = "#262626";
    border = "#333333";
    fg = "#ededed";
    muted = "#a1a1a1";
    accent = "#60a5fa";
  };

  light = mkTheme "light" {
    bg = "#ffffff";
    surface = "#f5f5f5";
    selection = "#e5e5e5";
    border = "#d4d4d4";
    fg = "#171717";
    muted = "#737373";
    accent = "#0068d6";
  };

  config = pkgs.writeText "tmux.conf" ''
    # ─── Terminal ────────────────────────────

    set -g default-terminal "tmux-256color"

    set -as terminal-features ",xterm-ghostty:RGB:clipboard"
    set -as terminal-features ",xterm-kitty:RGB:clipboard"
    set -as terminal-features ",wezterm:RGB:clipboard"
    set -as terminal-features ",tmux-256color:RGB"

    set -sg escape-time 10
    set -g focus-events on
    set -g mouse on
    set -g history-limit 100000

    # Native clipboard integration, including OSC 52.
    set -s set-clipboard on

    # ─── Workspace ───────────────────────────

    set -g base-index 1
    setw -g pane-base-index 1
    set -g renumber-windows on

    setw -g automatic-rename on
    set -g detach-on-destroy off
    set -g repeat-time 500

    setw -g monitor-activity on
    set -g visual-activity off

    set -g display-time 2000
    set -g display-panes-time 1500

    # ─── Status bar ──────────────────────────

    set -g status on
    set -g status-position bottom
    set -g status-interval 5
    set -g status-justify left
    set -g status-left-length 40
    set -g status-right-length 80

    setw -g window-status-separator " "
    setw -g window-status-format " #I: #W "
    setw -g window-status-current-format " #I: #W#{?window_zoomed_flag, +,} "

    # Dark by default.
    source-file ${dark}

    # ─── Theme switching ─────────────────────

    bind-key T if-shell -F '#{==:#{@agentix_theme},dark}' \
      'source-file ${light}' \
      'source-file ${dark}'

    # ─── Navigation ──────────────────────────

    # Keep standard Ctrl-b prefix.

    bind-key h select-pane -L
    bind-key j select-pane -D
    bind-key k select-pane -U
    bind-key l select-pane -R

    # Repeatable pane resizing.
    bind-key -r H resize-pane -L 5
    bind-key -r J resize-pane -D 5
    bind-key -r K resize-pane -U 5
    bind-key -r L resize-pane -R 5

    # ─── Windows and panes ───────────────────

    # Preserve the working directory.
    bind-key c new-window -c "#{pane_current_path}"

    bind-key "|" split-window -h -c "#{pane_current_path}"
    bind-key "-" split-window -v -c "#{pane_current_path}"

    bind-key % split-window -h -c "#{pane_current_path}"
    bind-key '"' split-window -v -c "#{pane_current_path}"

    bind-key b choose-buffer
    bind-key Tab last-window

    # ─── Copy mode ───────────────────────────

    setw -g mode-keys vi
    set -g status-keys vi

    bind-key -T copy-mode-vi v send-keys -X begin-selection
    bind-key -T copy-mode-vi V send-keys -X select-line
    bind-key -T copy-mode-vi y send-keys -X copy-selection-and-cancel
    bind-key -T copy-mode-vi r send-keys -X rectangle-toggle

    # ─── Popup tools ─────────────────────────

    # Floating shell.
    bind-key t display-popup -E \
      -w 85% -h 80% \
      -d "#{pane_current_path}"

    # Floating Git interface.
    bind-key g display-popup -E \
      -w 95% -h 90% \
      -d "#{pane_current_path}" \
      "${lib.getExe pkgs.lazygit}"

    # ─── Sessions ────────────────────────────

    bind-key s choose-tree -s
    bind-key w choose-tree -w
  '';

in
pkgs.symlinkJoin {
  name = "agentix-tmux";

  paths = [ pkgs.tmux ];

  nativeBuildInputs = [ pkgs.makeWrapper ];

  postBuild = ''
    rm "$out/bin/tmux"

    makeWrapper ${lib.getExe pkgs.tmux} "$out/bin/tmux" \
      --add-flags "-f ${config}"

    mkdir -p "$out/share/agentix"
    ln -s ${config} "$out/share/agentix/tmux.conf"
  '';

  passthru.configFile = config;

  meta = {
    description = "Portable Vercel-inspired tmux distribution";
    mainProgram = "tmux";
  };
}

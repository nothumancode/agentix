{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixvim.url = "github:nix-community/nixvim";

    # MCP servers for Pi (modules/pi.nix).
    wit = {
      url = "github:thehumanworks/wit";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    capnshell = {
      url = "github:thehumanworks/capnshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      flake-parts,
      nixvim,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

      flake.templates.default = {
        path = ./examples/project;
        description = "Use individual Agentix packages in a project shell";
      };

      perSystem =
        {
          pkgs,
          system,
          self',
          ...
        }:
        let
          neovim =
            (nixvim.lib.evalNixvim {
              inherit system;
              modules = [ ./modules/neovim.nix ];
            }).config.build.package;
          tmux = import ./modules/tmux.nix {
            inherit pkgs;
          };
          wrap = import ./modules/doppler.nix { inherit pkgs; };
          gh = wrap {
            package = pkgs.gh;
            project = "vault";
            config = "prd";
            secrets = [ "GH_TOKEN" ];
          };
          claude = import ./modules/claude.nix { inherit pkgs wrap; };
          cns = inputs.capnshell.packages.${system}.default;
          pi = import ./modules/pi.nix {
            inherit pkgs wrap;
            wit = inputs.wit.packages.${system}.default;
            # The Darwin terminal test looks up ps to read the foreground process group.
            cns =
              if pkgs.stdenv.hostPlatform.isDarwin then
                cns.overrideAttrs (old: {
                  nativeCheckInputs = old.nativeCheckInputs ++ [ pkgs.darwin.ps ];
                })
              else
                cns;
          };
        in
        {
          _module.args.pkgs = import inputs.nixpkgs {
            inherit system;
            config.allowUnfreePredicate = pkg: inputs.nixpkgs.lib.getName pkg == "claude-code";
          };
          packages = {
            inherit
              claude
              neovim
              tmux
              gh
              pi
              ;
          };
          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              self'.packages.tmux
              self'.packages.neovim
              self'.packages.claude
              self'.packages.pi

              # Shell
              bash

              # Dev utils
              git
              self'.packages.gh
              ripgrep
              fd
              fzf
              jq
              yq-go
              just
              tree
              doppler
            ];

            env.EDITOR = "nvim";
            env.VISUAL = "nvim";
          };
        };
    };
}

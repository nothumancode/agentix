{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixvim.url = "github:nix-community/nixvim";
    doppler.url = "github:thehumanworks/doppler-nix";
    doppler.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    inputs@{
      flake-parts,
      doppler,
      nixvim,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];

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
          ghWrapper = pkgs.writeShellApplication {
            name = "gh";
            runtimeInputs = [
              pkgs.gh
              pkgs.doppler
            ];
            text = ''
              set -eu
              exec doppler run \
                --only-secrets GH_TOKEN \
                --project vault \
                --config prd \
                -- \
                gh "$@"
            '';
          };
        in
        {
          packages = {
            inherit neovim tmux;
          };
          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              self'.packages.tmux
              self'.packages.neovim

              claudeWrapper

              # Shell
              bash

              # Dev utils
              git
              ghWrapper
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

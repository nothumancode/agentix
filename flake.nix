{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixvim.url = "github:nix-community/nixvim";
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
          inherit (pkgs) lib;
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
          pi = import ./modules/pi.nix { inherit pkgs wrap; };
          claude = import ./modules/claude.nix { inherit pkgs; };
        in
        {
          _module.args.pkgs = import inputs.nixpkgs {
            inherit system;
            config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkgs) [ "claude-code" ];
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

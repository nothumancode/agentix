{
  description = "A project using Agentix tools";

  inputs.agentix.url = "github:nothumancode/agentix";
  inputs.nixpkgs.follows = "agentix/nixpkgs";

  outputs =
    { agentix, nixpkgs, ... }:
    {
      # Running this project with `nix run . -- -V` starts only tmux.
      packages = builtins.mapAttrs (_: tools: { default = tools.tmux; }) agentix.packages;

      # Combine two configured Agentix tools with a project dependency.
      devShells = builtins.mapAttrs (
        system: tools:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = [
              tools.tmux
              tools.gh
              pkgs.jq
            ];
          };
        }
      ) agentix.packages;
    };
}

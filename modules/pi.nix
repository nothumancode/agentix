{ doppler, pkgs, ... }:

let
  dopplerLib = doppler.lib.mkLib { inherit pkgs; };
  piWrapper = dopplerLib.withSyncedFile {
    name = "pi";
    project = "agents";
    config = "pi";
    program = pkgs.pi-coding-agent;
    preset = "pi";
  };
in
{
  packages.pi = piWrapper;
}

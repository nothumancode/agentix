# No settings: return the original package. With settings: use Doppler when
# logged in, otherwise let the command use its own local login.
{
  pkgs,
  doppler ? pkgs.doppler,
}:
{
  package,
  project ? null,
  config ? null,
  secrets ? [ ],
  syncedFile ? null,
}:
let
  inherit (pkgs) lib;
  name = package.meta.mainProgram or (lib.getName package);
  cli = lib.getExe doppler;
  program = lib.getExe package;
  validSecret = key: builtins.isString key && builtins.match "[A-Za-z_][A-Za-z0-9_]*" key != null;
  # Only names and paths belong here. Secret values are fetched at runtime.
  fileConfig = pkgs.writeText "${name}-doppler.json" (
    builtins.toJSON (syncedFile // { inherit cli project config; })
  );
  child = [
    "${pkgs.coreutils}/bin/env"
    "-u"
    "DOPPLER_TOKEN"
  ]
  ++ lib.optionals (syncedFile != null) [
    "-u"
    syncedFile.secret
  ]
  ++ [ program ];
  command =
    lib.optionals (secrets != [ ]) [
      cli
      "run"
      "--project"
      project
      "--config"
      config
      "--only-secrets"
      (lib.concatStringsSep "," secrets)
      "--"
    ]
    ++ child;
  sync = lib.optionals (syncedFile != null) [
    (lib.getExe pkgs.python3)
    "-I"
    ./doppler-sync.py
    fileConfig
  ];
in
if secrets == [ ] && syncedFile == null then
  package
else
  assert lib.assertMsg (project != null && config != null) "Doppler requires a project and config";
  assert lib.assertMsg (builtins.all validSecret secrets) "Doppler requires individual secret names";
  assert lib.assertMsg (
    syncedFile == null
    || (
      validSecret syncedFile.secret
      && builtins.isString syncedFile.path
      && syncedFile.path != ""
      && lib.isInt (syncedFile.syncInterval or 30)
      && (syncedFile.syncInterval or 30) >= 0
    )
  ) "syncedFile requires a secret name, a path, and a nonnegative syncInterval";
  pkgs.writeShellApplication {
    inherit name;
    text = ''
      if [[ -z "''${DOPPLER_TOKEN:-}" && -z "$(${cli} configure get token --plain 2>/dev/null)" ]]; then
        exec ${lib.escapeShellArg program} "$@"
      fi
      exec ${lib.escapeShellArgs (sync ++ command)} "$@"
    '';
  }

{ pkgs, wrap }:
wrap {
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
}

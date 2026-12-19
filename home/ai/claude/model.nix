{
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (pkgs) writeShellScriptBin;
  inherit (lib) getExe;
  inherit (config) sops;

  claudeCodeBin = getExe pkgs.claude-code;

  claudeCodeWithToken = writeShellScriptBin "claude" ''
    export ANTHROPIC_AUTH_TOKEN="$(cat ${sops.secrets.deepseekKey.path} | xargs)"
    exec ${claudeCodeBin} "$@"
  '';
in {
  programs.claude-code = {
    package = claudeCodeWithToken;
    settings.env = {
      ANTHROPIC_BASE_URL = "https://api.deepseek.com/anthropic";
      ANTHROPIC_MODEL = "deepseek-flash[1m]";
      ANTHROPIC_DEFAULT_OPUS_MODEL = "deepseek-flash[1m]";
      ANTHROPIC_DEFAULT_SONNET_MODEL = "deepseek-flash[1m]";
      ANTHROPIC_DEFAULT_HAIKU_MODEL = "deepseek-flash";
      CLAUDE_CODE_SUBAGENT_MODEL = "deepseek-flash";
    };
  };
}

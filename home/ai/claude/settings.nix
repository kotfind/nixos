{...}: {
  programs.claude-code.settings = {
    alwaysThinkingEnabled = false;

    # suggested by DeepSeek
    autoCompactWindow = 786432;

    env = {
      CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
      CLAUDE_CODE_AUTO_MODE_SERVER = 0;

      # suggested by DeepSeek
      CLAUDE_CODE_EFFORT_LEVEL = "max";
    };
  };
}

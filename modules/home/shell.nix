# Terminal tools: bash, fzf, tmux, git, gh.
{ pkgs, ... }:
{
  home-manager.users.pj = {
    programs.bash.enable = true;

    programs.fzf.enableBashIntegration = true;
    programs.fzf.enable = true;

    programs.git = {
      enable = true;
      settings = {
        user.email = "pauldavidjacobson@gmail.com";
        user.name = "PJTheNoOne";
      };
    };

    # GitHub CLI; also registers itself as git's credential helper for github.com.
    programs.gh = {
      enable = true;
      gitCredentialHelper.enable = true;
    };

    programs.tmux = {
      enable = true;
      plugins = with pkgs; [
        tmuxPlugins.better-mouse-mode
      ];
    };
  };
}

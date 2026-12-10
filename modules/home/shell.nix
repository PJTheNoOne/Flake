# Terminal tools: bash, fzf, tmux, git.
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

    programs.tmux = {
      enable = true;
      plugins = with pkgs; [
        tmuxPlugins.better-mouse-mode
      ];
    };
  };
}

# Development: containers (docker/distrobox), nix-ld, VS Code, Claude Code,
# the pi coding agent (./pi.nix) and the fzv search tool.
{ pkgs, ... }:
{
  imports = [
    ./pi.nix
  ];

  # virtualisation.docker.enable = true;
  # users.users.pj.extraGroups = [ "docker" ];
  users.users.pj.extraGroups = [ "kvm" "libvirtd" "docker"];

  programs.nix-ld.enable = true;

  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc
    zlib
    openssl
    curl
    glib
  ];

  environment.systemPackages = [
    pkgs.distrobox
    (pkgs.callPackage ../../../packages/fzv/fzv.nix { })  # rg + fzf search, opens in vi
  ];

  virtualisation.containers.enable = true;
  virtualisation = {
    # podman = {
    #   enable = true;
    #   # Create a `docker` alias for podman, to use it as a drop-in replacement
    #   dockerCompat = true;
    #   # Required for containers under podman-compose to be able to talk to each other.
    #   defaultNetwork.settings.dns_enabled = true;
    # };
    docker = {
      enable = true;
    };
  };

  home-manager.users.pj = {
    home.packages = with pkgs; [
      docker-compose
      distrobox
      claude-code
      bubblewrap  # Claude Code's bash sandbox (sandbox.enabled in ~/.claude/settings.json)
      socat       # network proxy for that sandbox
      (callPackage ../../../packages/nix-ro/nix-ro.nix { })  # read-only nix for that sandbox
    ];
    programs.vscode = {
      enable = true;
#      profiles.default.userSettings = {
#        "docker.host" = "unix:///run/podman/podman.sock";
#      };
    };

    xdg.configFile."containers/registries.conf".text = ''
      [registries.search]
      registries = ['docker.io']
    '';
  };
}

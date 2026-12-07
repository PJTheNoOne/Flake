{ inputs, config, lib, nixpkgs, pkgs, pkgs-stable, ... }: {

  services.displayManager.ly.enable = true;
  services.displayManager.ly.package = pkgs.ly;
  services.displayManager.ly.settings = {
    animation = "matrix";
    auth_fails = 3;
    bigclock = "en";
    bigclock_12hr = false;
    bigclock_seconds = true;
  };

  #services.fprintd.enable = true;

  

  #security.pam.services = {
    #ly.fprintAuth = true;
    #ly.rules.auth.fprintd.order = config.security.pam.services.ly.rules.auth.login.order + 75;
    #ly.rules.auth.fprintd.control ="sufficient";
    #hyprlock.rules.auth.fprintd.order = config.security.pam.services.hyprlock.rules.auth.unix.order + 75;
    #sudo.rules.auth.fprintd.order = config.security.pam.services.sudo.rules.auth.unix.order + 75;
    #hyprlock.rules.auth.fprintd.settings.timeout = 3;
    #sudo.rules.auth.fprintd.settings.timeout = 3;
    #ly.rules.auth.fprintd.settings.timeout = 3;

  #};

  programs.niri = with nixpkgs; {
    enable = true;
  };

  # NixOS gives user services a Nix-store TZDIR, which niri passes on to every
  # app it launches. Flatpak only recognises /etc/localtime when it points
  # inside $TZDIR, and /etc/localtime points into /etc/zoneinfo, so Flatpak
  # apps fall back to UTC. Match the TZDIR set in /etc/set-environment.
  systemd.user.services.niri.environment.TZDIR = lib.mkForce "/etc/zoneinfo";

  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;
  };

  home-manager.users.pj = {config, ...}: {
    home.file.".config/niri/config.kdl".source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix/common/niri/config.kdl";
    #home.file.".config/niri/config.kdl".source = ./config.kdl;
    home.file.".config/hypr/hypridle.conf".source = ./hypridle.conf;
    #home.file.".config/ghostty/config".source = ./config;
    home.packages = with pkgs; [
      nirimod
      # niri
      wireplumber
      playerctl
      brightnessctl
      #swaylock
      mako

      xdg-desktop-portal-gtk
      xdg-desktop-portal-gnome

      awww
      waybar
      xwayland
      xwayland-satellite
      nautilus

      wl-clipboard

      # Fuzzel window switcher: search open windows and focus the selected one
      (writeShellApplication {
        name = "niri-window-switch";
        runtimeInputs = [ fuzzel jq ];
        inheritPath = true; # use the session's niri binary
        text = ''
          windows="$(niri msg -j windows)"

          # Each entry: "app_id: title", with the app_id as the fuzzel icon
          if ! index="$(
            jq -r '.[] | "\(.app_id // "unknown"): \(.title // "")\u0000icon\u001f\(.app_id // "")"' <<<"$windows" |
              fuzzel --dmenu --index --prompt="Window: "
          )"; then
            exit 0
          fi

          [[ -z "$index" || "$index" -lt 0 ]] && exit 0

          id="$(jq -r --argjson i "$index" '.[$i].id' <<<"$windows")"
          niri msg action focus-window --id "$id"
        '';
      })
    ];

    programs.fuzzel = {
      enable = true;
      settings.main.include = "/home/pj/.config/fuzzel/theme-switcher.ini";
    };

    programs.ghostty = {
      enable = true;
      settings = {
        term = "xterm-256color";
        font-family = "Protomolecule";
        font-size = 12;
        adjust-cell-width = "-6%";
        font-style-bold = "wght=600";
        config-file = "?/home/pj/.config/ghostty/theme-switcher.conf";
      };
      enableBashIntegration = true;
      settings = {
        theme = "Abernathy";
        background-opacity = "0.95";
      };
    };
  };

  
  xdg.portal = {
    enable = true;
    xdgOpenUsePortal = true;
  };

  programs.hyprlock.enable = true;

  services.hypridle = { 
    enable = true;
  };

  services.xserver.enable = true;
  services.gnome.gnome-keyring.enable = true;
  programs.nautilus-open-any-terminal.enable = true;
}

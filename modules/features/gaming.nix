# Gaming: Steam, LACT GPU control, SteamVR/OpenXR, Beat Saber mod manager.
{ pkgs, lib, config, ... }:
let
  # steam-run built from the same FHS env as Steam (so it gets extraPackages too).
  steamRun = config.programs.steam.package.run;
in
{
  boot.extraModprobeConfig = ''
    options cfg80211 ieee80211_regdom=DE
  '';

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  services.lact.enable = true;

  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    # On Wayland Steam can only capture the desktop (SteamVR/Steam Frame desktop
    # view, Remote Play) through PipeWire, which it only uses with -pipewire.
    # Without it the headset's desktop view is a green screen.
    package = pkgs.steam.override { extraArgs = "-pipewire"; };
    # tf2vr-linux's installer checks for gnutls when running Proton outside Steam.
    extraPackages = with pkgs; [ gnutls ];
  };

  # Titanfall 2 VR (tf2vr-linux): its install.sh and tf2vr launcher run Proton
  # outside Steam, so run both through `steam-run`.
  environment.systemPackages = with pkgs; [
    steamRun
    # Steam launch options for Titanfall 2 VR: /run/current-system/sw/bin/tf2vr-steam %command%
    (pkgs.callPackage ../../packages/tf2vr-steam/tf2vr-steam.nix { })
    python3
    cabextract
    curl
  ];

  home-manager.users.pj = { config, ... }: {
    xdg.configFile."openxr/1/active_runtime.json".text = ''
      {
        "file_format_version": "1.0.0",
        "runtime": {
          "VALVE_runtime_is_steamvr": true,
          "library_path": "${config.home.homeDirectory}/.local/share/Steam/steamapps/common/SteamVR/bin/linux64/vrclient.so",
          "name": "SteamVR"
        }
      }
    '';
    # The installer's own tf2vr.desktop runs the launcher without steam-run,
    # which fails on NixOS; this entry wraps it.
    xdg.desktopEntries.tf2vr-nixos = {
      name = "Titanfall 2 VR";
      comment = "Titanfall 2 VR mod, launched through steam-run";
      exec = "${steamRun}/bin/steam-run ${config.home.homeDirectory}/.local/bin/tf2vr";
      terminal = false;
      categories = [ "Game" ];
    };

    home.packages = with pkgs; [
#      steam
#      steam-run
      bs-manager
    ];
  };
}

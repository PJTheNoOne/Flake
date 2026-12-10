# Networking: NetworkManager, Tailscale, LocalSend.
{ ... }:
{
  # https://nixos.wiki/wiki/Tailscale
  services.tailscale.enable = true;
  services.tailscale.useRoutingFeatures = "both";

  #networking.nameservers = [ "100.100.100.100" "8.8.8.8" "1.1.1.1" ];
  networking.search = [ "end-ulmer.ts.net" ];
  networking.networkmanager.enable = true;

  programs.localsend = {
    enable = true;
    openFirewall = true;
  };
}

# Login screen (ly) and the keyring that unlocks with it.
{ pkgs, ... }:
{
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

  services.gnome.gnome-keyring.enable = true;
}

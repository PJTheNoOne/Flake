# Small system-wide settings.
{ ... }:
{
  environment.variables.EDITOR = "nvim";

  security.sudo.extraConfig = ''
    Defaults insults
  '';
}

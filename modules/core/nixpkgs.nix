# Package sets: allow unfree packages, and make `pkgs-stable`
# (nixos-25.11) available to every module as a function argument.
{ inputs, ... }:
{
  nixpkgs.config.allowUnfree = true;
  _module.args.pkgs-stable = import inputs.nixpkgs-stable {
    system = "x86_64-linux";
    config.allowUnfree = true;
  };
}

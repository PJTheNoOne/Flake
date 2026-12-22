# Swap file, sized for hibernation.
#
# NixOS creates the file at boot if it's missing (or the size changed) and
# turns it on. Hibernation then works with no resume= or resume_offset
# settings: the initrd is systemd's, and on hibernate systemd writes where the
# image is (device and offset in the file) to the HibernateLocation EFI
# variable, which the initrd reads on the next boot. That needs UEFI, which
# every host here boots with.
#
# The file has to hold everything in RAM that's in use when you hibernate, so
# the default matches a 32 GiB machine. A host with more RAM can raise it in
# its extend.nix:   system.swapfile.size = 64 * 1024;   # MiB
{ config, lib, ... }:
let
  cfg = config.system.swapfile;
in
{
  options.system.swapfile = {
    enable = lib.mkEnableOption "a swap file big enough to hibernate" // { default = true; };

    size = lib.mkOption {
      type = lib.types.ints.positive;
      default = 32 * 1024;
      description = "Swap file size in MiB.";
    };

    path = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/swapfile";
      description = "Where the swap file lives. It must be on a disk the initrd can open.";
    };
  };

  config = lib.mkIf cfg.enable {
    swapDevices = [{
      device = cfg.path;
      inherit (cfg) size;
      # No randomEncryption: a randomly keyed swap can't be resumed from.
      # (On an encrypted root, like commandblock's LUKS, the file is encrypted
      # anyway.)
    }];
  };
}

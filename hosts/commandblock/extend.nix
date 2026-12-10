{ pkgs, lib, ... }:{

  networking.hostName = lib.mkForce "commandblock";
  # Enable usbmuxd service
  services.usbmuxd = {
    enable = true;
    package = pkgs.usbmuxd2;  # usbmuxd2 is generally better
  };

  # Add libimobiledevice tools if you want to actually do anything useful
  environment.systemPackages = with pkgs; [
    libimobiledevice
    ifuse  # if you want to mount the filesystem
    usbutils

    # Intel GPU OpenCL tools (moved here from art.nix)
    intel-compute-runtime
    ocl-icd
    clinfo
  ];

  # Your user needs to be in the right group
  users.users.pj.extraGroups = [ "usbmux" ];

  # --- Intel GPU (moved here from art.nix, where it was wrapped in a
  # --- "hostName == commandblock" check). OpenCL + video acceleration.
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-compute-runtime
      intel-media-driver
      intel-vaapi-driver
      vpl-gpu-rt
    ];
    extraPackages32 = with pkgs; [
      driversi686Linux.intel-media-driver
      driversi686Linux.intel-vaapi-driver
    ];
  };

  # --- Local LLM (moved here from dev.nix, where it was wrapped in a
  # --- "hostName == commandblock" check).
  services.local-llm.contextSize = 32768;
}

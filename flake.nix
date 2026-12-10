{
  description = "Flake";

  inputs = {
    niri.url = "github:YaLTer/niri";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-25.11";
    home-manager = { url = "github:nix-community/home-manager"; inputs.nixpkgs.follows = "nixpkgs"; };
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    ghostty.url = "github:ghostty-org/ghostty";
    nixCats.url = "github:BirdeeHub/nixCats-nvim";
    nirimod.url = "github:srinivasr/nirimod";
  };

  # Every host is described by hosts/<name>/configuration.nix.
  # That file picks which modules (core, home, desktop, features) the host gets.
  # `inputs` is passed to every module so they can use the flake inputs above.
  outputs = { self, nixpkgs, ... }@inputs:
  {
    nixosConfigurations.craftingtable = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = { inherit inputs; };
      modules = [ ./hosts/craftingtable/configuration.nix ];
    };

    nixosConfigurations.commandblock = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = { inherit inputs; };
      modules = [ ./hosts/commandblock/configuration.nix ];
    };
  };
}

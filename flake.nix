{
  description = "Basalt, the Blackwell-only local LLM engine, packaged for NixOS: its release build and a services.basalt module.";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      # CUDA is unfree.
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
    in
    {
      packages.${system} = {
        basalt = pkgs.callPackage ./package.nix { };
        default = self.packages.${system}.basalt;
      };

      # The module builds the package from the host's own nixpkgs.
      nixosModules = {
        basalt = ./module.nix;
        default = self.nixosModules.basalt;
      };
    };
}

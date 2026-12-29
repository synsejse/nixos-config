{
  description = "NixOS host configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    ardia = {
      url = "github:ardia-browser/ardia?dir=packaging/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mocktail = {
      url = "github:komaruworld/mocktail/1.0.5";
      flake = false;
    };
    t3-discord = {
      url = "github:synsejse/t3-discord";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      updateSystem = pkgs.writeShellApplication {
        name = "update-system";
        runtimeInputs = [
          pkgs.git
          pkgs.nix
          pkgs.nix-update
          pkgs.python3
        ];
        text = ''
          exec python3 ${./scripts/update.py} "$@"
        '';
      };
    in
    {
      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt-tree;

      packages.${system} = {
        inherit (self.nixosConfigurations.nixos.pkgs)
          t3code
          mocktail-vr
          pangolin-client
          ;
      };
      apps.${system} = {
        update = {
          type = "app";
          program = "${updateSystem}/bin/update-system";
          meta.description = "Update all inputs and custom packages, then build the system";
        };
      };

      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/nixos
          inputs.spicetify-nix.nixosModules.default
          inputs.t3-discord.nixosModules.default
        ];
      };
    };
}

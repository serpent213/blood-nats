{
  description = "Pure-Blood NATS Core, JetStream, and Key-Value Store client";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    blood-nix = {
      url = "github:grisetio/blood-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      blood-nix,
    }:
    let
      inherit (nixpkgs) lib;
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f system nixpkgs.legacyPackages.${system});

      bloodSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./package.blood
          ./package.lock
          ./src
        ];
      };
    in
    {
      packages = forAllSystems (
        system: pkgs:
        let
          bloodLib = blood-nix.lib.${system};
          nats = bloodLib.buildBloodPackage {
            pname = "nats";
            version = "0.1.4";
            src = bloodSrc;
            emit = "source";
            doCheck = true;
            doLint = true;
          };
        in
        {
          inherit nats;
          default = nats;
        }
      );

      checks = forAllSystems (system: _pkgs: {
        nats = self.packages.${system}.nats;
      });

      devShells = forAllSystems (
        system: pkgs: {
          default = blood-nix.lib.${system}.mkDevShell {
            src = ./.;
            packages = [
              pkgs.nats-server
              pkgs.natscli
            ];
          };
        }
      );
    };
}

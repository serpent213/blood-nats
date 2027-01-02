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
            version = "0.1.6";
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
              (pkgs.writeShellApplication {
                name = "test-live";
                runtimeInputs = [ pkgs.jq ];
                text = ''
                  tmp="$(mktemp -d)"
                  nats-server -a 127.0.0.1 -p -1 -js -sd "$tmp/store" --ports_file_dir "$tmp" >"$tmp/server.log" 2>&1 &
                  broker=$!
                  cleanup() {
                    kill "$broker" 2>/dev/null || true
                    wait "$broker" || true
                    rm -rf "$tmp"
                  }
                  trap cleanup EXIT

                  ports="$tmp/nats-server_$broker.ports"
                  for ((i = 0; i < 100; i++)); do
                    [[ -s "$ports" ]] && break
                    kill -0 "$broker" 2>/dev/null || break
                    sleep 0.05
                  done
                  if ! NATS_URL="$(jq -er '.nats[0]' "$ports")"; then
                    cat "$tmp/server.log" >&2
                    exit 1
                  fi
                  export NATS_URL
                  NATS_LIVE_TEST=1 BLOOD_NO_VERDICT_CACHE=1 blood test
                '';
              })
              (pkgs.writeShellApplication {
                name = "precommit";
                text = ''
                  nix flake check --print-build-logs
                  test-live
                '';
              })
            ];
          };
        }
      );
    };
}

# Workspace Cargo (crates/) compilé avec crane : paquets, vérifications et shell de dev.
{ inputs, pkgs }:
let
  craneLib = inputs.crane.mkLib pkgs;
  src = craneLib.cleanCargoSource ../.;
  commonArgs = {
    inherit src;
    strictDeps = true;
  };
  # Dépendances compilées une fois et réutilisées par toutes les vérifications
  cargoArtifacts = craneLib.buildDepsOnly commonArgs;
in
rec {
  packages = {
    # CLI `vabyz` et démon `vabyz-fleetd` (jalon 5), compilés ensemble
    vabyz = craneLib.buildPackage (
      commonArgs
      // {
        inherit cargoArtifacts;
        pname = "vabyz";
        # Les tests sont lancés par checks.cargo-test
        doCheck = false;
        meta = {
          description = "CLI et démon du parc vabyzOS";
          mainProgram = "vabyz";
        };
      }
    );
    default = packages.vabyz;
  };

  checks = {
    cargo-test = craneLib.cargoTest (commonArgs // { inherit cargoArtifacts; });
    cargo-clippy = craneLib.cargoClippy (
      commonArgs
      // {
        inherit cargoArtifacts;
        cargoClippyExtraArgs = "--all-targets -- --deny warnings";
      }
    );
    cargo-fmt = craneLib.cargoFmt { inherit src; };
  };

  devShell = craneLib.devShell {
    packages = with pkgs; [
      rust-analyzer
      nixfmt
      nixd
    ];
  };
}

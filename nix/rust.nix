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
{
  packages = {
    # Rien d'exécutable pour l'instant : vabyz-core est une bibliothèque.
    # vabyz-sysd, vabyz-fleetd, vabyz-shell… s'ajouteront ici.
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

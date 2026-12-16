# Fonctionnalités à la carte : un fichier = une option vabyz.features.<nom>.enable.
# La première ligne « # desc: » de chaque fichier est affichée par install.sh.
# Les rôles (modules/roles/) en activent une partie par défaut ; hosts/<nom>/settings.nix
# (champ `features`) ajoute les autres.
{ lib, ... }:
let
  files = lib.filterAttrs (
    name: type: type == "regular" && lib.hasSuffix ".nix" name && name != "default.nix"
  ) (builtins.readDir ./.);
in
{
  imports = map (name: ./${name}) (builtins.attrNames files);
}

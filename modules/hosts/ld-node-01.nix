{ inputs, config, ... }: let
  inventory = import ../../machines/inventory.nix;
  machine = inventory.ld-node-01;
  flakeConfig = config;
in {
  flake.modules.darwin.ld-node-01 = { pkgs, ... }: {
    networking.hostName = "ld-node-01";
    system.primaryUser = "admin";
  };
}

{ inputs, config, ... }: let
  inventory = import ../../machines/inventory.nix;
  machine = inventory.ld-node-01;
in {
  flake.modules.darwin.ld-node-01 = { pkgs, ... }: {
    imports = [
      ../../machines/ld-node-01/d33tor-user.nix
      config.flake.modules.darwin.home-manager
    ];

    programs.zsh.enable = true;
    networking.hostName = "ld-node-01";
    system = {
      primaryUser = "admin";
      stateVersion = 7;
    };
    users.users.admin = {
      home = "/Users/admin";
      shell = pkgs.zsh;
    };
    nixpkgs.hostPlatform = machine.system;

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "hm-backup";
      extraSpecialArgs = { inherit inputs; };

      users.admin = {
        home.stateVersion = "26.11";
        imports = [
          config.flake.modules.homeManager.zsh
          config.flake.modules.homeManager.nvim-lean
        ];
      };
      
      users.d33tor = {
        home.stateVersion = "26.11";
        imports = [
          config.flake.modules.homeManager.zsh
        ];
      };
    };
  };

  flake.darwinConfigurations.ld-node-01 = inputs.nix-darwin.lib.darwinSystem {
    specialArgs = { inherit inputs; };
    modules = [
      config.flake.modules.darwin.ld-node-01
    ];
  };
}

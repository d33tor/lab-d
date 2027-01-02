{ inputs, config, ... }: let
  utils = inputs.nixCats.utils;

  mkPackage = extraCategories: { pkgs, ... }: {
    settings = {
      aliases = [ "vim" "nvim" "vi" ];
    };

    categories = {
      core = true;
    } // extraCategories;
  };
in {
  flake.modules.homeManager.nvim-base = {
    imports = [ inputs.nixCats.homeModule ];

    nixCats = {
      enable = true;
      luaPath = ./.;

      addOverlays = [ (utils.standardPluginOverlay inputs) ];

      categoryDefinitions.replace = { pkgs, ... }: {
        startupPlugins = {
          core = with pkgs.vimPlugins; [
            gruber-darker-nvim
            oil-nvim
            lze
          ];
        };

        optionalPlugins = {
          core = with pkgs.vimPlugins; [
            telescope-nvim
          ];
        };

        lspsAndRuntimeDeps = {
          tools = with pkgs; [
            ripgrep
            fd
          ];
        };
      };

      packageDefinitions.replace = {
        labdNvimLean = mkPackage {};
        labdNvimFull = mkPackage {};
      };
    };
  };

  flake.modules.homeManager.nvim-lean = {
    imports = [
      config.flake.modules.homeManager.nvim-base
    ];
    nixCats.packageNames = [ "labdNvimLean" ];
  };

  flake.modules.homeManager.nvim-full = {
    imports = [
      config.flake.modules.homeManager.nvim-base
    ];
    nixCats.packageNames = [ "labdNvimFull" ];
  };
}

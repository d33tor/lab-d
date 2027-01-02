{ inputs, ... }: let
  utils = inputs.nixCats.utils;
in {
  flake.modules.homeManager.nvim-lean = {
    imports = [
      inputs.nixCats.homeModule
    ];

    config = {
      nixCats = {
        enable = true;
        packageNames = [ "labdNvim" ];
        luaPath = ./.;
        addOverlays = [
          (utils.standardPluginOverlay inputs)
        ];

        categoryDefinitions.replace = { pkgs, ... }: {
          startupPlugins = {
            colorschemes = with pkgs.vimPlugins; [
              gruber-darker-nvim
            ];

            navigation-startup = with pkgs.vimPlugins; [
              oil-nvim
            ];
          };
        };
        packageDefinitions.replace = {
          labdNvim = { pkgs, ... }: {
            settings = {
              aliases = [ "vim" "nvim" "vi" ];
            };
            categories = {
              colorschemes = true;
              navigation-startup = true;
            };
          };
        };
      };
    };
  };
}

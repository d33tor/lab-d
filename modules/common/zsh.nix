{
  flake.modules.homeManager.zsh = { pkgs, osConfig, ... }: {
    home.packages = with pkgs; [
      pure-prompt
    ];
   
    programs.zsh = {
      enable = true;
      enableCompletion = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;
     
      history = {
        size = 10000;
        save = 10000;
        ignoreDups = true;
      };
    
      shellAliases = {
        gs = "git status";
      };
    };
  };
}

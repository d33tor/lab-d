{ pkgs, ... }: {
  users.knownUsers = [ "d33tor" ];
  
  users.users.d33tor = {
    uid = 502;
    description = "User facing account for ld-node-01";
    home = "/Users/d33tor";
    createHome = true;
    isHidden = false;
    shell = pkgs.zsh;
  };
}

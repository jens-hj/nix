{
  config,
  lib,
  ...
}: {
  options.desktop.luciole.enable = lib.mkEnableOption "system support for the Luciole file manager";

  config = lib.mkIf config.desktop.luciole.enable {
    # Luciole's trash and remote locations (sftp, smb, WebDAV) go through GVfs,
    # which none of the upstream modules enable.
    services.gvfs.enable = true;

    nix.settings = {
      extra-substituters = ["https://noctalia.cachix.org"];
      extra-trusted-public-keys = ["noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="];
    };
  };
}

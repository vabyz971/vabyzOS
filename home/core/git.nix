{ osConfig, ... }:
{
  programs.git = {
    enable = true;
    settings.user.name = osConfig.vabyz.user.gitName;
    settings.user.email = osConfig.vabyz.user.gitEmail;
  };
}

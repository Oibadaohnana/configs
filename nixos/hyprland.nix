{ config, pkgs, ... }:

{
  programs.hyprland.enable = true;
  programs.hyprland.withUWSM = false;

  xdg.portal = {
      enable = true;
      extraPortals = [
        pkgs.xdg-desktop-portal-gtk
      ];
    };

  environment.systemPackages = with pkgs; [
    hyprlock
    hypridle
    wlogout
    hyprpaper
    rofi
    waybar
    mako
    grim
    slurp
    wlsunset
    brightnessctl
    cliphist
    wdisplays
    playerctl
    libnotify
    pulseaudio
    kdePackages.kwallet
  ];

  security.pam.services.login.kwallet.enable = true;

  systemd.user.services.hyprland-kwallet-pam = {
    description = "Unlock kwallet from pam credentials";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    unitConfig.ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
    serviceConfig = {
      ExecStart = "${pkgs.kdePackages.kwallet-pam}/libexec/pam_kwallet_init";
      Type = "simple";
      Restart = "no";
    };
  };
}

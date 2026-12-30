{ config, lib, pkgs, ... }:

{
  # GDM instead of SDDM: SDDM's wayland greeter runs under a bare weston kiosk
  # shell, which draws no cursor because libwayland-cursor only looks in
  # /usr/share/icons and friends -- paths that don't exist on NixOS. GDM's
  # greeter is mutter, which resolves its own cursor theme and handles the
  # touchpad through libinput directly.
  services.displayManager.gdm.enable = true;
  services.displayManager.defaultSession = "hyprland";
  # Enable experimental features (optional)
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  services.xserver.videoDrivers = ["amdgpu"];

  nixpkgs.config.allowUnfree = true;

  services.power-profiles-daemon.enable = true;
	  
    services.logind.settings = {
      Login = {
        IdleAction = "ignore";
        IdleActionSec = "0";
      };
    };
  services.upower.enable = true;
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    # compinit moved into configs/zshrc so it can run cached (-C). This only
    # drops the /etc/zshrc call -- enableCompletion still links share/zsh and
    # pulls nix-zsh-completions, so fpath is unchanged.
    enableGlobalCompInit = false;
    # prompt suse costs ~7ms and configs/zshrc overrides PROMPT right after.
    promptInit = "";
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;
    shellAliases = {
      ll = "ls -l";
      edit = "sudo -e";
      update = "sudo nixos-rebuild switch --flake /home/benji/nixcfg/nixos";
      # Record whatever is playing on the default sink to ~/Music as mp3;
      # press q to stop. Timestamped so repeat runs don't overwrite.
      record-desktop = "ffmpeg -f pulse -i \"$(pactl get-default-sink).monitor\" -c:a libmp3lame -b:a 192k ~/Music/rec-$(date +%F_%H%M).mp3";
    };

    histSize = 10000;
    histFile = "$HOME/.zsh_history";
    setOptions = [
      "HIST_IGNORE_ALL_DUPS"
    ];
  };

  # Per-directory dev shells: a repo with an .envrc (`use flake`) gets its
  # toolchain on PATH on cd, so cargo/node in ~/projects/bims2 work without
  # `nix-shell --run`. nix-direnv (on by default) caches the shell so the cd
  # is instant after the first time; the zsh hook goes into /etc/zshrc.
  programs.direnv = {
    enable = true;
    silent = true;
  };

  # Enable GameMode daemon + CLI wrapper for Steam launch options.
  programs.gamemode = {
    enable = true;
    settings.general.renice = 10;
    settings.cpu.pin_cores = "no";
  };
  programs.steam.enable = true;

  # GParted alternative; module also registers kpmcore polkit helper.
  programs.partition-manager.enable = true;

  # Polkit auth agent -- Hyprland starts none, so privileged prompts fail.
  systemd.packages = [ pkgs.hyprpolkitagent ];
  systemd.user.services.hyprpolkitagent.wantedBy = [ "graphical-session.target" ];
  
  # 8787 bobby-dangling, 8080 bank-bobbery's dev server (`just host` or
  # ./run.sh in ~/projects/bankbobbery). That game serves the page and the
  # WebSocket off one port, so this single line is the whole of what LAN
  # guests need: they open http://<this box>:8080/, type the four-character
  # room code the host reads out, and they are in.
  #
  # Laptop only. The deployed box opens its own port in
  # nixos/server/games/bank-bobbery.nix, which uses 8789.
  networking.firewall.allowedTCPPorts = [ 8787 8080 ];

  # Vimium blocked: "blocked" also uninstalls the old force-installed copy.
  programs.firefox = {
    enable = true;
    policies.ExtensionSettings."{d7742d87-e61d-4b78-b8a1-b469842139fa}" = {
      installation_mode = "blocked";
    };
  };

  # System packages
  environment.systemPackages = with pkgs; [
    # Editing the server's encrypted secrets -- `sops nixos/server/secrets/*.yaml`
    # from the nixcfg repo. age is what sops encrypts with here, and ssh-to-age
    # converts a box's SSH host key into a recipient (see nixcfg/.sops.yaml).
    sops
    age
    ssh-to-age
    adwaita-icon-theme
    # Terminal editor. Nano-style keys (ctrl+s save, ctrl+q quit, ctrl+z undo)
    # but with syntax highlighting and mouse support. Set as EDITOR below.
    micro
    kdePackages.dolphin
    kdePackages.kcalc
    kdePackages.kcharselect
    # What QT_QPA_PLATFORMTHEME = "kde" above actually loads. plasma.nix pulls
    # these in on benji-framework via plasma6, but benji-desktop imports
    # dolphin without Plasma, so name them here to keep both hosts readable.
    kdePackages.plasma-integration
    kdePackages.breeze
    wayland-utils
    wl-clipboard
    git
    spotify
    telegram-desktop
    (mpv.override {
      scripts = [ mpvScripts.sponsorblock ];
      extraMakeWrapperArgs = [
        "--add-flags" "--include=${writeText "mpv-youtube.conf" ''
          cache=yes
          demuxer-max-bytes=1GiB
          demuxer-max-back-bytes=256MiB
          demuxer-readahead-secs=600
          ytdl-format=bestvideo[height<=?1440]+bestaudio/best
        ''}"
        "--add-flags" "--include=${writeText "mpv-images.conf" ''
          [image]
          profile-cond=get("current-tracks/video/image", false) and not get("current-tracks/video/albumart", false)
          profile-restore=copy
          pause=yes
          image-display-duration=inf
        ''}"
      ];
    })
    vlc
    libreoffice
    mumble
    beyond-all-reason
    # Discord's keybinds (its own F9 mute) come from a native module that
    # only hooks X11 input, so under native Wayland (NIXOS_OZONE_WL below)
    # they never fire, focused or not. Force it onto XWayland instead --
    # Chromium takes the last --ozone-platform, and this one lands after the
    # wrapper's wayland flags. hyprland.lua's F9 `pass` bind then reaches the
    # hotkey even while Discord is unfocused.
    (discord.override { commandLineArgs = "--ozone-platform=x11"; })
    thunderbird
    (symlinkJoin {
      name = "signal-desktop";
      paths = [ signal-desktop ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/signal-desktop --add-flags "--password-store=kwallet6"
      '';
    })
    kitty
    btop
    obs-studio
    nextcloud-client
    numbat
    pavucontrol
    gamemode
    mangohud
    hplip
    unrar
    claude-code
    python3
    # The overview app of scripts/agents.sh (`agents ui`): nixos/pkgs/agents-ui.
    (callPackage ./pkgs/agents-ui/package.nix { })
    reaper
    p7zip
    qpwgraph
    kdePackages.kdenlive
    ffmpeg
    unzip
    freemind
  ];

  # Open images in umpv. umpv.desktop doesn't list image types in MimeType=,
  # so register the association too, or KDE (Dolphin) won't offer it.
  # ~/.config/mimeapps.list still wins per type if it names something else.
  xdg.mime = let
    images = map (t: "image/${t}") [
      "jpeg" "png" "gif" "webp" "bmp" "tiff" "avif" "heic" "heif" "jxl"
    ];
    audio = map (t: "audio/${t}") [
      "mpeg" "mp3" "x-mp3" "flac" "x-flac" "ogg" "x-vorbis+ogg" "opus"
      "wav" "x-wav" "aac" "mp4" "x-m4a" "x-aiff" "x-ms-wma" "webm"
      "x-matroska" "x-ape" "x-wavpack" "midi" "x-mpegurl" "x-scpls"
    ];
    umpv = lib.genAttrs images (_: "umpv.desktop");
  in {
    defaultApplications = umpv // lib.genAttrs audio (_: "umpv.desktop");
    addedAssociations = umpv;
  };

  programs.appimage = {
  enable = true;
  binfmt = true;
  };

  # Enable external storage, SD cards, and phone support
  services.gvfs.enable = true;
  services.udisks2.enable = true;
  services.usbmuxd.enable = true;

  # Audio configuration: PipeWire + WirePlumber
  services.pulseaudio.enable = false;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
  services.pipewire.wireplumber.enable = true;

  # Enable bluetooth
  services.blueman.enable = true;
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  hardware.bluetooth.settings = {
    General.Experimental = true;
    # re-pair reset speakers without a confirm prompt
    General.JustWorksRepairing = "always";
    Policy.AutoEnable = true;
  };

  # Auto-trust paired devices. Untrusted -> bluetoothd asks an agent to
  # authorize every service connect; pairing via bluetoothctl never sets it.
  # bluez has no auto-trust setting, hence the watcher.
  systemd.services.bluetooth-auto-trust = {
    description = "Trust paired Bluetooth devices";
    after = [ "bluetooth.service" ];
    bindsTo = [ "bluetooth.service" ];
    wantedBy = [ "bluetooth.target" ];
    path = [ pkgs.bluez pkgs.dbus pkgs.gawk pkgs.gnugrep ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 5;
    };
    script = ''
      trust_all() {
        bluetoothctl devices Paired | awk '{print $2}' | while read -r mac; do
          bluetoothctl info "$mac" | grep -q "Trusted: yes" || bluetoothctl trust "$mac"
        done
      }
      trust_all
      dbus-monitor --system \
        "type='signal',interface='org.freedesktop.DBus.ObjectManager',member='InterfacesAdded'" \
        "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.bluez.Device1'" \
      | while read -r line; do
          case "$line" in
            *InterfacesAdded*|*Paired*) trust_all ;;
          esac
        done
    '';
  };

  # Keep Bluetooth headsets pinned to A2DP (AAC/SBC-XQ, stereo 48kHz).
  # Classic Bluetooth can't do A2DP playback and the mic at once, so any app
  # that opens the headset mic drags the card onto HSP/HFP -- mono 16kHz.
  # Dota 2 (SDL) grabs the default source at launch even with voice chat unused,
  # which is what was wrecking game audio. Trade-off: the headset mic no longer
  # works system-wide. Re-enable it for a call with:
  #   wpctl set-profile <card-id> headset-head-unit
  services.pipewire.wireplumber.extraConfig."51-bluez-no-autoswitch" = {
    "wireplumber.settings" = {
      "bluetooth.autoswitch-to-headset-profile" = false;
    };
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "wayland";
    XCURSOR_THEME = "Adwaita";
    XCURSOR_SIZE = "24";
    # Under Hyprland there is no Plasma session to hand Qt apps a color scheme,
    # so Dolphin and friends fall back to Qt's built-in light palette: black
    # text on the dark Breeze scheme already sitting in ~/.config/kdeglobals,
    # which is unreadable. Pointing Qt at the KDE platform theme
    # (plasma-integration) makes it read kdeglobals again.
    QT_QPA_PLATFORMTHEME = "kde";
    # What git, systemctl edit, crontab and friends open. VISUAL as well as
    # EDITOR: tools that distinguish them treat VISUAL as the full-screen one,
    # and falling back to a line editor here would be a downgrade.
    EDITOR = "micro";
    VISUAL = "micro";
    # micro forces tcell down to 256 colours unless this is set, which would
    # flatten the gruvbox-dark-hard scheme's RGB into near-identical greys.
    MICRO_TRUECOLOR = "1";
  };
  xdg.portal.enable = true;

  # Same family of problem as QT_QPA_PLATFORMTHEME above: a KDE app in a session
  # that isn't Plasma. Without this file KDE's application index comes out empty
  # and Dolphin cannot open anything by double-click -- the file itself explains
  # the mechanism. It goes through environment.etc rather than symlinks.sh
  # because only XDG_CONFIG_DIRS entries are searched for the base menu, and
  # /etc/xdg is the writable-by-Nix one of those.
  environment.etc."xdg/menus/applications.menu".source =
    ../configs/menus/applications.menu;

  # System basics
  time.timeZone = "Europe/Berlin";
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "de_DE.UTF-8";
    LC_IDENTIFICATION = "de_DE.UTF-8";
    LC_MEASUREMENT = "de_DE.UTF-8";
    LC_MONETARY = "de_DE.UTF-8";
    LC_NAME = "de_DE.UTF-8";
    LC_NUMERIC = "de_DE.UTF-8";
    LC_PAPER = "de_DE.UTF-8";
    LC_TELEPHONE = "de_DE.UTF-8";
    LC_TIME = "de_DE.UTF-8";
  };
  console.keyMap = "de";

  services.printing = {
  enable = true;
  drivers = [ pkgs.hplip ];
  # off: implicitclass auto-queues stalled jobs; CUPS temp queues + manual lpadmin instead
  browsed.enable = false;
};

services.avahi = {
  enable = true;
  nssmdns4 = true;
  openFirewall = true;
};

  networking.networkmanager.enable = true;

  # Disable WiFi powersave: the MT7922 sleeps between packets, which adds
  # ~3ms latency and 4x jitter (measured 1.9ms/1.3 awake vs 5.2ms/5.2 asleep).
  # NM's own default enables it, so this must be set explicitly.
  networking.networkmanager.wifi.powersave = false;

  # THM eduroam CA (DFN 2022, from CAT profile "2026 DFN CA"); in /etc since wpa_supplicant has ProtectHome
  environment.etc."eduroam/thm-ca.pem".source = ../configs/eduroam/thm-ca.pem;

  # User setup
  users.users.benji = {
    isNormalUser = true;
    description = "Benjamin Wüst";
    shell = pkgs.zsh;
    extraGroups = [ "wheel" "networkmanager" "plugdev" "adbusers" "gamemode" ];
  };

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.memtest86.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # System version
  system.stateVersion = "25.05";

  # sshd is defined but not started at boot -- the sshon/sshoff aliases bring it
  # up and down. openFirewall keeps 22 open either way; with the listener down
  # the port just refuses, so nothing to toggle there.
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = true;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "benji" ];
      MaxAuthTries = 3;
      PerSourcePenalties = "crash:3600s authfail:3600s max:86400s";
    };
  };
  systemd.services.sshd.wantedBy = lib.mkForce [ ];
  
}

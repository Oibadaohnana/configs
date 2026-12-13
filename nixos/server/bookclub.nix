{
  pkgs,
  bookclub,
  ...
}: let
  app = bookclub.packages.${pkgs.stdenv.hostPlatform.system}.default;
  port = "8806";
  hashFile = "/etc/bookclub/pw.hash";
in {
  systemd.services.bookclub = {
    description = "Book club library";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];

    environment = {
      BOOKCLUB_HOST = "127.0.0.1";
      BOOKCLUB_PORT = port;
      BOOKCLUB_DATA = "/var/lib/bookclub";
      BOOKCLUB_MAX_UPLOAD_MB = "100";
    };

    serviceConfig = {
      ExecStart = "${app}/bin/bookclub-server";
      Restart = "on-failure";
      LoadCredential = "pwhash:${hashFile}";
      DynamicUser = true;
      StateDirectory = "bookclub";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
      SystemCallFilter = ["@system-service"];
      MemoryMax = "512M";
    };
  };

  environment.systemPackages = [app];

  services.nginx.virtualHosts."bibliothek.buggly.de" = {
    useACMEHost = "buggly.de";
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${port}";
      extraConfig = ''
        client_max_body_size 100m;
        proxy_request_buffering off;
        proxy_read_timeout 1h;
      '';
    };
  };
}

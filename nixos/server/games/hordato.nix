# Hordato. Shaped like bims: the game is a desktop binary people already
# have, and what runs here is only the relay (`crates/relay` in the game,
# `packages.hordato-relay`: no Bevy, no GPU libraries in its closure). It
# keeps the rooms with their four-letter codes and lobbies, and passes every
# player's commands on to the others in one order; every player's own
# machine runs the whole game in lockstep, so nothing here knows what a
# zombie is. Only `crates/net`, the protocol, is shared, and the relay turns
# a game with another `PROTOCOL` away with "update the game".
#
# The client dials `wss://hordato.buggly.de` (`lobby::SERVER` in the game),
# so TLS ends at nginx and the relay listens on loopback like the others.
#
# Moving the pin to newer work is `hordatoupdate`, then `bsyssl` -- the same
# two steps as the other games.
{
  pkgs,
  hordato,
  ...
}: let
  relay = hordato.packages.${pkgs.stdenv.hostPlatform.system}.hordato-relay;
  # 8787-8794 the first games, grimgobber's lobbies 8795-8802, 8803 gtp,
  # 8804 calendar, 8805 anatomie, 8806 bookclub, 8807-8814 bank-bobbery's
  # lobbies. Only ever seen between nginx and the relay; the game's own
  # default (127.0.0.1:8815, for running it locally) is the same.
  port = "8815";
in {
  systemd.services.hordato = {
    description = "Hordato relay";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];

    serviceConfig = {
      # Loopback only -- nginx is the public face.
      ExecStart = "${relay}/bin/hordato-relay 127.0.0.1:${port}";
      Restart = "on-failure";
      # Nothing is written down: rooms live in memory and die with the
      # process. No state directory, and no account to create or clean up.
      DynamicUser = true;

      # Parses untrusted input from the open internet -- lock it down.
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      # No child process and no IPC pipe: only the two internet families.
      RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
      SystemCallFilter = ["@system-service"];
      # At most 256 rooms of four, and a message is 64 KB at most (the
      # relay's limits); a game sends a few bytes per order. 256M is far
      # more than that, and small enough that a leak takes the relay down
      # rather than the box.
      MemoryMax = "256M";
    };
  };

  # hordato.buggly.de. The wildcard DNS record already answers for it, so
  # this vhost is the whole of what the game needs, and the wildcard cert in
  # ../web.nix already covers it -- no DNS edit, no cert order.
  #
  # proxyWebsockets is not optional -- the whole game runs over the socket.
  # The game pings every five seconds and the relay drops a socket silent
  # for fifteen, so nginx's sixty would do; the timeouts are lifted anyway
  # so a proxy pause never cuts a game the relay still thinks alive.
  services.nginx.virtualHosts."hordato.buggly.de" = {
    useACMEHost = "buggly.de";
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${port}";
      proxyWebsockets = true;
      extraConfig = ''
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
      '';
    };
  };
}

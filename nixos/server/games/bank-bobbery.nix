# Bank Bobbery, the Rust one (~/projects/bankbobbery2, the bankbobby repo).
# Shaped like bims: the game is a desktop binary, and what runs here is its
# headless server (`packages.bankbobbery-server`: no GPU, window or audio
# libraries in its closure), which runs the banks and their guards and is the
# only copy of the game that counts. TLS ends at nginx; everything here
# listens on loopback like the other games.
#
# Shaped like grimgobber inside: one process is the front door (`--serve`,
# door.rs in the game) at `wss://bank.buggly.de` (`net::DOOR`). It answers
# "where is lobby VAULT" and "open me a new one", and runs each lobby as a
# child game server on a port of its own, which the client then dials at
# `wss://bank.buggly.de/lobby/<port>`. VAULT always runs; a lobby a player
# opens gets a random code and closes itself after ten minutes empty. In a
# lobby, once the last player leaves, the next to come finds a new bank.
# Players need the server's protocol (`net::PROTOCOL`); the door turns an
# older game away with "update it".
#
# Moving the pin to newer work is `bankupdate`, then `bsyssl` -- the same two
# steps as the other games.
{
  lib,
  pkgs,
  bank-bobbery,
  ...
}: let
  bb = bank-bobbery.packages.${pkgs.stdenv.hostPlatform.system}.bankbobbery-server;
  # 8787 bobby-dangling, 8788 worms-whup, 8789 todo, 8790 makinglist; the
  # door. Its lobbies take the first free run past the others (8806 is
  # bookclub's): `door::LOBBIES` in the game, VAULT on the first.
  port = "8791";
  lobbies = lib.range 8807 8814;
in {
  systemd.services.bank-bobbery = {
    description = "Bank Bobbery door and lobbies";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];

    environment = {
      # Loopback only -- nginx is the public face. The game defaults to it
      # too, and the lobbies inherit it; said here so the vhost and the
      # service read as a pair.
      HOST = "127.0.0.1";
      PORT = port;
    };

    serviceConfig = {
      ExecStart = "${bb}/bin/bankbobbery --serve";
      Restart = "on-failure";
      # Nothing is written down: lobbies live in memory and die with the
      # process. No state directory, and no account to create or clean up.
      DynamicUser = true;

      # Parses untrusted input from the open internet -- lock it down.
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      # The lobbies are child processes (execve is in @system-service), but
      # they share no pipe or socket with the door, so no AF_UNIX.
      RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
      SystemCallFilter = ["@system-service"];
      # The whole cgroup, children included: a lobby sits near 30M, so eight
      # of them and the door stay well under this, and a leak kills the game
      # rather than the box.
      MemoryMax = "1G";
    };
  };

  # bank.buggly.de. The wildcard DNS record already answers for it,
  # so this vhost is the whole of what the game needs, and the wildcard
  # cert in ../web.nix already covers it -- no DNS edit, no cert order.
  #
  # `/` is the door; `/lobby/<port>` a lobby, only on the lobbies' ports, so
  # the path cannot reach anything else on this box. proxyWebsockets is not
  # optional -- the whole game runs over the socket -- and the proxy
  # timeouts are lifted well past nginx's sixty, as for the other games.
  services.nginx.virtualHosts."bank.buggly.de" = let
    socket = to: {
      proxyPass = to;
      proxyWebsockets = true;
      extraConfig = ''
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
      '';
    };
  in {
    useACMEHost = "buggly.de";
    forceSSL = true;
    locations."/" = socket "http://127.0.0.1:${port}";
    locations."~ ^/lobby/(${lib.concatMapStringsSep "|" toString lobbies})$" =
      socket "http://127.0.0.1:$1";
  };
}

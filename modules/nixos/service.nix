{
  config,
  pkgs,
  lib,
  modulesPath,
  ...
}:
let
  cfg = config.services.playit;
  hasUpstreamModule = builtins.pathExists (modulesPath + "/services/networking/playit.nix");
in
{
  disabledModules = [ "services/networking/playit.nix" ];

  imports = [
    (lib.modules.mkRemovedOptionModule [ "services" "playit" "runOverride" ] ''
      Playit service now uses `start` instead of `run` command to run `playit-cli`.
      It's no longer possible to specify the port overrides from the agent's side.
      Please visit the repository for an updated manual on how to setup an agent and ip/port mappings.
    '')
    (lib.modules.mkRemovedOptionModule [ "services" "playit" "user" ] ''
      The `user` option has been removed. Playit service now runs under a dynamic user for better security.
    '')
    (lib.modules.mkRemovedOptionModule [ "services" "playit" "group" ] ''
      The `group` option has been removed. Playit service now runs under a dynamic group for better security.
    '')
    (lib.modules.mkRemovedOptionModule [ "services" "playit" "socketPath" ] ''
      `playitd`, `playit-cli` and `playit-gui` all expect the IPC socket at
      `/run/playit/playitd.sock`, so it is no longer configurable.
    '')
  ];

  options = {
    services.playit = {
      enable = lib.mkEnableOption "Playit Service";

      package = lib.mkPackageOption pkgs "playit" { };

      secretPath = lib.mkOption {
        type = lib.types.path;
        example = lib.literalExpression "/etc/playit/secret.toml";
        description = ''
          Path to a TOML file containing the playit agent secret.
          Loaded via systemd's `LoadCredential` directive,
          so the file permissions can be tightened to `0400` and owned by any user.

          ::: {.note}
          The secret is created with the agent's claim flow: run
          `playit-cli claim generate` to get a claim code, then
          `playit-cli claim exchange <claim-code>`, open the
          printed link and approve the agent in the browser.
          The secret is printed once the agent is approved.
          Put it in a TOML file like this:

          ```toml
          secret_key = "<secret>"
          ```
          :::
        '';
      };

      logrotate = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          When enabled, creates a logrotate rule for playit logs.

          ::: {.note}
          You must explicitly enable `services.logrotate` for this to work.
          :::
        '';
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      environment.systemPackages = [ cfg.package ];

      systemd.services.playit = {
        description = "Playit.gg agent";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];

        serviceConfig = {
          ExecStart = lib.concatStringsSep " " [
            (lib.getExe' cfg.package "playitd")
            "--secret-path"
            "\${CREDENTIALS_DIRECTORY}/secret"
            "--log-path"
            "\${LOGS_DIRECTORY}/playit.log"
            "--cert-dir"
            "\${STATE_DIRECTORY}/certs"
          ];
          Restart = "on-failure";
          LogsDirectory = "playit";
          RuntimeDirectory = "playit";
          RuntimeDirectoryMode = "0755";
          StateDirectory = "playit";
          StateDirectoryMode = "0700";

          LoadCredential = [
            "secret:${cfg.secretPath}"
          ];

          # Hardening
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          DeviceAllow = [ "" ];
          LockPersonality = true;
          PrivateDevices = true;
          PrivateTmp = true;
          PrivateUsers = true;
          PrivateIPC = true;
          DynamicUser = true;
          ProtectKernelModules = true;
          ProtectKernelTunables = true;
          ProtectKernelLogs = true;
          ProtectControlGroups = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          ProtectHostname = true;
          ProtectProc = "invisible";
          RestrictSUIDSGID = true;
          RestrictNamespaces = true;
          RestrictRealtime = true;
          ProtectClock = true;
          SystemCallArchitectures = "native";
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
            "~@resources"
          ];
          NoNewPrivileges = true;
          CapabilityBoundingSet = [ "" ];
        };
      };

      services.logrotate.settings = lib.mkIf cfg.logrotate {
        # Mirroring https://github.com/playit-cloud/playit-agent/blob/bddcbed5e31e697f3b5793dedc05e934faaf6207/linux/logrotate.conf
        playit = {
          enable = true;
          files = "/var/log/playit/playit.log";
          frequency = "daily";
          rotate = 3;
          missingok = true;
          copytruncate = true;
          compress = true;
          notifempty = true;
        };
      };
    })
    {
      warnings = lib.optional hasUpstreamModule ''
        The playit NixOS module is now part of nixpkgs (https://github.com/NixOS/nixpkgs/pull/587981).
        This flake's module keeps priority and disables the nixpkgs one, so your configuration keeps working.

        To migrate, remove the `playit-nixos-module` flake input together with its
        entry in `modules`, and use `pkgs.playit` instead of the package or overlay
        from this flake.
      '';
    }
  ];
}

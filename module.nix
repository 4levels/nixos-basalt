# services.basalt: Basalt's server (`basalt serve`) as a systemd
# service, configured through a basalt_config.json rendered from
# `settings`. Shaped after nixpkgs' services.llama-cpp.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.basalt;
  format = pkgs.formats.json { };
  configFile = format.generate "basalt_config.json" cfg.settings;
in
{
  options.services.basalt = {
    enable = lib.mkEnableOption "Basalt LLM server";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { }";
      description = "The Basalt package to use.";
    };

    settings = lib.mkOption {
      type = lib.types.submodule {
        freeformType = format.type;
        options = {
          version = lib.mkOption {
            type = lib.types.int;
            default = 2;
            description = "Config file format version.";
          };

          models = lib.mkOption {
            type = lib.types.listOf format.type;
            default = [ ];
            description = ''
              Models the server can serve, each with at least `model`
              (absolute path to the pack, or to part 1 of a split pack)
              and `alias`. Per-model engine settings go beside them.
            '';
          };

          server = lib.mkOption {
            type = lib.types.submodule {
              freeformType = format.type;
              options = {
                host = lib.mkOption {
                  type = lib.types.str;
                  default = "127.0.0.1";
                  example = "0.0.0.0";
                  description = "Address the server listens on.";
                };
                port = lib.mkOption {
                  type = lib.types.port;
                  default = 8080;
                  description = "Port the server listens on.";
                };
              };
            };
            default = { };
            description = "Server settings (the `server` block).";
          };
        };
      };
      default = { };
      example = lib.literalExpression ''
        {
          models = [
            {
              model = "/srv/basalt/Qwen4-35B-A3B-NVFP4.basalt";
              alias = "qwen4";
              kv = "int8";
              max-context = 32768;
            }
          ];
          engine = { idle-unload = 900; };
          server = { port = 8082; lazy = true; };
        }
      '';
      description = ''
        Contents of basalt_config.json. Keys are Basalt's option names
        without the leading dashes; see the configuration reference in
        Basalt's docs (shipped in the package's share/doc/basalt).
      '';
    };

    apiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        File holding the API key clients must send. Passed to the
        service as a systemd credential, so it may be readable by
        root only.
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the server's port in the firewall.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.all (m: m ? model && lib.hasPrefix "/" m.model) cfg.settings.models;
        message = "services.basalt: every entry of settings.models needs an absolute `model` path (the config file lives in the nix store, and Basalt reads relative paths against it)";
      }
    ];

    systemd.services.basalt = {
      description = "Basalt LLM server";
      wants = [ "network.target" ];
      after = [ "network.target" ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        ExecStart = toString (
          [
            (lib.getExe cfg.package)
            "serve"
            "--config"
            configFile
          ]
          ++ lib.optionals (cfg.apiKeyFile != null) [
            "--api-key-file"
            "%d/api-key"
          ]
        );
        LoadCredential = lib.optional (cfg.apiKeyFile != null) "api-key:${cfg.apiKeyFile}";
        Restart = "on-failure";
        RestartSec = 30;

        DynamicUser = true;
        StateDirectory = "basalt";
        WorkingDirectory = "/var/lib/basalt";
        # Engine logs and the conversation disk tier go under ~/.cache/basalt.
        Environment = [ "HOME=/var/lib/basalt" ];

        # Experts and caches held in RAM are page-locked.
        LimitMEMLOCK = "infinity";

        AmbientCapabilities = [ "" ];
        CapabilityBoundingSet = [ "" ];
        LockPersonality = true;
        # CUDA and the Python server both need writable executable memory.
        MemoryDenyWriteExecute = false;
        NoNewPrivileges = true;
        PrivateDevices = false; # the GPU
        PrivateMounts = true;
        PrivateTmp = true;
        PrivateUsers = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        # Not ProcSubset=pid: the engine sizes its RAM tiers from /proc/meminfo.
        ProtectProc = "invisible";
        ProtectSystem = "strict";
        RemoveIPC = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallErrorNumber = "EPERM";
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
        ];
      };
    };

    networking.firewall.allowedTCPPorts = lib.optional cfg.openFirewall cfg.settings.server.port;
  };
}

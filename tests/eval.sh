#!/usr/bin/env sh
# Eval harness: evaluates services.basalt through a real nixosSystem
# and checks the rendered config, the unit, and a config that must
# fail. Override the nixpkgs with NIXPKGS (a flake ref). The flake
# only sees tracked files: `git add` new ones first.
set -eu

NIXPKGS="${NIXPKGS:-github:NixOS/nixpkgs/nixos-unstable}"
here=$(cd "$(dirname "$0")/.." && pwd)

eval_with() {
  nix eval --impure --json --expr "
let
  np = builtins.getFlake \"$NIXPKGS\";
  basalt = builtins.getFlake \"$here\";
  sys = np.lib.nixosSystem {
    system = \"x86_64-linux\";
    modules = [
      basalt.nixosModules.basalt
      {
        nixpkgs.config.allowUnfree = true;
        fileSystems.\"/\" = { device = \"none\"; fsType = \"tmpfs\"; };
        boot.loader.grub.enable = false;
        system.stateVersion = \"25.05\";
        services.basalt = {
          enable = true;
          openFirewall = true;
          apiKeyFile = \"/run/secrets/basalt-key\";
          settings = {
            models = [ { model = $1; alias = \"example\"; kv = \"int8\"; } ];
            engine.idle-unload = 900;
            server = { port = 8082; lazy = true; };
          };
        };
      }
    ];
  };
  c = sys.config;
  svc = c.systemd.services.basalt.serviceConfig;
in {
  failed = map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
  config = c.services.basalt.settings;
  execStart = svc.ExecStart;
  credential = svc.LoadCredential;
  ports = c.networking.firewall.allowedTCPPorts;
}"
}

ok=$(eval_with '"/srv/models/example.basalt"')
echo "$ok" | jq -e '
  .failed == []
  and .config.version == 2
  and .config.models[0].model == "/srv/models/example.basalt"
  and .config.server == { host: "127.0.0.1", port: 8082, lazy: true }
  and .config.engine == { "idle-unload": 900 }
  and (.execStart | test(" serve --config /nix/store/.*basalt_config.json --api-key-file %d/api-key$"))
  and .credential == ["api-key:/run/secrets/basalt-key"]
  and (.ports | index(8082)) != null
' >/dev/null || { echo "FAIL: valid config"; echo "$ok" | jq .; exit 1; }

bad=$(eval_with '"models/example.basalt"')
echo "$bad" | jq -e '.failed | length == 1' >/dev/null || { echo "FAIL: relative model path not rejected"; exit 1; }

echo "ok"

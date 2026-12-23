# nixos-basalt

[Basalt](https://github.com/jesdga95/basalt), the local LLM engine for
NVIDIA Blackwell GPUs, packaged for NixOS: the upstream release build
patched against nixpkgs' CUDA 13 runtime, and a `services.basalt`
module that runs its server.

Basalt needs a Blackwell card (sm_120) and an NVIDIA driver of the
R580 branch or newer. Linux 615 drivers before 615.71.09 make every
reply loop.

## Usage

```nix
{
  inputs.nixos-basalt.url = "github:fortesoft-co/nixos-basalt";

  # in a NixOS configuration (CUDA is unfree: nixpkgs.config.allowUnfree):
  imports = [ inputs.nixos-basalt.nixosModules.basalt ];

  services.basalt = {
    enable = true;
    openFirewall = true;
    apiKeyFile = "/run/secrets/basalt-api-key";
    settings = {
      models = [
        {
          model = "/srv/basalt/Qwen4-35B-A3B-NVFP4.basalt";
          alias = "qwen4";
          kv = "int8";
          max-context = 32768;
        }
      ];
      engine = { idle-unload = 900; };
      server = { host = "0.0.0.0"; port = 8082; lazy = true; };
    };
  };
}
```

`settings` is basalt_config.json as a Nix attribute set: option names
without the leading dashes, per-model settings beside `model` and
`alias`, shared engine settings under `engine`, server settings under
`server`. Model paths must be absolute. The full reference ships with
the package, in `share/doc/basalt/docs/configuration/`.

Packs come from Hugging Face, e.g.:

```sh
nix shell nixpkgs#python3Packages.huggingface-hub -c \
  hf download jesdga/Qwen4-35B-A3B-Basalt Qwen4-35B-A3B-NVFP4.basalt --local-dir /srv/basalt
```

Without the module, `nix run github:fortesoft-co/nixos-basalt -- serve --config basalt_config.json`.

## How it works

- **Package.** The release archive's binaries, patched with
  autoPatchelf against nixpkgs' libstdc++; the CUDA runtime is linked
  into them, and cuBLAS 13 and the driver's libraries are on the
  loader path, FFmpeg's beside them for video input (`withVideo`, on
  by default). Basalt's Python server sits beside them; a nix-built
  interpreter with its dependencies is linked in as the tree's
  `.venv`, where `basalt serve` looks for one.
- **Service.** A sandboxed `DynamicUser` unit, shaped after nixpkgs'
  `services.llama-cpp`: state and engine logs under
  `/var/lib/basalt`, unlimited locked memory for the RAM tiers, the API
  key passed as a systemd credential. `ProtectHome` is on: keep packs
  outside `/home`.

## Options

| Option | Default | |
|---|---|---|
| `enable` | `false` | |
| `package` | the release build | |
| `settings` | `{ version = 2; models = [ ]; server = { host = "127.0.0.1"; port = 8080; }; }` | basalt_config.json |
| `apiKeyFile` | `null` | key clients send (`Authorization: Bearer` or `x-api-key`) |
| `openFirewall` | `false` | opens `settings.server.port` |

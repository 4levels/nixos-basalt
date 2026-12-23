# AGENTS.md

Rules and instructions for agents and humans contributing to this
repository: Basalt packaged for NixOS (`package.nix`) and its server
as a NixOS service (`module.nix`, `services.basalt`).

## Content rules (hard — apply to every commit)

- **Content-free by policy.** No model pins, host paths, users,
  secrets, or any consumer content lives here. Examples and tests use
  placeholder models (`/srv/models/example.basalt`).
- The repo's history is part of the repo: every rule above applies to
  commit messages too.

## Scratchpad

`.scratch/` (gitignored) is the local scratchpad: throwaway scripts,
test configs against real packs, working notes. Local-only — never
commit it, never reference it from tracked files.

## Map

```
flake.nix        packages.basalt (unfree nixpkgs), nixosModules.basalt
package.nix      the release archive, autoPatchelf'd against
                 nixpkgs' libstdc++, cuBLAS on the loader path; the
                 nix Python env linked in as the tree's .venv
module.nix       services.basalt: settings → basalt_config.json, the unit
tests/eval.sh    option surface, rendered settings, unit wiring, and
                 configs that must fail
```

## Golden rules

1. **The module mirrors upstream.** `settings` is basalt_config.json;
   don't invent a schema on top of it. Only options that need Nix
   wiring (the API key credential, the firewall) are typed.
2. **Model files are the consumer's job.** Pinning and downloads
   belong elsewhere (e.g. nixos-llm); this repo takes paths.
3. **The flake only sees tracked files.** After creating any file the
   eval must see: `git add` it first.

## Bumping Basalt

Set `version` in package.nix, take the new archive's sha256 from the
release's asset digest (the `release.json` asset carries them), and
diff its `pyproject.toml` dependencies against the Python env. Then
build and run `basalt serve --mock-engine` once.

## Testing

```
tests/eval.sh    NIXPKGS=<flake ref> to pin the eval nixpkgs
```

{
  description = "Default profiles with the development shell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

    # Pinned to the commit where poetry v1.7.1 is available
    nixpkgs-poetry171.url = "github:NixOS/nixpkgs/087f43a1fa052b17efd441001c4581813c34bc19";

    # In order for python310 package to work correctly `sphinx` dependency must be < 8.2.3 version
    # (this version doesn't support python3.10). Therefore pinning nixpkgs url to the previous hash
    nixpkgs-sphinx747.url = "github:NixOS/nixpkgs/a684c58d46ebbede49f280b653b9e56100aa3877";

    # Pinned to the commit where kubectl v1.36.3 (latest 1.36.x in nixpkgs) is available. The EKS
    # server is on 1.36, and kubectl must stay within the supported client/server version skew, so
    # track that minor version explicitly instead of following nixpkgs-unstable's latest.
    nixpkgs-kubectl136.url = "github:NixOS/nixpkgs/6b1008c2068c33938dd9e0c4819c41cf1b616ac7";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-stable,
      nixpkgs-poetry171,
      nixpkgs-sphinx747,
      nixpkgs-kubectl136,
    }:
    let
      # Use the standard set of platforms that flakes expose by default.
      # lib.systems.flakeExposed keeps outputs consistent across common systems
      # without hardcoding a manual list.
      systems = nixpkgs.lib.systems.flakeExposed;
      forAllSystems = f: nixpkgs.lib.genAttrs systems f;

      # Provide a default dev shell and avoid PATH/PYTHONPATH shims.
      # Best practice: use `packages` with an explicit Python 3.10 derivation so
      # `python` resolves predictably without a shellHook.
      devShellsFor =
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          poetryPkgs = nixpkgs-poetry171.legacyPackages.${system};
          sphinxPkgs = nixpkgs-sphinx747.legacyPackages.${system};
          py310 = sphinxPkgs.python310;
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              (py310.withPackages (p: [
                p.pip
                p.setuptools
                p.virtualenv
                p.wheel
              ]))
              ruff
              poetryPkgs.poetry
            ];
          };
        };

      sysPkgs =
        system:
        let
          # Allow packages with non-free licensing scheme
          unstable = import nixpkgs {
            system = system;
            config.allowUnfree = true;
          };
          stable = import nixpkgs-stable {
            system = system;
            config.allowUnfree = true;
          };
          kubectl136 = import nixpkgs-kubectl136 {
            system = system;
            config.allowUnfree = true;
          };
        in
        {
          enk-coreutils-stable = stable.buildEnv {
            name = "enk-coreutils-stable";
            paths =
              with stable;
              let
                # Version control & diffing
                vcs = [
                  delta
                  difftastic
                  git
                  git-lfs
                ];
                # Everyday terminal navigation & text tools
                shellCli = [
                  fd
                  jq
                  newsboat
                  nushell
                  ripgrep
                  sd
                  tokei
                  tree
                  w3m
                  yq-go
                  zoxide
                ]
                ++ stable.lib.optionals stable.stdenv.hostPlatform.isDarwin [
                  # Offline Dictionary.app lookups (see pkgs/define)
                  (stable.callPackage ./pkgs/define { })
                ];
                # System/process monitoring & benchmarking
                monitoring = [
                  btop
                  dust
                  hyperfine
                  lsof
                  procs
                  viddy
                ];
                # Virtualization, containers, security & networking
                virtNet = [
                  bind.dnsutils
                  cdrtools
                  curl
                  gnupg
                  gnutar
                  nmap
                  podman
                  qemu
                  rsync
                  skopeo
                  socat
                  zstd
                ];
                # Build/lang tooling & editor
                devTools = [
                  gnumake
                  groovy
                  uv
                  vim
                ];
              in
              vcs ++ shellCli ++ monitoring ++ virtNet ++ devTools;
          };

          enk-coreutils-unstable = unstable.buildEnv {
            name = "enk-coreutils-unstable";
            paths =
              with unstable;
              let
                # Cloud/k8s/IaC & network ops tooling
                cloudDevops = [
                  argo-workflows
                  argocd
                  awscli2
                  cilium-cli
                  hubble
                  k9s
                  kubeconform
                  kubectl136.kubectl
                  kubernetes-helm
                  kustomize
                  ssm-session-manager-plugin
                  tailcat
                  talosctl
                  terraform
                  terraform-ls
                ]
                ++ unstable.lib.optionals (system == "aarch64-darwin") [
                  container
                ];
                # Language compilers & toolchains
                langToolchains = [
                  go
                  gofumpt
                  gopls
                  nodejs_24
                  rustup
                  wasm-pack
                  zig
                  zls
                ];
                # Linters, formatters & language servers
                lintFormatIde = [
                  actionlint
                  nixd
                  rumdl
                  shellcheck
                  yaml-language-server
                  yamlfmt
                  yamllint
                ];
                # General CLI productivity & agent tools
                cliTools = [
                  _1password-cli
                  bat
                  claude-code
                  codex
                  fzf
                  herdr
                  irssi
                  jujutsu
                  tealdeer
                  tmux
                ];
              in
              cloudDevops ++ langToolchains ++ lintFormatIde ++ cliTools;
          };

          enk-coreutils-dev = unstable.buildEnv {
            name = "Experemental and/or temporary toolchains";
            paths = with unstable; [
              chafa
              chawan
              zellij
            ];
          };
        };
    in
    {
      # Enter with `nix develop` (defaults to the `default` shell).
      devShells = forAllSystems devShellsFor;
      packages = forAllSystems sysPkgs;

      # Formatter used by `nix fmt`.
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      # Lightweight checks suitable for CI: ensure bootstrap script parses.
      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          bootstrap-sh-syntax = pkgs.runCommand "bootstrap-sh-syntax" { } ''
            set -euo pipefail
            sh -n ${self}/dotfiles/bootstrap.sh >/dev/null
            mkdir -p "$out"
            touch "$out"/passed
          '';
        }
      );
    };
}

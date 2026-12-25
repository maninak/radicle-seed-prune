{
  description = "Prune a Radicle seed node's storage by rules, with a dry run first";

  # Pinned by revision, so two builds agree without a flake.lock
  inputs.nixpkgs.url = "git+https://github.com/NixOS/nixpkgs?ref=master&rev=0e251e24a4f24e036a084b6b4b2d2491af4167f4&shallow=1";

  outputs =
    { self, nixpkgs }:
    let
      # Linux only, because the script reads GNU stat, glibc iconv and util-linux flock
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forEach = nixpkgs.lib.genAttrs systems;
      pkgsFor = system: nixpkgs.legacyPackages.${system};
      lib = nixpkgs.lib;
      # The script's own VERSION="x.y.z" line, so the two cannot disagree
      version = lib.removeSuffix "\"" (
        lib.removePrefix "VERSION=\"" (
          lib.findFirst (lib.hasPrefix "VERSION=\"") (throw "rad-prune has no VERSION line") (
            lib.splitString "\n" (builtins.readFile ./rad-prune)
          )
        )
      );

      # Every command the script runs except `rad`, which comes from the host, because it must
      # be the same `rad` the node runs. It is found on PATH, or set with RAD.
      runtimeDeps =
        pkgs: with pkgs; [
          bash
          coreutils
          findutils
          gawk
          gnugrep
          gnused
          git
          jq
          glibc.bin # iconv
          gzip
          openssl
          util-linux # flock
          sqlite
          btrfs-progs # a btrfs quota on storage
        ];
    in
    {
      packages = forEach (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = self.packages.${system}.rad-prune;

          rad-prune = pkgs.stdenvNoCC.mkDerivation {
            pname = "rad-prune";
            inherit version;
            src = self;
            dontBuild = true;
            # The PATH goes into the script, not a wrapper, because the script names itself
            # from $0 in its help and recovery hints. Prefixed, so it gets the GNU tools it was
            # written for, while `rad` still comes from the caller's PATH.
            installPhase = ''
              runHook preInstall
              install -Dm755 rad-prune $out/bin/rad-prune
              sed -i '2i export PATH=${lib.makeBinPath (runtimeDeps pkgs)}''${PATH:+:$PATH}' \
                $out/bin/rad-prune
              runHook postInstall
            '';
            meta = {
              description = "Prune a Radicle seed node's storage by rules, with a dry run first";
              homepage = "https://github.com/maninak/radicle-seed-prune";
              license = pkgs.lib.licenses.asl20;
              mainProgram = "rad-prune";
              platforms = pkgs.lib.platforms.linux;
            };
          };
        }
      );

      checks = forEach (
        system:
        let
          pkgs = pkgsFor system;
          # A host with the module, plus the rad-prune settings each check adds at `path`
          evalAt = path: settings: nixpkgs.lib.nixosSystem {
            inherit system;
            modules = [
              self.nixosModules.default
              {
                boot.isContainer = true;
                system.stateVersion = "25.11";
                services.radicle = {
                  enable = true;
                  package = pkgs.hello;
                  checkConfig = false; # else the check builds radicle-node to validate a config
                  publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA2nqY0bDrm8D10ytGTdh6U5pZxu9lkMf5MmFSqGkmbt";
                };
              }
              (lib.setAttrByPath path (settings // {
                radPackage = pkgs.hello; # any package with a bin/, as no unit runs here
              }))
            ];
          };
          evalWith = evalAt [ "services" "radicle" "prune" ];
        in
        {
          inherit (self.packages.${system}) rad-prune;

          # The source script against the suite's own fixture and `rad` stub. Not the installed
          # one, whose own PATH line would hide every tool the suite shims or removes.
          tests = pkgs.runCommand "rad-prune-tests" { nativeBuildInputs = runtimeDeps pkgs ++ [ pkgs.procps pkgs.shellcheck ]; } ''
            cp -r ${self} src && chmod -R u+w src && cd src
            patchShebangs rad-prune tests
            # The builder ignores SIGPIPE, and a git that is not killed by a closed pipe fails
            # instead, which rad-prune reads as a torn listing
            env --default-signal=PIPE bash tests/run.sh
            touch $out
          '';

          # The installed script starts, and still names itself rad-prune
          installed = pkgs.runCommand "rad-prune-installed" { } ''
            bin=${self.packages.${system}.rad-prune}/bin/rad-prune
            $bin --version
            $bin --help > help # a file, as grep -q ending the pipe early fails under pipefail
            grep -q '^rad-prune [0-9]' help
            touch $out
          '';

          # The module evaluates, and its unit runs a dry run unless told to apply
          module = pkgs.runCommand "rad-prune-module" { } ''
            unit=${pkgs.writeText "rad-prune.service" (
              builtins.unsafeDiscardStringContext (evalWith { enable = true; }).config.systemd.units."rad-prune.service".text
            )}
            if ! grep -q 'config.json' $unit; then
              echo "the unit does not see the node's config.json" >&2; exit 1
            fi
            if grep -q -- '--apply' $unit; then echo "the default unit applies" >&2; exit 1; fi
            if ! grep -q 'IgnoreSIGPIPE=false' $unit; then
              echo "the unit ignores SIGPIPE, so closed pipes read as torn listings" >&2; exit 1
            fi
            rec=${pkgs.writeText "rad-prune-recommended.service" (
              builtins.unsafeDiscardStringContext
                # recommended alone, as it must turn the service on by itself
                (evalWith { recommended = true; }).config.systemd.units."rad-prune.service".text
            )}
            for want in --apply --block-peers --yes MALWARE_PRUNE=1; do
              grep -q -- "$want" $rec || { echo "recommended leaves out $want" >&2; exit 1; }
            done
            # The user's own values beat the recommended defaults, and a dry run blocks nothing
            dry=${pkgs.writeText "rad-prune-recommended-dry.service" (
              builtins.unsafeDiscardStringContext
                (evalWith {
                  recommended = true;
                  apply = false;
                  environment.MALWARE_PRUNE = "0";
                }).config.systemd.units."rad-prune.service".text
            )}
            if grep -q -e --apply -e --block-peers $dry || ! grep -q MALWARE_PRUNE=0 $dry; then
              echo "recommended overrides the user's apply or settings" >&2; exit 1
            fi
            # The 0.9.0 path still configures the unit. Remove with the rename in the module.
            old=${pkgs.writeText "rad-prune-old-path.service" (
              builtins.unsafeDiscardStringContext
                (evalAt [ "services" "rad-prune" ] { enable = true; apply = true; }).config.systemd.units."rad-prune.service".text
            )}
            grep -q -- --apply $old || { echo "services.rad-prune no longer reaches the unit" >&2; exit 1; }
            ${lib.optionalString (!lib.any (lib.hasInfix "services.rad-prune.enable") (evalAt [ "services" "rad-prune" ] { enable = true; }).config.warnings) ''
              echo "services.rad-prune no longer warns to move" >&2; exit 1
            ''}
            touch $out
          '';
        }
      );

      nixosModules.default =
        {
          config,
          lib,
          pkgs,
          utils,
          ...
        }:
        let
          cfg = config.services.radicle.prune;
          underHome = lib.any (p: lib.hasPrefix p (toString cfg.radHome)) [
            "/home/"
            "/root/"
            "/run/user/"
          ];
        in
        {
          # @deprecated: 0.9.0 shipped the module as services.rad-prune. Remove in the first
          # release after 2027-03-10, as a user pinned to an old tag has had three months to move.
          # One rename per option, because renaming the whole set declares the old path as an
          # empty submodule, which rejects every option set under it.
          imports =
            map
              (name: lib.mkRenamedOptionModule [ "services" "rad-prune" name ] [ "services" "radicle" "prune" name ])
              [
                "enable"
                "package"
                "radPackage"
                "user"
                "radHome"
                "recommended"
                "apply"
                "schedule"
                "extraArgs"
                "environment"
              ];

          # Beside nixpkgs' own services.radicle.{ci,httpd,node}
          options.services.radicle.prune = {
            enable = lib.mkEnableOption "a scheduled rad-prune run, a dry run unless `apply` is set";

            package = lib.mkOption {
              type = lib.types.package;
              default = self.packages.${pkgs.stdenv.hostPlatform.system}.rad-prune;
              defaultText = lib.literalExpression "rad-prune from this flake";
              description = "The rad-prune package.";
            };

            radPackage = lib.mkOption {
              type = lib.types.package;
              default =
                if config.services.radicle.enable then
                  config.services.radicle.package
                else
                  throw "services.radicle.prune.radPackage: set it to the package whose bin/rad your node uses";
              defaultText = lib.literalExpression "config.services.radicle.package";
              description = "The package whose `bin/rad` talks to the node, the same one the node runs.";
            };

            user = lib.mkOption {
              type = lib.types.str;
              default = "radicle";
              description = "The user that owns the Radicle home, as `services.radicle` creates it.";
            };

            radHome = lib.mkOption {
              type = lib.types.path;
              default = "/var/lib/radicle";
              description = "The node's Radicle home (RAD_HOME), with `storage` and `node` in it.";
            };

            recommended = lib.mkEnableOption (
              "the recommended setup (sets `enable` and `apply`, adds `--block-peers --yes`, and sets "
              + "`MALWARE_PRUNE=1`, which can prune security research). `apply = false` keeps it a "
              + "dry run that blocks nothing. Turn it on once a few plans in `journalctl -u rad-prune` "
              + "look right and name no peer or identity you would not block"
            );

            apply = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = ''
                Carry out the plan. Off, each run only writes the plan to the journal and to
                `prune-audit/last-run/` in the Radicle home, unless `extraArgs` carries
                `--block-peers --yes`, which blocks peers in any run. Read a few plans before
                turning it on.
              '';
            };

            schedule = lib.mkOption {
              type = lib.types.str;
              # Daily, as a disk can fill faster than a weekly run frees it
              default = "daily";
              example = "Sun 04:17";
              description = "When to run, as a systemd calendar event.";
            };

            extraArgs = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "More command-line arguments.";
            };

            environment = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = { };
              example = {
                RULES = "BC";
              };
              description = "Settings, which rad-prune reads from the environment (see its README).";
            };
          };

          config = lib.mkMerge [
            (lib.mkIf cfg.recommended {
              services.radicle.prune = {
                enable = lib.mkDefault true;
                apply = lib.mkDefault true;
                environment.MALWARE_PRUNE = lib.mkDefault "1";
              };
            })
            (lib.mkIf cfg.enable {
              systemd.services.rad-prune = {
                description = "Prune the Radicle seed's storage";
                after = [ "radicle-node.service" ];
                environment = cfg.environment // {
                  RAD = "${cfg.radPackage}/bin/rad";
                  RAD_HOME = toString cfg.radHome;
                  HOME = toString cfg.radHome;
                };
                serviceConfig = {
                  Type = "oneshot";
                  User = cfg.user;
                  ExecStart = utils.escapeSystemdExecArgs (
                    [ (lib.getExe cfg.package) ]
                    ++ lib.optional cfg.apply "--apply"
                    # Only with apply, since --block-peers --yes blocks even in a dry run
                    ++ lib.optionals (cfg.recommended && cfg.apply) [
                      "--block-peers"
                      "--yes"
                    ]
                    ++ cfg.extraArgs
                  );
                  # Below the node, so a long scan does not slow serving
                  Nice = 10;
                  IOSchedulingClass = "idle";
                  # systemd ignores SIGPIPE by default. A git that is not killed by a closed pipe
                  # fails instead, which rad-prune reads as a torn listing, so it skips the repo.
                  IgnoreSIGPIPE = false;
                  NoNewPrivileges = true;
                  PrivateTmp = true;
                  ProtectSystem = "strict";
                  # A home under /home stays reachable through tmpfs plus a bind
                  ProtectHome = if underHome then "tmpfs" else true;
                  BindPaths = lib.optional underHome (toString cfg.radHome);
                  ReadWritePaths = [ (toString cfg.radHome) ];
                  # services.radicle mounts config.json and the public key into the node's own
                  # namespace only, so without the same binds `rad` here cannot read the profile
                  BindReadOnlyPaths = lib.mkIf config.services.radicle.enable
                    config.systemd.services.radicle-node.serviceConfig.BindReadOnlyPaths;
                };
              };

              systemd.timers.rad-prune = {
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnCalendar = cfg.schedule;
                  Persistent = true;
                  RandomizedDelaySec = "30m";
                };
              };
            })
          ];
        };

      formatter = forEach (system: (pkgsFor system).nixfmt);
    };
}

{
  flake,
  lib,
  pkgs,
  ...
}:
let
  # Assumes the pinned nixpkgs ships the playit module.
  modulesPath = toString (pkgs.path + "/nixos/modules");
  upstreamModule = pkgs.path + "/nixos/modules/services/networking/playit.nix";

  stub = {
    options.warnings = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
    };
    config._module = {
      check = false;
      args.pkgs = pkgs;
    };
  };

  evalModule =
    extraModules:
    lib.evalModules {
      specialArgs = { inherit modulesPath; };
      modules = [
        stub
        flake.nixosModules.default
      ]
      ++ extraModules;
    };

  # Proves the upstream module loads and declares its options, so evaluating
  # it alongside our module can only succeed if `disabledModules` dropped it.
  upstreamAlone = lib.evalModules {
    specialArgs = { inherit modulesPath; };
    modules = [
      stub
      upstreamModule
    ];
  };

  withOurModule = evalModule [ upstreamModule ];
in
assert builtins.pathExists upstreamModule;
assert upstreamAlone.options.services.playit ? enable;
assert upstreamAlone.options.services.playit ? secretPath;
assert withOurModule.options.services.playit ? logrotate;
assert withOurModule.config.warnings != [ ];
pkgs.runCommand "test-playit-upstream-guard" { } ''
  touch $out
''

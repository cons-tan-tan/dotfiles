{
  config,
  inputs,
  lib,
  ...
}:
let
  skillsLib = ./_lib;
  destinations = [
    ".claude/skills"
    ".agents/skills"
  ];
  localSkillsDir = (import ./_interface/payload.nix).localSkillsRoot;
  externalDefinitions = import ./_data/sources.nix { inherit inputs; };
  localDefinitions = lib.mapAttrs (name: _: { root = localSkillsDir + "/${name}"; }) (
    # This skill is stored in the repository without being deployed to agents.
    lib.filterAttrs (name: type: type == "directory" && name != "source-based-report") (
      builtins.readDir localSkillsDir
    )
  );
  entries =
    provenance: definitions:
    lib.mapAttrsToList (name: definition: {
      inherit definition name provenance;
    }) definitions;
in
{
  flake.modules.homeManager.agent-skills-external = {
    key = "modules/features/agents/skills/default.nix#homeManager.agent-skills-external";
    dotfiles.agentSkillContributions = entries "external" externalDefinitions;
  };

  flake.modules.homeManager.agent-skills-local = {
    key = "modules/features/agents/skills/default.nix#homeManager.agent-skills-local";
    dotfiles.agentSkillContributions = entries "local" localDefinitions;
  };

  flake.modules.homeManager.agent-skills-consumer = {
    key = "modules/features/agents/skills/default.nix#homeManager.agent-skills-consumer";
    imports = [
      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          contributions = import (skillsLib + "/aggregate.nix") {
            inherit lib;
          } config.dotfiles.agentSkillContributions;
          # Evaluate predicates here so every deployment target shares the
          # same filtered definitions, including config-dependent skills.
          enabled = lib.filterAttrs (_: entry: entry.enable config) contributions;
          skills = config.dotfiles.agentSkills.externalSkills;
          mkSkillSource = import (skillsLib + "/mk-skill-source.nix") { inherit pkgs; };

          skillSources = lib.mapAttrs (
            name: definition:
            mkSkillSource {
              inherit definition name;
              inherit (contributions.${name}) provenance;
            }
          ) skills;
          deployTo =
            prefix:
            lib.mapAttrs' (
              name: source: lib.nameValuePair "${prefix}/${name}" { inherit source; }
            ) skillSources;
        in
        {
          imports = [ ./_interface/options.nix ];
          dotfiles.agentSkills.externalSkills = lib.mapAttrs (_: entry: entry.definition) enabled;
          home.file = lib.mergeAttrsList (map deployTo destinations);
        }
      )

      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          config = lib.mkIf config.dotfiles.platform.windows.enable (
            let
              hasSkills = config.dotfiles.agentSkills.externalSkills != { };
              windowsTree =
                prefix:
                pkgs.linkFarm "windows-agent-skills" (
                  lib.mapAttrsToList (path: file: {
                    name = lib.removePrefix "${prefix}/" path;
                    path = file.source;
                  }) (lib.filterAttrs (path: file: file.enable && lib.hasPrefix "${prefix}/" path) config.home.file)
                );
            in
            lib.mkIf hasSkills {
              dotfiles.windows.staticResources.skills.trees = map (destination: {
                inherit destination;
                source = toString (windowsTree destination);
                # These skills require CLIs installed in the Nix environment.
                excludes = [
                  "ax/"
                  "modern-web-guidance/"
                ];
              }) destinations;
            }
          );
        }
      )

    ];
  };

  flake.modules.homeManager.agent-skills = {
    key = "modules/features/agents/skills/default.nix#homeManager.agent-skills";
    imports = [
      config.flake.modules.homeManager.agent-skills-external
      config.flake.modules.homeManager.agent-skills-local
      config.flake.modules.homeManager.agent-skills-consumer
    ];
  };
}

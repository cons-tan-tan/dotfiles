{
  caseName ? null,
  inputs,
  lib,
  repoRoot ? ../../../../..,
}:
let
  mkHome = import ../../../checks/_lib/eval/home-fixture.nix { inherit inputs lib repoRoot; };
  homeFor =
    producers:
    (mkHome {
      files = [
        "platform/context.nix"
        "windows/options.nix"
        "agents/skills/options.nix"
        "agents/skills/default.nix"
      ];
      modules =
        hm:
        [
          hm.platform-context
          hm.home-base
          hm.agent-skills-consumer
          {
            dotfiles.platform = {
              environment = "linux";
              source = "/source/test";
              standalone = true;
            };
          }
        ]
        ++ producers;
    }).config;
  external = {
    key = "fixture/external";
    dotfiles.agentSkillContributions = [
      {
        name = "external";
        definition.root = repoRoot + "/agents/skills/missing-tools";
        provenance = "external";
        enable = config: config.dotfiles.platform.environment == "linux";
      }
      {
        name = "wsl-only";
        definition.root = throw "a disabled skill must not be rendered";
        provenance = "external";
        enable = config: config.dotfiles.platform.environment == "wsl";
      }
    ];
  };
  local = { pkgs, ... }: {
    dotfiles.agentSkillContributions = [
      {
        name = "local";
        provenance = "local";
        definition.root = "${pkgs.writeTextDir "SKILL.md" ''
          ---
          name: local
          description: Generated skill.
          ---
          body
        ''}";
      }
    ];
  };
  # A diamond import must contribute once, just as two features may share a skill.
  tux = homeFor [
    { imports = [ external ]; }
    {
      imports = [
        external
        local
      ];
    }
  ];
  pingu = homeFor [ ];
  repositorySkills = homeFor [
    (import ../default.nix {
      config = { };
      inherit inputs lib;
    }).flake.modules.homeManager.agent-skills-local
  ];
in
if caseName != null then
  throw "agent-skills-dataflow has no failure cases"
else
  {
    meta = {
      checkName = "agent-skills-dataflow-tests";
      execution = "evaluation-complete";
      hestiaGroup = null;
    };
    tests.testStoredReportSkillIsNotDeployed = {
      expr = {
        sourceExists = builtins.pathExists (repoRoot + "/agents/skills/source-based-report/SKILL.md");
        registered = repositorySkills.dotfiles.agentSkills.externalSkills ? source-based-report;
        agents = repositorySkills.home.file ? ".agents/skills/source-based-report";
        claude = repositorySkills.home.file ? ".claude/skills/source-based-report";
        otherLocalSkill = repositorySkills.home.file ? ".agents/skills/create-pr";
      };
      expected = {
        sourceExists = true;
        registered = false;
        agents = false;
        claude = false;
        otherLocalSkill = true;
      };
    };
    tests.testCommitSkillUsesSameSourceForBothDestinations = {
      expr = toString repositorySkills.home.file.".claude/skills/commit".source;
      expected = toString repositorySkills.home.file.".agents/skills/commit".source;
    };
    tests.testMergedSkillsAreRenderedAndIsolated = {
      expr = {
        tux = {
          names = builtins.attrNames tux.dotfiles.agentSkills.externalSkills;
          claude = {
            external = tux.home.file ? ".claude/skills/external";
            local = tux.home.file ? ".claude/skills/local";
          };
          agents = {
            external = tux.home.file ? ".agents/skills/external";
            local = tux.home.file ? ".agents/skills/local";
          };
          localSourceRendered =
            toString tux.home.file.".agents/skills/local".source
            != toString tux.dotfiles.agentSkills.externalSkills.local.root;
        };
        pingu = {
          names = builtins.attrNames pingu.dotfiles.agentSkills.externalSkills;
          leaked = pingu.home.file ? ".agents/skills/external";
        };
      };
      expected = {
        tux = {
          names = [
            "external"
            "local"
          ];
          claude = {
            external = true;
            local = true;
          };
          agents = {
            external = true;
            local = true;
          };
          localSourceRendered = true;
        };
        pingu = {
          names = [ ];
          leaked = false;
        };
      };
    };
    failureCases = { };
  }

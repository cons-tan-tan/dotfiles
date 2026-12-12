{
  pkgs,
  standard,
  scopes ? import ../../_data/commit-profile-scopes.nix,
}:
let
  inherit (pkgs) lib;
  payload = import ../../_interface/payload.nix;
  mkSkillSource = import ../../_lib/mk-skill-source.nix { inherit pkgs; };

  # Read the source here, then check the complete step against the rendered
  # skill at build time. Reading the standard derivation here would require IFD.
  standardStep =
    lib.findSingle (lib.hasPrefix "2. Review relevant history ")
      (throw "commit profile: missing grouping step")
      (throw "commit profile: ambiguous grouping step")
      (lib.splitString "\n" (builtins.readFile (payload.localSkillsRoot + "/commit/SKILL.md")));
  granularity = {
    standard = lib.removePrefix "2. " standardStep;
    fine-grained = lib.removeSuffix "\n" (builtins.readFile payload.fineGrainedCommit);
  };
  mkCommitSkill =
    {
      description,
      introduction,
      step,
    }:
    mkSkillSource {
      name = "commit";
      provenance = "local";
      definition = {
        root = standard;
        customization = {
          frontmatter.description = description;
          body = {
            program = ../../_lib/commit-profile.nix;
            arguments = {
              inherit introduction;
              originalStep = granularity.standard;
              granularity = step;
            };
          };
        };
      };
    };
  fineGrained = mkCommitSkill {
    description = "Creates fine-grained Conventional Commits. Use when committing changes, splitting a diff into commits, or drafting commit messages.";
    introduction = "Create small Conventional Commits for meaningful, reviewable stages of a completed change series.";
    step = granularity.fine-grained;
  };
  artifacts = pkgs.linkFarm "commit-skill-profiles" {
    "standard/.claude/skills/commit" = standard;
    "fine-grained/.claude/skills/commit" = fineGrained;
  };
  selector = pkgs.writeShellApplication {
    name = "agent-skill-profile";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.git
      pkgs.ghq
    ];
    text = ''
      PROFILE_SCOPES=(${lib.escapeShellArgs scopes})
      ${builtins.readFile ./select-profile.sh}
    '';
  };

  # Keep the workflow in the skill so only the selected policy occupies
  # session context. Resume and compaction can both refresh that policy.
  codexSkill = mkCommitSkill {
    description = "Creates Conventional Commits. Use when committing changes, splitting a diff into commits, or drafting commit messages.";
    introduction = "Create Conventional Commits.";
    step = "Review relevant history and apply the latest commit grouping policy for this session.";
  };
  contexts = pkgs.writeText "codex-commit-contexts.json" (
    builtins.toJSON (
      lib.mapAttrs (_: policy: {
        hookSpecificOutput = {
          hookEventName = "SessionStart";
          additionalContext = ''
            Apply this commit grouping policy only when the user requests commits or a commit plan. Only commit or push when the user requests that action.

            ${policy}
          '';
        };
      }) granularity
    )
  );
  codexHook = pkgs.writeShellApplication {
    name = "codex-commit-context";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      selector=${lib.escapeShellArg (lib.getExe selector)}
      contexts=${lib.escapeShellArg (toString contexts)}
      ${builtins.readFile ./codex-session-start.sh}
    '';
  };
in
{
  inherit
    standard
    fineGrained
    artifacts
    selector
    codexSkill
    codexHook
    ;
}

{ lib }:
let
  commandPolicyInterface = import ../../agents/base/_interface/command-policy.nix;
  trashPolicy =
    (import ../command-policy.nix { inherit lib; })
    .flake.modules.homeManager.trash.dotfiles.agentCommandPolicyContributions;
  safeDeletionPolicy =
    (import ../../safe-deletion.nix {
      config = { };
      inherit lib;
    }).flake.modules.homeManager.safe-deletion.dotfiles.agentCommandPolicyContributions;
  policyEntries = trashPolicy ++ safeDeletionPolicy;
  aggregatedPolicy = commandPolicyInterface.aggregate { inherit lib; } policyEntries;
  evaluatedPolicy =
    (lib.evalModules {
      modules = [ commandPolicyInterface.options ] ++ aggregatedPolicy.modules;
    }).config.agentCommandPolicy;
  compiledPolicy = commandPolicyInterface.compiler {
    inherit lib;
    inherit (evaluatedPolicy) commands shell shellfirm;
  };
in
{
  testFeatureOwnedPolicyPreservesRecoverableDeletionBoundary = {
    expr = {
      owners = aggregatedPolicy.owners;
      exactDenied = map (rule: rule.argvPrefix) compiledPolicy.guardPolicy.exact;
      semanticCommands = map (rule: rule.commandPrefix) compiledPolicy.guardPolicy.semantic;
      nativeTrash =
        lib.all (prefix: lib.elem prefix (map (rule: rule.argvPrefix) compiledPolicy.prefixRules))
          [
            [ "trash" ]
            [ "trash-list" ]
            [ "trash-put" ]
            [ "trash-restore" ]
          ];
    };
    expected = {
      owners = [
        "feature/trash"
        "feature/safe-deletion"
      ];
      exactDenied = [
        [ "trash-empty" ]
        [ "trash-rm" ]
      ];
      semanticCommands = [
        [ "rm" ]
        [ "trash-restore" ]
      ];
      nativeTrash = true;
    };
  };
}

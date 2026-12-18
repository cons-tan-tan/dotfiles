# command policy moduleのmerge境界と不正なshapeの拒否を確認する。
{ lib }:
let
  grammar = {
    options."--mode" = 1;
    terminalOptions = [ "--help" ];
    stages = [
      {
        at = [ ];
        selector = "positional";
        aliases.action = "action";
        unknownOption = "deny";
        unknownSelector = "ignore";
      }
      {
        at = [ "action" ];
        selector = "option";
        aliases."--select" = "select";
        unknownOption = "ignore";
        unknownSelector = "deny";
      }
      {
        at = [
          "action"
          "select"
        ];
        selector = "option";
        aliases."--select" = "nested-select";
        unknownOption = "ignore";
        unknownSelector = "deny";
      }
    ];
  };

  fd = {
    decision = true;
    optionSyntax = {
      valueTaking = [ "-C" ];
      optionalEquals = [ ];
    };
    deny = [
      {
        when.options.all = [ [ "-x" ] ];
        reason = "Blocked by the fixture.";
        alternatives = [ "Use the safe fixture command." ];
      }
    ];
  };

  evaluated = lib.evalModules {
    modules = [
      ../../_interface/command-policy-options.nix
      {
        agentCommandPolicy = {
          commandGrammars.demo = grammar;
          commands = {
            inherit fd;
            gh.issue.list = true;
          };
          shell.redirection.emptyFile = false;
          shellfirm.categories.git = true;
        };
      }
      {
        agentCommandPolicy = {
          commands.gh.pr.view = true;
          shellfirm = {
            categories.fs = true;
            ruleNamespaces.git-strict = false;
            rules.git.force_push = false;
          };
        };
      }
    ];
  };
  policy = evaluated.config.agentCommandPolicy;
in
{
  testCommandPolicyMergesIndependentRecursiveBranches = {
    expr = {
      inherit (policy.commands.gh) issue pr;
      inherit (policy.commands) fd;
      categories = builtins.attrNames policy.shellfirm.categories;
      grammar = policy.commandGrammars.demo;
    };
    expected = {
      inherit fd grammar;
      issue.list = true;
      pr.view = true;
      categories = [
        "fs"
        "git"
      ];
    };
  };
}

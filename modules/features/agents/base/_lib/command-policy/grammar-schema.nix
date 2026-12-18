# Data-driven command selector grammars consumed by the shared guard.
{ lib }:
let
  schema = import ./validation.nix { inherit lib; };

  unknownBehaviors = [
    "deny"
    "ignore"
  ];

  validAliases =
    selector: aliases:
    builtins.isAttrs aliases
    && aliases != { }
    && lib.all (
      alias:
      (
        if selector == "option" then
          schema.isCommandOption alias
        else
          schema.isCommandToken alias && !lib.hasPrefix "-" alias
      )
      && schema.isCommandToken aliases.${alias}
      && !lib.hasPrefix "-" aliases.${alias}
    ) (builtins.attrNames aliases);

  validStage =
    stage:
    schema.hasOnlyAttrs [
      "aliases"
      "at"
      "selector"
      "unknownOption"
      "unknownSelector"
    ] stage
    && builtins.isList (stage.at or null)
    && lib.all schema.isCommandToken stage.at
    && lib.elem (stage.selector or null) [
      "option"
      "positional"
    ]
    && validAliases stage.selector (stage.aliases or null)
    && lib.elem (stage.unknownOption or null) unknownBehaviors
    && lib.elem (stage.unknownSelector or null) unknownBehaviors;

  validGrammar =
    grammar:
    let
      executableAliases = grammar.executableAliases or { };
      options = grammar.options or null;
      stages = grammar.stages or null;
      terminalOptions = grammar.terminalOptions or null;
      stagePaths = map (stage: builtins.toJSON stage.at) stages;
      selectorOptions = lib.concatMap (
        stage: lib.optionals (stage.selector == "option") (builtins.attrNames stage.aliases)
      ) stages;
      stageAt = path: lib.findFirst (stage: stage.at == path) null stages;
      isReachable =
        stage:
        stage.at == [ ]
        || (
          let
            parent = stageAt (lib.init stage.at);
          in
          parent != null && lib.elem (lib.last stage.at) (builtins.attrValues parent.aliases)
        );
    in
    schema.hasOnlyAttrs [
      "executableAliases"
      "options"
      "stages"
      "terminalOptions"
    ] grammar
    && builtins.isAttrs executableAliases
    && lib.all (
      alias:
      builtins.match "^[^[:space:]]+$" alias != null && schema.isExecutable executableAliases.${alias}
    ) (builtins.attrNames executableAliases)
    && builtins.isAttrs options
    && lib.all (
      name:
      schema.isCommandOption name
      && builtins.isInt options.${name}
      && options.${name} >= 0
      && options.${name} <= 8
    ) (builtins.attrNames options)
    && builtins.isList terminalOptions
    && lib.all schema.isCommandOption terminalOptions
    && lib.lists.allUnique ((builtins.attrNames options) ++ terminalOptions)
    && builtins.isList stages
    && lib.all validStage stages
    && lib.all isReachable stages
    && lib.lists.allUnique stagePaths
    && (stages == [ ] || lib.elem (builtins.toJSON [ ]) stagePaths)
    && lib.all (
      option: !(builtins.hasAttr option options) && !(builtins.elem option terminalOptions)
    ) selectorOptions;
in
{
  validate =
    grammars:
    assert lib.assertMsg (builtins.isAttrs grammars)
      "agentCommandPolicy.commandGrammars must be an attribute set";
    assert lib.assertMsg (lib.all
      (executable: schema.isExecutable executable && validGrammar grammars.${executable})
      (builtins.attrNames grammars)
    ) "agentCommandPolicy.commandGrammars contains an invalid command grammar";
    grammars;
}

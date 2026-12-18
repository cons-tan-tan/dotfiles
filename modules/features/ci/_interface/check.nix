{ lib }:
let
  # Hestia runners cannot share uncached outputs, so groups colocate large shared
  # closures while leaving independent work parallel. Keeping each check's choice
  # beside its definition avoids a second name inventory that can survive a rename
  # while silently selecting the wrong closure layout.
  groups = [
    "configurations"
    "eval-tests"
    "package-smoke"
    "repo-quality"
    "rust-and-bats"
  ];
  systems = {
    darwin = "aarch64-darwin";
    linux = "x86_64-linux";
  };
  systemPrefixes = lib.mapAttrs' (prefix: system: lib.nameValuePair system prefix) systems;
  systemNames = builtins.attrNames systemPrefixes;

  targets = rec {
    bySystem =
      {
        darwin,
        linux,
      }:
      {
        ${systems.darwin} = darwin;
        ${systems.linux} = linux;
      };
    both =
      group:
      bySystem {
        darwin = group;
        linux = group;
      };
    darwin =
      group:
      bySystem {
        darwin = group;
        linux = null;
      };
    linux =
      group:
      bySystem {
        darwin = null;
        linux = group;
      };
  };

  duplicates = import ../../../_lib/duplicate-names.nix { inherit lib; };

  targetError =
    checkTargets:
    let
      targetSystems = builtins.attrNames checkTargets;
      invalidGroups = builtins.filter (
        system:
        let
          group = checkTargets.${system};
        in
        group != null && (!(builtins.isString group) || !(builtins.elem group groups))
      ) targetSystems;
    in
    if !builtins.isAttrs checkTargets then
      "CI check targets must be an attribute set"
    else if targetSystems != systemNames then
      "CI check targets must classify every build system: ${builtins.toJSON systemNames}"
    else if builtins.all (system: checkTargets.${system} == null) systemNames then
      "CI check targets must select at least one build system"
    else if invalidGroups != [ ] then
      "CI check targets contain invalid groups for systems: ${builtins.toJSON invalidGroups}"
    else
      null;

  isValidTargets = checkTargets: targetError checkTargets == null;
  validateTargets =
    checkTargets:
    let
      error = targetError checkTargets;
    in
    if error == null then checkTargets else throw error;

  withExecutionMetadata =
    check: metadata:
    let
      oldMeta = check.meta or { };
      dotfiles = oldMeta.dotfiles or { };
    in
    if oldMeta ? hestia.group || dotfiles ? hestia || dotfiles ? ci.execution then
      throw "CI check already has CI or canonical Hestia metadata"
    else
      builtins.seq metadata (
        check
        // {
          meta = oldMeta // {
            dotfiles = dotfiles // metadata;
          };
        }
      );

  evaluationComplete =
    check:
    withExecutionMetadata check {
      ci = (check.meta.dotfiles.ci or { }) // {
        execution = "evaluation-complete";
      };
    };

  evaluationCompleteSet = lib.mapAttrs (_: evaluationComplete);

  annotate =
    checkTargets: check:
    withExecutionMetadata check (
      builtins.seq (validateTargets checkTargets) {
        hestia.targets = checkTargets;
      }
    );

  # Inspect only names and owners. Listing jobs must not force check values.
  composeProducers =
    {
      producers,
      withRoutes,
      reservedCheckNames ? [ ],
    }:
    let
      fields = [
        "checks"
        "owner"
      ]
      ++ lib.optional withRoutes "routes";
      validProducer =
        producer:
        builtins.isAttrs producer
        && builtins.attrNames producer == fields
        && builtins.isString producer.owner
        && producer.owner != ""
        && builtins.isAttrs producer.checks
        && (
          !withRoutes
          || (
            builtins.isAttrs producer.routes
            && builtins.attrNames producer.checks == builtins.attrNames producer.routes
          )
        );
      invalid = builtins.concatLists (
        lib.imap0 (index: producer: lib.optional (!validProducer producer) index) producers
      );
      names = lib.concatMap (producer: builtins.attrNames producer.checks) producers;
      ownersByName = lib.zipAttrs (
        map (producer: lib.mapAttrs (_: _: producer.owner) producer.checks) producers
        ++ map (name: { ${name} = "reserved"; }) reservedCheckNames
      );
      collisions = map (name: {
        inherit name;
        owners = ownersByName.${name};
      }) (duplicates (names ++ reservedCheckNames));
      producerKind = if withRoutes then "CI build" else "evaluation-complete";
      ownerKind = if withRoutes then "check owner" else "evaluation-complete check producer";
      validation =
        if invalid != [ ] then
          throw "invalid ${producerKind} check producers: ${builtins.toJSON invalid}"
        else if collisions != [ ] then
          throw "${ownerKind} collisions: ${builtins.toJSON collisions}"
        else
          null;
      merge =
        field: builtins.seq validation (lib.mergeAttrsList (map (producer: producer.${field}) producers));
    in
    {
      checkNames = builtins.seq validation names;
      checks = merge "checks";
    }
    // lib.optionalAttrs withRoutes { routes = merge "routes"; };

  composeEvaluationCompleteProducers =
    producers:
    let
      result = composeProducers {
        inherit producers;
        withRoutes = false;
      };
    in
    {
      inherit (result) checkNames;
      values = result.checks;
      checks = evaluationCompleteSet result.checks;
    };

  buildEntry = checkTargets: value: {
    targets = validateTargets checkTargets;
    inherit value;
  };

  buildEntrySet = checkTargets: lib.mapAttrs (_: buildEntry checkTargets);

  mkBuildProducer =
    {
      entries,
      owner,
    }:
    let
      names = builtins.attrNames entries;
      invalid = builtins.filter (
        name:
        let
          entry = entries.${name};
        in
        !builtins.isAttrs entry
        ||
          builtins.attrNames entry != [
            "targets"
            "value"
          ]
        || !(isValidTargets entry.targets)
      ) names;
      validation =
        if !builtins.isString owner || owner == "" then
          throw "CI build check producer owner must be a non-empty string"
        else if invalid != [ ] then
          throw "invalid CI build check entries for ${owner}: ${builtins.toJSON invalid}"
        else
          null;
    in
    {
      inherit owner;
      checks = builtins.seq validation (
        lib.mapAttrs (_: entry: annotate entry.targets entry.value) entries
      );
      routes = builtins.seq validation (lib.mapAttrs (_: entry: entry.targets) entries);
    };

  composeBuildProducers =
    {
      producers,
      reservedCheckNames ? [ ],
    }:
    composeProducers {
      inherit producers reservedCheckNames;
      withRoutes = true;
    };

  composeRouteProducers =
    producers:
    let
      asBuildProducer = producer: {
        inherit (producer) owner routes;
        checks = lib.genAttrs (builtins.attrNames producer.routes) (_: null);
      };
    in
    (composeBuildProducers { producers = map asBuildProducer producers; }).routes;

  getTargets =
    check:
    let
      oldMeta = check.meta or { };
      oldDotfilesMeta = oldMeta.dotfiles or { };
      oldCiMeta = oldDotfilesMeta.ci or { };
    in
    if oldMeta ? hestia && oldMeta.hestia ? group then
      throw "canonical checks must not define meta.hestia.group"
    else if oldDotfilesMeta ? hestia && oldCiMeta ? execution then
      throw "CI check has conflicting execution metadata"
    else if !(oldDotfilesMeta ? hestia && oldDotfilesMeta.hestia ? targets) then
      null
    else
      oldDotfilesMeta.hestia.targets;

  mkHestiaChecks =
    {
      checks,
      routes ? lib.mapAttrs (_: getTargets) checks,
      system,
    }:
    let
      prefix = systemPrefixes.${system} or (throw "unsupported Hestia build system: ${system}");
      checkNames = builtins.attrNames checks;
      routeNames = builtins.attrNames routes;
      missingRoutes = lib.subtractLists routeNames checkNames;
      unexpectedRoutes = lib.subtractLists checkNames routeNames;
      invalidRoutes = builtins.filter (name: !(isValidTargets routes.${name})) routeNames;
      selectedNames = builtins.filter (
        name: isValidTargets routes.${name} && routes.${name}.${system} != null
      ) routeNames;
      assignments = lib.imap0 (index: name: {
        inherit name;
        jobName =
          let
            jobCount = builtins.length selectedNames;
          in
          builtins.elemAt selectedNames (index - (builtins.div index jobCount) * jobCount);
      }) routeNames;
    in
    if missingRoutes != [ ] || unexpectedRoutes != [ ] || invalidRoutes != [ ] then
      throw "invalid Hestia CI checks for ${system}: ${
        builtins.toJSON {
          inherit
            invalidRoutes
            missingRoutes
            unexpectedRoutes
            ;
        }
      }"
    else if routeNames != [ ] && selectedNames == [ ] then
      throw "Hestia routes for ${system} require at least one selected build job"
    else
      lib.genAttrs selectedNames (
        name:
        let
          check = checks.${name};
          assignedNames = map (assignment: assignment.name) (
            builtins.filter (assignment: assignment.jobName == name) assignments
          );
          missing = builtins.filter (assignedName: getTargets checks.${assignedName} == null) assignedNames;
          invalid = builtins.filter (
            assignedName:
            let
              checkTargets = getTargets checks.${assignedName};
            in
            checkTargets != null && !(isValidTargets checkTargets)
          ) assignedNames;
          metadataMismatch = builtins.filter (
            assignedName: getTargets checks.${assignedName} != routes.${assignedName}
          ) assignedNames;
          wrongSystem = builtins.filter (
            assignedName:
            routes.${assignedName}.${system} != null && (checks.${assignedName}.system or null) != system
          ) assignedNames;
          oldMeta = check.meta or { };
          group = routes.${name}.${system};
        in
        if missing != [ ] || invalid != [ ] || metadataMismatch != [ ] || wrongSystem != [ ] then
          throw "invalid Hestia CI checks for ${system}: ${
            builtins.toJSON {
              inherit
                invalid
                metadataMismatch
                missing
                wrongSystem
                ;
            }
          }"
        else
          check
          // {
            meta = oldMeta // {
              hestia = (oldMeta.hestia or { }) // {
                group = "${prefix}-${group}";
              };
            };
          }
      );

  mkHestiaJobs =
    {
      checksBySystem,
      evaluationCompleteCheckNamesBySystem,
      routesBySystem,
    }:
    let
      checkSystems = builtins.attrNames checksBySystem;
      evaluationCompleteSystems = builtins.attrNames evaluationCompleteCheckNamesBySystem;
      routeSystems = builtins.attrNames routesBySystem;
    in
    if
      checkSystems != systemNames
      || evaluationCompleteSystems != systemNames
      || routeSystems != systemNames
    then
      throw "Hestia jobs must provide every build system: ${builtins.toJSON systemNames}"
    else
      lib.genAttrs systemNames (
        system:
        let
          checks = checksBySystem.${system};
          evaluationCompleteCheckNames = evaluationCompleteCheckNamesBySystem.${system};
          unknown = builtins.filter (name: !(builtins.hasAttr name checks)) evaluationCompleteCheckNames;
          jobs = mkHestiaChecks {
            checks = removeAttrs checks evaluationCompleteCheckNames;
            routes = routesBySystem.${system};
            inherit system;
          };
          jobNames = builtins.attrNames jobs;
        in
        if unknown != [ ] then
          throw "invalid evaluation-complete CI checks for ${system}: ${builtins.toJSON { inherit unknown; }}"
        else if evaluationCompleteCheckNames != [ ] && jobNames == [ ] then
          throw "evaluation-complete CI checks for ${system} require at least one Hestia build job"
        else
          jobs
      );

  validateEvaluationCompleteDefinitions =
    {
      checkDefinitionsBySystem,
      evaluationCompleteCheckNamesBySystem,
      expectedFile,
    }:
    let
      definitionSystems = builtins.attrNames checkDefinitionsBySystem;
      declaredSystems = builtins.attrNames evaluationCompleteCheckNamesBySystem;
      validateSystem =
        system:
        let
          declaredNames = evaluationCompleteCheckNamesBySystem.${system};
          references = lib.concatMap (
            definition:
            map (name: {
              inherit name;
              file = definition.file or null;
            }) (builtins.attrNames (definition.value or { }))
          ) checkDefinitionsBySystem.${system};
          referencesFor = name: builtins.filter (reference: reference.name == name) references;
          missing = builtins.filter (name: referencesFor name == [ ]) declaredNames;
          multiplyDefined = builtins.filter (name: builtins.length (referencesFor name) != 1) declaredNames;
          unexpectedOwners = lib.concatMap (
            name:
            map (reference: {
              inherit name;
              inherit (reference) file;
            }) (builtins.filter (reference: reference.file != expectedFile) (referencesFor name))
          ) declaredNames;
        in
        if missing != [ ] || multiplyDefined != [ ] || unexpectedOwners != [ ] then
          throw "invalid evaluation-complete check definitions for ${system}: ${
            builtins.toJSON {
              inherit missing multiplyDefined unexpectedOwners;
            }
          }"
        else
          true;
    in
    if definitionSystems != declaredSystems then
      throw "evaluation-complete check definitions must use matching systems: ${
        builtins.toJSON { inherit declaredSystems definitionSystems; }
      }"
    else if !(builtins.all validateSystem declaredSystems) then
      throw "evaluation-complete check definition validation returned false"
    else
      true;

  validateCheckManifest =
    {
      buildRoutesBySystem,
      checkNamesBySystem,
      evaluationCompleteCheckNamesBySystem,
    }:
    let
      configuredSystems = builtins.attrNames checkNamesBySystem;
      declaredSystems = builtins.attrNames evaluationCompleteCheckNamesBySystem;
      routeSystems = builtins.attrNames buildRoutesBySystem;
      validateEvaluationCompleteSystem =
        system:
        let
          checkNames = checkNamesBySystem.${system};
          declaredNames = evaluationCompleteCheckNamesBySystem.${system};
          duplicateNames = duplicates declaredNames;
          unknown = builtins.filter (name: !(builtins.elem name checkNames)) declaredNames;
        in
        if duplicateNames != [ ] || unknown != [ ] then
          throw "invalid evaluation-complete CI check manifest for ${system}: ${
            builtins.toJSON { inherit duplicateNames unknown; }
          }"
        else
          true;
      validateBuildSystem =
        system:
        let
          checkNames = checkNamesBySystem.${system};
          evaluationCompleteNames = evaluationCompleteCheckNamesBySystem.${system};
          expectedBuildNames = lib.subtractLists evaluationCompleteNames checkNames;
          routes = buildRoutesBySystem.${system};
          routeNames = builtins.attrNames routes;
          missing = lib.subtractLists routeNames expectedBuildNames;
          unexpected = lib.subtractLists expectedBuildNames routeNames;
          invalid = builtins.filter (name: !(isValidTargets routes.${name})) routeNames;
        in
        if missing != [ ] || unexpected != [ ] || invalid != [ ] then
          throw "invalid Hestia build check manifest for ${system}: ${
            builtins.toJSON { inherit invalid missing unexpected; }
          }"
        else
          true;
      routeRefs = lib.concatMap (
        system:
        map (name: {
          inherit name system;
          targets = buildRoutesBySystem.${system}.${name};
        }) (builtins.attrNames buildRoutesBySystem.${system})
      ) routeSystems;
      routeNames = lib.unique (map (ref: ref.name) routeRefs);
      refsFor = name: builtins.filter (ref: ref.name == name) routeRefs;
      inconsistent = builtins.filter (
        name:
        let
          targetSets = map (ref: ref.targets) (refsFor name);
        in
        !(builtins.all (targets: targets == builtins.head targetSets) targetSets)
      ) routeNames;
      targetsByName = lib.genAttrs routeNames (name: (builtins.head (refsFor name)).targets);
      declaredButMissing = lib.concatMap (
        name:
        map (system: "${system}.${name}") (
          builtins.filter (
            system:
            targetsByName.${name}.${system} != null && !(builtins.hasAttr name buildRoutesBySystem.${system})
          ) systemNames
        )
      ) routeNames;
    in
    if configuredSystems != declaredSystems then
      throw "evaluation-complete checks must use matching systems: ${
        builtins.toJSON { inherit configuredSystems declaredSystems; }
      }"
    else if routeSystems != configuredSystems then
      throw "build check manifests must use matching systems: ${
        builtins.toJSON { inherit configuredSystems routeSystems; }
      }"
    else if !(builtins.all validateEvaluationCompleteSystem configuredSystems) then
      throw "evaluation-complete manifest validation returned false"
    else if !(builtins.all validateBuildSystem routeSystems) then
      throw "Hestia build manifest validation returned false"
    else if inconsistent != [ ] || declaredButMissing != [ ] then
      throw "inconsistent cross-system Hestia manifest: ${
        builtins.toJSON { inherit declaredButMissing inconsistent; }
      }"
    else
      true;

in
{
  inherit
    annotate
    buildEntry
    buildEntrySet
    composeBuildProducers
    composeEvaluationCompleteProducers
    composeRouteProducers
    evaluationComplete
    evaluationCompleteSet
    mkHestiaChecks
    mkHestiaJobs
    mkBuildProducer
    systemNames
    targets
    validateCheckManifest
    validateEvaluationCompleteDefinitions
    ;
}

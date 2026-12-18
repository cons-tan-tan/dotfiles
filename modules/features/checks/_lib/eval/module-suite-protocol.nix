{ lib }:
let
  duplicateValues = import ../../../../_lib/duplicate-names.nix { inherit lib; };
  failureCase = import ./failure-case.nix { inherit lib; };

  hasExactFields = fields: value: builtins.isAttrs value && builtins.attrNames value == fields;

  validMetadata =
    meta:
    hasExactFields [
      "checkName"
      "execution"
      "hestiaGroup"
    ] meta
    && builtins.isString meta.checkName
    && builtins.match "^[a-z0-9][a-z0-9-]*$" meta.checkName != null
    && (
      if meta.execution == "build" then
        builtins.isString meta.hestiaGroup && meta.hestiaGroup != ""
      else
        meta.execution == "evaluation-complete" && meta.hestiaGroup == null
    );

  validTest = hasExactFields [
    "expected"
    "expr"
  ];
  validFailureCase =
    test:
    hasExactFields [
      "expectedFragments"
      "expression"
    ] test
    && builtins.isList test.expectedFragments
    && test.expectedFragments != [ ]
    && builtins.all failureCase.validFragment test.expectedFragments;

  validateFixture =
    path: fixture:
    let
      inherit (fixture) meta tests failureCases;
      testNames = builtins.attrNames tests;
      failureCaseNames = builtins.attrNames failureCases;
      invalidTestNames = builtins.filter (name: !lib.hasPrefix "test" name) testNames;
      invalidTests = builtins.filter (name: !validTest tests.${name}) testNames;
      invalidFailureNames = failureCase.invalidNames failureCaseNames;
      invalidFailureCases = builtins.filter (
        name: !validFailureCase failureCases.${name}
      ) failureCaseNames;
    in
    if !builtins.isAttrs fixture then
      throw "${toString path} must return an attribute set"
    else if
      builtins.attrNames fixture != [
        "failureCases"
        "meta"
        "tests"
      ]
    then
      throw "${toString path} must contain exactly failureCases, meta, and tests"
    else if !validMetadata meta then
      throw "${toString path} has invalid Module suite metadata"
    else if !builtins.isAttrs tests || testNames == [ ] then
      throw "${toString path} must define at least one positive test"
    else if invalidTestNames != [ ] then
      throw "${toString path} contains invalid positive test names: ${builtins.toJSON invalidTestNames}"
    else if invalidTests != [ ] then
      throw "${toString path} contains invalid positive tests: ${builtins.toJSON invalidTests}"
    else if !builtins.isAttrs failureCases then
      throw "${toString path} failureCases must be an attribute set"
    else if meta.execution == "evaluation-complete" && failureCaseNames != [ ] then
      throw "${toString path} evaluation-complete suites cannot define failure cases"
    else if invalidFailureNames != [ ] then
      throw "${toString path} contains invalid failure case names: ${builtins.toJSON invalidFailureNames}"
    else if invalidFailureCases != [ ] then
      throw "${toString path} contains invalid failure cases: ${builtins.toJSON invalidFailureCases}"
    else
      null;

  validateSuiteIdentities =
    entries:
    let
      paths = map (entry: toString entry.path) entries;
      checkNames = map (entry: entry.fixture.meta.checkName) entries;
      duplicatePaths = duplicateValues paths;
      duplicateCheckNames = duplicateValues checkNames;
    in
    if duplicatePaths != [ ] then
      throw "Module suite paths must be unique: ${builtins.toJSON duplicatePaths}"
    else if duplicateCheckNames != [ ] then
      throw "Module suite check names must be unique: ${builtins.toJSON duplicateCheckNames}"
    else
      null;
in
{
  inherit validateFixture validateSuiteIdentities;
}

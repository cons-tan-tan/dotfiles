{ lib }:
let
  duplicateValues = import ../../../../_lib/duplicate-names.nix { inherit lib; };

  validFragment =
    fragment:
    builtins.isString fragment
    && builtins.match "[[:space:]]*" fragment == null
    && !lib.hasInfix "\n" fragment
    && builtins.stringLength fragment <= 256;

  validateFixture =
    path: fixture:
    if !builtins.isAttrs fixture then
      throw "${toString path} must return an attribute set"
    else
      let
        rootNames = builtins.attrNames fixture;
        meta = fixture.meta or null;
        tests = fixture.tests or null;
        failureCases = fixture.failureCases or null;
        testNames = if builtins.isAttrs tests then builtins.attrNames tests else [ ];
        failureCaseNames = if builtins.isAttrs failureCases then builtins.attrNames failureCases else [ ];
        invalidTestNames = builtins.filter (name: !lib.hasPrefix "test" name) testNames;
        invalidTests = builtins.filter (
          name:
          let
            testCase = tests.${name};
          in
          !(
            builtins.isAttrs testCase
            &&
              builtins.attrNames testCase == [
                "expected"
                "expr"
              ]
          )
        ) testNames;
        invalidFailureNames = builtins.filter (
          name: builtins.match "^[a-z][A-Za-z0-9]*$" name == null
        ) failureCaseNames;
        invalidFailureCases = builtins.filter (
          name:
          let
            testCase = failureCases.${name};
          in
          !(
            builtins.isAttrs testCase
            &&
              builtins.attrNames testCase == [
                "expectedFragments"
                "expression"
              ]
            && builtins.isList testCase.expectedFragments
            && testCase.expectedFragments != [ ]
            && builtins.all validFragment testCase.expectedFragments
          )
        ) failureCaseNames;
      in
      if
        rootNames != [
          "failureCases"
          "meta"
          "tests"
        ]
      then
        throw "${toString path} must contain exactly failureCases, meta, and tests"
      else if
        !(builtins.isAttrs meta)
        ||
          builtins.attrNames meta != [
            "checkName"
            "execution"
            "hestiaGroup"
          ]
        || !(builtins.isString meta.checkName)
        || builtins.match "^[a-z0-9][a-z0-9-]*$" meta.checkName == null
        || !(builtins.elem meta.execution [
          "build"
          "evaluation-complete"
        ])
        || (meta.execution == "build" && (!(builtins.isString meta.hestiaGroup) || meta.hestiaGroup == ""))
        || (meta.execution == "evaluation-complete" && meta.hestiaGroup != null)
      then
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

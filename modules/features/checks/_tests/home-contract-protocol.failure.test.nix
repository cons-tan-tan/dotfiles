{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  lib = import (nixpkgsPath + "/lib");
  checksLib = repoRoot + "/modules/features/checks/_lib";
  discovery = import (checksLib + "/test-discovery.nix") { inherit lib; };
  force = value: builtins.deepSeq value true;
  contracts = paths: (discovery.selectRepositoryFiles "/repo" paths).contracts;
  load =
    declaration:
    force (
      import (checksLib + "/home-contract-protocol.nix") {
        context = { };
        name = "demo";
        inherit declaration;
        source = "fixture";
      }
    );
  cases = {
    emptyDiscovery = {
      expression = force (contracts [ ] "Home");
      expectedFragment = "No Feature-owned Home contracts were discovered";
    };
    duplicateName = {
      expression = force (
        contracts [
          "/repo/modules/features/a/_tests/demo.home-contract.nix"
          "/repo/modules/features/b/_tests/demo.home-contract.nix"
        ] "Home"
      );
      expectedFragment = ''Duplicate Feature-owned Home contract names: ["demo"]'';
    };
    duplicatePlatformName = {
      expression = force (
        contracts [
          "/repo/modules/features/a/_tests/demo.platform-contract.nix"
          "/repo/modules/features/b/_tests/demo.platform-contract.nix"
        ] "Platform"
      );
      expectedFragment = ''Duplicate Feature-owned Platform contract names: ["demo"]'';
    };
    missingRequiredArgument = {
      expression = load ({ unavailable }: unavailable);
      expectedFragment = ''requires unavailable Home contract arguments: ["unavailable"]'';
    };
    nonDescriptor = {
      expression = load true;
      expectedFragment = "must return a Home contract descriptor";
    };
    unknownDescriptorField = {
      expression = load {
        describe = _: true;
        expected = _: true;
        extra = true;
      };
      expectedFragment = "must contain exactly describe and expected";
    };
    invalidDescriptorField = {
      expression = load {
        describe = true;
        expected = _: true;
      };
      expectedFragment = "descriptor fields must be functions";
    };
  };
in
if caseName == null then cases else cases.${caseName}.expression

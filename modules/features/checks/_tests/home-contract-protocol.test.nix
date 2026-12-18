{ lib }:
let
  discovery = import ../_lib/test-discovery.nix { inherit lib; };
  files = discovery.selectRepositoryFiles "/repo" [
    "/repo/modules/features/a/_tests/alpha.home-contract.nix"
    "/repo/modules/features/b/_tests/beta.home-contract.nix"
    "/repo/modules/features/b/_tests/alpha.platform-contract.nix"
    "/repo/modules/features/b/ignored.home-contract.nix"
  ];
  load =
    context: declaration:
    import ../_lib/home-contract-protocol.nix {
      inherit context declaration;
      name = "demo";
      source = "fixture";
    };
in
{
  testAcceptsDiscoveredContracts = {
    expr = map (kind: map (entry: entry.name) (files.contracts kind)) [
      "Home"
      "Platform"
    ];
    expected = [
      [
        "alpha"
        "beta"
      ]
      [ "alpha" ]
    ];
  };

  testInjectsOnlyDeclaredArguments =
    let
      contract =
        load
          {
            available = true;
            ignored = true;
          }
          (
            { available }: {
              describe = _: available;
              expected = _: true;
            }
          );
    in
    {
      expr = {
        inherit (contract) name;
        value = contract.describe { };
      };
      expected = {
        name = "demo-home-contract";
        value = true;
      };
    };

  testAllowsOptionalUnavailableArgument = {
    expr =
      (load { } (
        {
          optional ? true,
        }:
        {
          describe = _: optional;
          expected = _: true;
        }
      )).describe
        { };
    expected = true;
  };
}

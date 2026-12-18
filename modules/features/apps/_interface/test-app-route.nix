{ flake, system }:
owner: name: {
  expr = {
    program = flake.apps.${system}.${name}.program;
    validation = toString flake.checks.${system}.app-scripts.entries.${name};
  };
  expected = {
    program = owner.apps.${name}.program;
    validation = toString owner.validationsByName.${name};
  };
}

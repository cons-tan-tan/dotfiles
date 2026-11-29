{ pkgs, schemastore }:
let
  schema = builtins.path { path = "${schemastore}/src/schemas/json/claude-code-settings.json"; };
in
name: source:
pkgs.runCommand name { nativeBuildInputs = [ pkgs.check-jsonschema ]; } ''
  check-jsonschema --schemafile ${schema} ${source}
  cp ${source} $out
''

{
  pkgs,
  schemastore,
}:
let
  schema = "${schemastore}/src/schemas/json/claude-code-settings.json";
in
{
  inherit schema;

  validate =
    name: source:
    pkgs.runCommand name
      {
        nativeBuildInputs = [ pkgs.check-jsonschema ];
      }
      ''
        check-jsonschema --schemafile ${schema} ${source}
        cp ${source} $out
      '';
}

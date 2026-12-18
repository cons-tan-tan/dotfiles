{
  context,
  kind,
  source,
  declaration ? import source,
}:
if !builtins.isFunction declaration then
  declaration
else
  let
    args = builtins.functionArgs declaration;
    missing = builtins.filter (name: !args.${name} && !builtins.hasAttr name context) (
      builtins.attrNames args
    );
  in
  if missing != [ ] then
    throw "${toString source} requires unavailable ${kind} arguments: ${builtins.toJSON missing}"
  else
    declaration (builtins.intersectAttrs args context)

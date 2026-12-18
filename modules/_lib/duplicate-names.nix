{ lib }:
names:
let
  # Store paths can carry context. Strip it only for indexing and report the
  # original strings in first-seen order, even for multiple collisions.
  key = builtins.unsafeDiscardStringContext;
  groups = builtins.groupBy key names;
in
lib.unique (builtins.filter (name: builtins.length groups.${key name} > 1) names)

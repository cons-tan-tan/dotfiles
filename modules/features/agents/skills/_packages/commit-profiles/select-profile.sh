if [[ $# != 2 || $1 != --cwd || -z $2 ]]; then
  printf 'agent-skill-profile: expected --cwd DIRECTORY\n' >&2
  exit 2
fi

CDPATH='' cd -P -- "$2"
profile_candidates=("$PWD")
# A linked worktree can live outside ghq; the first entry is the main checkout.
if IFS= read -r -d '' profile_worktree < <(git worktree list --porcelain -z 2>/dev/null) && [[ $profile_worktree == 'worktree '* ]]; then
  profile_candidates+=("$(realpath -e -- "${profile_worktree#worktree }")")
fi

profile_roots=$(ghq root --all)
while IFS= read -r profile_root; do
  [[ -n $profile_root ]] || continue
  for profile_scope in "${PROFILE_SCOPES[@]}"; do
    profile_prefix=$(realpath -m -- "$profile_root/$profile_scope")
    for profile_candidate in "${profile_candidates[@]}"; do
      if [[ $profile_candidate == "$profile_prefix" || $profile_candidate == "$profile_prefix/"* ]]; then
        printf 'fine-grained\n'
        exit 0
      fi
    done
  done
done <<<"$profile_roots"
printf 'standard\n'

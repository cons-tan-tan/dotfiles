set -euo pipefail

root=$1
snapshot=$2
shallow=$(git -C "$root" rev-parse --is-shallow-repository)
git clone --quiet --shared --no-checkout --origin origin -- "$root" "$snapshot"
git -C "$snapshot" remote remove origin

# A shallow source disables --shared, so staged blobs may be missing from the clone.
if [[ $shallow == true ]]; then
  git -C "$root" pack-objects --threads=1 --indexed-objects --stdout </dev/null |
    git -C "$snapshot" unpack-objects -q
fi

git -C "$root" ls-files --stage -z |
  git -C "$snapshot" update-index -z --index-info

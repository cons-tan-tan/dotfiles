{
  advisoryDb,
  advisoryDbLastModified,
  ciCheck,
  lib,
  pkgs,
  repoRoot,
  rustCatalog,
}:
let
  rustProjects = rustCatalog.projects;
  applicableRustProjects = builtins.filter (ciCheck.isEnabledOn pkgs.stdenv.hostPlatform.system) rustProjects;
  rustClippyVariants = lib.concatMap (project: project.clippyVariants) applicableRustProjects;
  rustPath = path: repoRoot + "/${path}";
  emptyDiff = {
    missing = [ ];
    stale = [ ];
    duplicate = [ ];
  };
  emptyInventory = {
    manifests = emptyDiff;
    lockfiles = emptyDiff;
  };
  rustInventoryValidation =
    if rustCatalog.inventory == emptyInventory then
      null
    else
      throw "rust project inventory mismatch: ${builtins.toJSON rustCatalog.inventory}";
  rustLockfiles = map (project: project.lock // { path = rustPath project.lock.path; }) rustProjects;

  mkRustClippyCheck =
    {
      checkName,
      package,
      clippyFlags,
    }:
    pkgs.rustPlatform.buildRustPackage {
      pname = "${checkName}-clippy";
      inherit (package) cargoDeps src version;

      nativeBuildInputs = [ pkgs.clippy ];
      auditable = false;
      doCheck = false;

      buildPhase = ''
        runHook preBuild
        cargo clippy --offline --locked ${lib.escapeShellArgs clippyFlags} -- -D warnings
        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall
        touch "$out"
        runHook postInstall
      '';
    };

  rustBuildEntries = lib.concatMap (
    project:
    map (
      variant: lib.nameValuePair variant.checkName (ciCheck.buildEntry project.ciTargets variant.package)
    ) project.buildVariants
  ) applicableRustProjects;
  rustBuildChecks = lib.listToAttrs rustBuildEntries;
  rustTests = pkgs.linkFarm "rust-tests" (lib.mapAttrs (_: entry: entry.value) rustBuildChecks);
  rustClippyChecks = lib.genAttrs' rustClippyVariants (
    variant: lib.nameValuePair variant.checkName (mkRustClippyCheck variant)
  );
  rustClippy = pkgs.linkFarm "rust-clippy" rustClippyChecks;

  ignoredRustAdvisories = lib.concatMap (
    lock: map (advisory: advisory // { inherit (lock) owner; }) lock.ignoredAdvisories
  ) rustLockfiles;
  rustAdvisoryLabel = advisory: "${advisory.owner}:${advisory.id} (reviewed ${advisory.reviewedAt})";
  expiredRustAdvisoriesAt =
    timestamp:
    map rustAdvisoryLabel (
      builtins.filter (advisory: timestamp >= advisory.expiresAt) ignoredRustAdvisories
    );
  rustAdvisoryExpiryContractValidation =
    if
      builtins.all (
        advisory:
        !(builtins.elem (rustAdvisoryLabel advisory) (expiredRustAdvisoriesAt (advisory.expiresAt - 1)))
        && builtins.elem (rustAdvisoryLabel advisory) (expiredRustAdvisoriesAt advisory.expiresAt)
      ) ignoredRustAdvisories
    then
      null
    else
      throw "rust advisory expiry boundary validation failed";
  rustAdvisoryExpiryValidation =
    let
      expired = expiredRustAdvisoriesAt advisoryDbLastModified;
    in
    if expired == [ ] then
      null
    else
      throw "rust advisory exceptions expired for pinned DB: ${builtins.toJSON expired}";
  rustAdvisories = builtins.seq rustAdvisoryExpiryContractValidation (
    builtins.seq rustAdvisoryExpiryValidation (
      pkgs.runCommand "rust-advisories"
        {
          nativeBuildInputs = [ pkgs.cargo-audit ];
        }
        ''
          export CARGO_HOME="$TMPDIR/cargo-home"
          export CARGO_NET_OFFLINE=true
          mkdir -p "$CARGO_HOME"

          first_failure=
          failures=()
          audit_lock() {
            local owner=$1 lockfile=$2 status
            shift 2
            echo "Auditing $owner: $lockfile"
            # Yanked status requires a crates.io registry index, which is not
            # pinned here, so this reproducible gate excludes it. RustSec
            # vulnerabilities and unsound warnings fail. Unmaintained warnings
            # remain visible without being denied.
            cargo-audit audit \
              --color never \
              --db ${advisoryDb} \
              --deny unsound \
              --no-fetch \
              --no-yanked \
              "$@" --file "$lockfile" || {
              status=$?
              first_failure=''${first_failure:-$status}
              failures+=("$owner (exit $status)")
            }
          }

          ${lib.concatMapStringsSep "\n" (
            lock:
            lib.escapeShellArgs (
              [
                "audit_lock"
                lock.owner
                "${lock.path}"
              ]
              ++ lib.concatMap (advisory: [
                "--ignore"
                advisory.id
              ]) lock.ignoredAdvisories
            )
          ) rustLockfiles}

          if [[ -n $first_failure ]]; then
            printf 'Rust advisory checks failed for %s\n' "''${failures[*]}" >&2
            exit "$first_failure"
          fi
          touch "$out"
        ''
    )
  );
  aggregateEntries = {
    rust-clippy = ciCheck.buildEntry (ciCheck.targets.both "rust-and-bats") rustClippy;
    # The advisory database and lockfiles are platform-independent, so a second
    # Darwin build would only duplicate the same source-level decision.
    rust-advisories = ciCheck.buildEntry (ciCheck.targets.linux "rust-and-bats") rustAdvisories;
    rust-tests = ciCheck.buildEntry (ciCheck.targets.both "rust-and-bats") rustTests;
  };
  duplicateCheckNames = rustCatalog.duplicates (
    map (entry: entry.name) rustBuildEntries ++ builtins.attrNames aggregateEntries
  );
  checkNameValidation =
    if duplicateCheckNames == [ ] then
      null
    else
      throw "Rust check names collide with reserved aggregates: ${builtins.toJSON duplicateCheckNames}";
in
ciCheck.mkBuildProducer {
  owner = "Rust checks";
  entries = builtins.seq rustInventoryValidation (
    builtins.seq checkNameValidation (rustBuildChecks // aggregateEntries)
  );
}

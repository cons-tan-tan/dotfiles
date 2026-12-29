let
  overlay = import ../_overlays {
    pin = {
      version = "1.2.3";
      assets.aarch64-darwin = {
        target = "aarch64-apple-darwin";
        hash = "sha256-arm";
      };
      assets.x86_64-darwin = {
        target = "x86_64-apple-darwin";
        hash = "sha256-intel";
      };
    };
    updateScript = "/nix/store/update-watchexec";
  };
  packageFor =
    system:
    (overlay { } {
      lib.sourceTypes.binaryNativeCode = "binary";
      stdenv.hostPlatform = {
        inherit system;
        isDarwin = true;
      };
      stdenvNoCC.mkDerivation = attrs: attrs;
      fetchurl = attrs: attrs;
      watchexec.meta.origin = "prev";
    }).watchexec;
  arm = packageFor "aarch64-darwin";
in
{
  testDerivesMetadataFromPreviousPackage = {
    expr = arm.meta;
    expected = {
      origin = "prev";
      sourceProvenance = [ "binary" ];
    };
  };

  testUsesPinnedReleaseAsset = {
    expr = {
      aarch64 = arm.src;
      x86_64 = (packageFor "x86_64-darwin").src;
    };
    expected = {
      aarch64 = {
        url = "https://github.com/watchexec/watchexec/releases/download/v1.2.3/watchexec-1.2.3-aarch64-apple-darwin.tar.xz";
        hash = "sha256-arm";
      };
      x86_64 = {
        url = "https://github.com/watchexec/watchexec/releases/download/v1.2.3/watchexec-1.2.3-x86_64-apple-darwin.tar.xz";
        hash = "sha256-intel";
      };
    };
  };

  testPublishesPackageOwnedUpdater = {
    expr = arm.passthru;
    expected = {
      updateScript = "/nix/store/update-watchexec";
      updateScriptDescription = "Update pinned Watchexec Darwin release assets";
      updateScriptName = "watchexec";
    };
  };
}

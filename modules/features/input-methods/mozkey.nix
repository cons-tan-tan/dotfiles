{
  flake.modules.darwin.input-methods-mozkey =
    { pkgs, ... }:
    let
      version = "1.3.0";
      installer = pkgs.fetchurl {
        url = "https://github.com/koyasi777/mozkey/releases/download/v${version}/Mozkey_v${version}_macos_universal.pkg";
        hash = "sha256-VnlMa5rwf5f80tNyPdcPuH+5xNYJ67F73czRf7E5quQ=";
      };
    in
    {
      key = "modules/features/input-methods/mozkey.nix#darwin.input-methods-mozkey";

      system.activationScripts.postActivation.text = ''
        mozkey_is_installed() {
          local plist='/Library/Input Methods/Mozc.app/Contents/Info.plist'
          local build
          [[ -f "$plist" ]] || return 1
          [[ $(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$plist") == "${version}" ]] || return 1
          # The installer records CFBundleVersion, and leaves its receipt after uninstall.
          build=$(/usr/bin/plutil -extract CFBundleVersion raw -o - "$plist") || return 1
          /usr/sbin/pkgutil --pkg-info org.mozc.pkg.JapaneseInput | /usr/bin/grep -Fxq "version: $build"
        }

        if ! mozkey_is_installed; then
          echo "Installing Mozkey ${version}..."
          /usr/sbin/installer -pkg "${installer}" -target /
          mozkey_is_installed || { echo "Mozkey ${version} installation could not be verified" >&2; exit 1; }
        fi
      '';
    };
}

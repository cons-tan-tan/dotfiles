# dotfiles

Nix flakeでmacOS、WSL、Linuxの開発環境を宣言的に管理する。WSLではWindows側のcompanion設定も扱う。

## セットアップ

前提はNix（flakes有効）とこのリポジトリのclone。macOSでは[Homebrew](https://brew.sh/)も事前にインストールする。GPG鍵やsecretsが無くてもswitchは完結する。
NixOS以外では、初回にOS側のNix daemon設定を同期する。
`apply-nix-settings`は`/etc/nix/nix.conf`が同じディレクトリの`nix.custom.conf`をincludeしている環境向け。
installerが管理する設定との衝突を避けるため、対応していない構成は自動変更せず停止する。その場合はincludeを追加するか、daemon設定を別管理するか、この手順をskipして`switch`に進む。skipしても構成は適用できるが、このflake向けのbinary cacheとtrusted-user設定はdaemonへ反映されない。

```sh
git clone https://github.com/cons-tan-tan/dotfiles.git ~/ghq/github.com/cons-tan-tan/dotfiles
cd ~/ghq/github.com/cons-tan-tan/dotfiles
nix run .#apply-nix-settings
```

`apply-nix-settings`の案内に従ってNix daemonを再起動してから、構成を適用する。

```sh
nix run .#switch
```

secretsを使う端末の追加手順は[secrets/README.md](secrets/README.md)を参照する。

### NixOS-WSL

既存のflakes対応Nix環境から、Home Manager設定を含むWSLイメージを生成する。

```sh
sudo nix run .#nixosConfigurations.wsl.config.system.build.tarballBuilder
```

生成された`nixos.wsl`をWindows側の任意のディレクトリへコピーし、そのディレクトリで次を実行する。

```powershell
wsl --install --from-file .\nixos.wsl --name NixOS
```

必要なら初回起動後に`passwd`でパスワードを設定する。以後は通常のclone先で`nix run .#switch`を使い、`apply-nix-settings`は実行しない。Windows on Armの構成名は`wsl-aarch64`。

## 日常操作

| コマンド | 内容 |
| --- | --- |
| `nix run .#switch` | ホスト構成をビルドして適用 |
| `nix run .#build` | ホスト構成を適用せずビルドのみ |
| `nix develop -c tack update` | Tack で管理する入力をまとめて更新 |
| `nix run .#update-pins -- --list` | packageごとのupstream同期対象を表示 |
| `nix run .#write-flake` | flake の説明やキャッシュ設定を変更した後に `flake.nix` を再生成 |
| `nix run .#apply-winget` | `switch`後にWindows側のpackage構成を適用（WSLのみ） |

そのほかの公開appは`nix flake show`で確認する。

入力の追加や追従先の変更は `.tack/pins.toml` に記述する。開発シェルで `tack update home-manager` を実行すると、その入力だけを更新し、リビジョンとハッシュを `.tack/pins.lock.json` に記録する。`tack update agent-browser` のようにグループ名を渡すと、スキルのソースと各 OS 向けの CLI をまとめて更新できる。

Tack 本体を更新するには `nix develop -c tack update tack` を実行する。新しいバージョンでリゾルバーの更新を求められたら、`nix develop -c tack init --resolver` で `.tack/default.nix` を更新する。

`bee` や `difit` のように npm の依存関係も更新するパッケージには、`nix run .#update-pins -- bee` を使う。対象を省略すると、使い捨ての clone で全件を更新し、すべて成功してから差分を反映する。`--check` を付けると、更新が必要な場合に差分を反映せず終了コード 1 を返す。GitHub API を使うパッケージの更新には `gh auth login` または `GH_TOKEN` による認証が必要となる。

一通り更新するときは、コミットして作業ツリーをきれいにしてから、次の順に実行する。

```sh
nix run .#update-pins
nix develop -c tack update
nix flake check
nix flake check --no-build --all-systems
```

差分とチェック結果を確認してコミットし、`nix run .#switch`で適用する。

## ライセンス

既定はCC0-1.0([LICENSE](LICENSE))。由来が異なるファイルはsidecar(`.license`)で明示(REUSE準拠)。

# secrets

sops + GPGで暗号化したsecretsを置くディレクトリ。平文はコミットしない。

## 役割分担

- リポジトリにコミットする宣言的secrets(sshの秘匿ホスト断片など)には**sops**を使う。
- リポジトリ外で対話的に管理するパスワードには**gopass**を使う。

## 既存の secret の編集と適用

```shell
# 編集(.sops.yaml の GPG recipient で自動暗号化される)
sops edit secrets/<name>

# 書き込み先とファイルの権限を確認(復号も書き込みもしない)
nix run .#apply-secrets -- --dry-run

# 適用(復号して配置先に書き込む)
nix run .#apply-secrets
```

GPG秘密鍵が未導入のデバイスでは`apply-secrets`は警告だけ出してスキップする
(switchはsecretsに依存しないので、復号できなくても環境構築は完結する)。
ただしmanifestのmissing sourceやunsafe dstはリポジトリ誤りとして失敗する。

## 新しい secret の追加手順

1. `sops edit secrets/<name>`でファイルを作成する。保存時にsopsが`.sops.yaml`の設定に従って暗号化する。
   `sops filestatus secrets/<name>`の出力が`{"encrypted":true}`の場合だけ
   `git add -- secrets/<name>`でステージする。
   Gitで追跡していないファイルはflakeに含まれない。適用前のコミットは不要。
2. `modules/features/security/secrets/_data/manifest.nix`にエントリを追加する。
   `dst`にはホームディレクトリからの相対パスを指定する。
   `dirMode`は書き込み先の直上のディレクトリが既にあっても適用される。
   次の例では`.example`の権限を`700`に変更してよいか確認する。

   ```nix
   { src = "secrets/<name>"; dst = ".example/<name>"; mode = "600"; dirMode = "700"; }
   ```

3. `nix run .#apply-secrets -- --dry-run`でmanifest全体を検査する。
   追加したファイルの`would write`行で書き込み先と権限が`dst`と`mode`の指定どおりか確認する。
   `--dry-run`では復号も書き込みもせず、`dirMode`は表示されない。

   `nix run .#apply-secrets`でmanifest全体を適用する。
   復号やレンダリングに失敗してファイルをスキップしても、終了コードが`0`になることがある。
   `wrote`の後に`--dry-run`と同じ書き込み先が表示されることを確認する。

## SSH config secret

`ssh-private.yaml`は構造をYAMLとして残し、sopsで値だけ暗号化する。
`*_unencrypted`の値は平文のまま残るため、Hostパターンのように構造として
見たいものだけに使う。

```yaml
hosts:
  - host_unencrypted: example
    options:
      HostName: 192.0.2.10
      User: alice
      Port: 22
  - patterns_unencrypted:
      - internal
      - internal.local
    options:
      HostName: internal.example.com
      User: alice
```

`nix run .#apply-secrets`はこれを`~/.ssh/config.d/50-private.conf`の
OpenSSH config断片へレンダリングして配置する。

## ファイル

| ファイル | 復号先 | 内容 |
| --- | --- | --- |
| `ssh-private.yaml` | `~/.ssh/config.d/50-private.conf` | 秘匿ホスト(実 IP・アカウント名等)の ssh config 断片 |

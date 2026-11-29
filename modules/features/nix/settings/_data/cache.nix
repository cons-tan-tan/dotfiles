# 外部バイナリキャッシュの接続情報。Nix settings feature が flake-file と
# daemon 用の設定へ投影する。
{
  numtideSubstituter = "https://cache.numtide.com";
  numtideTrustedPublicKey = "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=";
  nixCommunitySubstituter = "https://nix-community.cachix.org";
  nixCommunityTrustedPublicKey = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
  tackSubstituter = "https://cache.manic.systems";
  tackTrustedPublicKey = "cache.manic.systems-1:s6OZanN8Us8vRi0jVivP3qlMn0cYHBjBALKrNe5nH8s=";
}

# my dot files

## setup
```
$ git clone https://github.com/m19cmjigen/dotfiles.git
$ ./scripts/bootstrap
```

### Neovim の初回セットアップ（要 Deno、Node.js、JDK 21 以上）
```
$ brew install jdtls ripgrep
```
1. Neovim を起動して「state を更新しました」と出たら再起動する
2. `:DppInstall` を実行し、完了したら再起動する
3. `:DevToolsInstall` を実行し、完了したら `:DevParsersInstall` を実行する

### Neovim のプラグイン追加
1. `nvim/plugins.toml` に追加して保存する
2. Neovim を再起動し、`:DppInstall` を実行する
3. もう一度再起動する

## TODO
* wgetなどのコマンドがないときに、自動インストール or エラーハンドリング 

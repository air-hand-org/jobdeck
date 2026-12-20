# ローカル開発

## 環境

下記OSで動作することを確認済みです。

- Ubuntu 26.04
- Ubuntu 24.04

## 事前条件

下記のツールが必要になるため、セットアップしてください。

- make
- docker
- gh
- mise https://mise.jdx.dev/getting-started.html
- aqua https://aquaproj.github.io/docs/install

ツール類は可能な限りmise, aquaで指定バージョンをインストールできるようにしています。

ghについてはgh auth loginでログインしておく必要があります。

## セットアップ

リポジトリをクローンした後、下記を実行すると必要なツールがインストールされます。

```sh
make setup
```

下記で`environments/production.yaml`を元に本番デプロイされているバージョンのコンテナイメージでローカル環境に展開されます。

```sh
make run
```

## 手元でソースビルドして確認する場合

ビルドするために、事前にNuGet Packagesにアクセス向けの `read:packages` GitHub classic PATを作成して `.env.local` ファイルを下記の形式で作成する必要があります。

```dotenv
GITHUB_PACKAGES_TOKEN=<your-classic-PAT>
```

下記にて、本リポジトリのservices以下に各サービスのリポジトリをクローンしつつ、ソースビルドした状態で展開できます。

```sh
make clone-service-repo
USE_LOCAL=true make run
```

### ローカルのフラグ管理画面（オプション）

管理画面も起動する場合は、`make clone-service-repo` の後に次を実行します。既に `services/admin-ui` がある場合、チェックアウトは変更しません。

```sh
make clone-admin-ui
USE_LOCAL=true make run
```

Aspire ダッシュボードの `admin-ui` のリンク、または http://127.0.0.1:5187/flags を開きます。
初回起動時に `services/admin-ui/flags.example.json` から Git 管理外の `services/admin-ui/flags.json` を作成します。既存のファイルは上書きしません。
管理画面は認証なしの開発専用サービスで、ループバックにのみバインドします。プロキシで公開しないでください。
管理画面のチェックアウトは任意で、通常のコンテナ起動や E2E テストに管理画面のイメージは不要です。

## テスト

ブラウザテストを下記のコマンドで実行できます。

```sh
# コンテナイメージ版
make cs-test

# ソースビルド版
USE_LOCAL=true make cs-test
```

## Makefileについて

```sh
make build
make test
make lint
make fmt
```

基本的にMakefileを一連の開発フローで使うようにしています。

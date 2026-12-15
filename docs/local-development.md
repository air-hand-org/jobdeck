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
(cd services/ui && mise exec -- make setup)
USE_LOCAL=true make run
```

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

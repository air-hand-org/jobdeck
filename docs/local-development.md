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

`CI=true` のときだけ浅いクローンを使います。ローカルでは既存の浅いクローンも再実行時に全履歴を取得します。初期状態は指定タグの detached HEAD なので、開発するサービスのディレクトリで `git switch main` を実行してください。

### ローカルのフラグ管理画面（オプション）

管理画面は `Development` の Aspire で `ENABLE_ADMIN_UI=true` を指定したときだけ起動します。コンテナ版とソース版のどちらでも、専用の YARP プロキシを使います。

```sh
# コンテナ版
ENABLE_ADMIN_UI=true make run

# ソース版（admin-ui も他のサービスと同じコマンドで取得）
make clone-service-repo
ENABLE_ADMIN_UI=true USE_LOCAL=true make run
```

Aspire ダッシュボードの `admin-ui` のリンク、または https://localhost:7056/flags を開きます。
管理画面は GCS エミュレーターの `jobdeck-flags` バケットと `flags.json` が存在しない場合に初期化します。既定では Docker ボリュームに保存され、`UseVolumes=false` を指定するとコンテナの再作成時にデータが失われます。
両モードとも `STORAGE_EMULATOR_HOST` は Aspire が設定します。フラグの読み書きに Google Cloud の権限や ADC は不要です。
管理画面には認証がありません。ローカル開発専用とし、LAN や外部に公開しないでください。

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

# JobDeck

JobDeckはローカルファーストなHTTPジョブ実行環境です。

AspireでUI、API、Worker、RDB、Queueなどの依存関係を起動して動作確認ができるようになっています。

また、公開環境として https://jobdeck.app.air-hand.com/ をGCPで構築しています。

## Development

ローカル環境のセットアップについては [Local Development](docs/local-development.md) をご確認ください。

## ADR

主要な設計判断は [Architecture Decision Record](docs/adr) に記載しています。

## System Architecture & Sequence

システム設計図、主要処理のシーケンスは https://air-hand-org.github.io/jobdeck で公開しています。

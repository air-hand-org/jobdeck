# ADR-005: AIエージェントの権限分離を実現する

## ステータス
Accepted

## 背景、課題、制約
一般的なAIエージェントの場合、ローカルマシンで動作させることが多く、権限分離が難しい。

個別のコマンド実行を逐一承認するのも負荷が高く、他方で一切の承認を不要にして動作させることもリスクを考えると避けたい。

また、権限以外にも、自前の認証をAIが使うために、AIと人間を区別することができない。

## 決定事項
以下の設計とした。

- 常駐AIエージェント hermes-agent を隔離した環境に導入する
- 外部サービスの権限は可能な限りエージェント専用のものを使う
  - 例として、GitHubの権限は開発者自身のPATではなく、GitHub Appを使うようにする

```mermaid
flowchart LR
    H(["👤 air-hand"])

    subgraph PC["個人PC"]
        C["ブラウザ / CLI"]
    end

    subgraph HOST["AIエージェント専用環境"]
        A["🤖 hermes-agent"]
    end

    G["GitHub"]

    H --> C
    C -->|"User: air-hand"| G
    A -->|"GitHub App: air-hand-agent"| G

    style PC fill:transparent,stroke:gray,stroke-dasharray:5 5
    style HOST fill:transparent,stroke:gray,stroke-dasharray:5 5
```

## 検討した代替案
なし

## メリット、デメリット、受容したリスク

### Pros
- AIと自身のIdentityが分離できるため、GitHub Rulesetを利用してAIによる変更には人間の承認を必須とすることができる
- GitHub Appのため、細かい権限設定をしつつ、user, orgどちらにもApp一つで権限付与が可能
- 隔離した環境によっては常時稼働できるため、SlackやDiscordなどのチャットサービスを通じて複数のタスクを並列で対応させることができる
- チャットサービスのAPIを用いることで、AIエージェントのエンドポイントをインターネットに露出せずに、CIなどの自動フローに組み込むことも可能

### Cons
- 自律型エージェントのため、逐一承認するパターンと比較して意図しない操作による事故が発生するリスクがある
  - リスクを許容できる範囲の権限のみを付与する
- 新たに用意する場合、隔離環境の運用コストが増える
  - 個人PC上のファイルアクセスを防ぎ、外部サービスへのアクセスを制限することが目的なので許容する
- 外部サービスや既存ツールによってはエージェント専用の認証方式を利用するための追加実装が必要となる
  - GitHub App認証については [gh-app](https://github.com/air-hand-org/gh-app) で対応した

## 実装後に判明したこと
なし

## 将来的な改善案
なし

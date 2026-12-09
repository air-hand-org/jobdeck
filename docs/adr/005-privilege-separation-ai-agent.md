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
    H(["👤 Human"])

    subgraph PC["Personal PC"]
        C["Browser / CLI"]
    end

    subgraph HOST["Agent Host"]
        A["🤖 Hermes-agent"]
    end

    G["GitHub"]

    H --> C
    C -->|"User: air-hand"| G
    A -->|"GitHub App: air-hand-agent"| G

    style PC fill:transparent,stroke:gray,stroke-dasharray:5 5
    style HOST fill:transparent,stroke:gray,stroke-dasharray:5 5
```
```mermaid
C4Deployment
    title Privilege Separation between Human and AI Agent

    Person(human, "Human")

    Deployment_Node(pc, "Personal PC", "Physical Machine") {
        Container(client, "GitHub Client", "Browser / CLI")
    }

    Deployment_Node(agent_host, "Agent Host", "Physical Machine") {
        Container(hermes, "Hermes-agent", "AI Agent")
        Agent(agent, "AI")
    }

    System_Ext(github, "GitHub")

    Rel(human, client, "Uses")
    Rel(client, github, "air-hand", "User Account")
    Rel(hermes, github, "air-hand-agent", "GitHub App")
`````

## 検討した代替案
なし

## メリット、デメリット、受容したリスク

### Pros
- AIと自身のIdentityが分離できるため、GitHub RulesetなどでAIのみ承認必須とすることができる
- GitHub Appのため、細かい権限設定をしつつ、user, orgどちらにもApp一つで権限付与が可能
- 隔離した環境によっては常時稼働できるため、SlackやDiscordなどのチャットサービスを通じて複数のタスクを並列で対応させることができる
- チャットサービスのAPIを用いることで、インターネットに露出せずにCIなどの自動フローに組み込むことも可能

### Cons
- hermes-agentでGitHub Appを使った公式プラグインやツールがない
  - [gh-app](https://github.com/air-hand-org/gh-app) CLIを自作して対処した

## 実装後に判明したこと
なし

## 将来的な改善案
なし

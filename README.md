# ci-templates

Reusable GitHub Actions workflows and standardized `Dockerfile` templates designed for clarity, minimal caller boilerplate, and strict separation between **CI/build** and **deployment targets**.

Caller repositories stay small (~20–35 lines per workflow) while complex Buildx, caching, tagging, and notification logic lives here in one maintained place.

---

## Architecture

```text
  Code Repo (PR / Push / Dispatch)
        │
        ├──▶ [1. CI Check]        ci-node.yml / ci-python.yml / ci-flutter.yml
        │
        ├──▶ [2. Build & Push]    docker-publish.yml ──▶ OCI Registry (GHCR)
        │         └── outputs: image, primary_tag, tags, digest
        │
        └──▶ [3. Optional Deploy] (choose per target server)
                  ├── deploy-gitops-bump.yml   ──▶ Kubernetes / ArgoCD (GitOps tag bump)
                  ├── deploy-compose-ssh.yml   ──▶ Docker Compose host over SSH
                  └── deploy-dokku-ssh.yml     ──▶ Dokku PaaS host over SSH
```

Zero secrets, server addresses, or organization assumptions live inside this repository.

---

## Contents

| Component | Path | Documentation |
| :--- | :--- | :--- |
| Reusable CI Workflows (`node`, `python`, `flutter`) | [.github/workflows/](.github/workflows/) | [docs/workflows.md](docs/workflows.md) |
| OCI Image Publisher + Telegram/Slack Notifications | [.github/workflows/docker-publish.yml](.github/workflows/docker-publish.yml) | [docs/workflows.md](docs/workflows.md#docker-publishyml) |
| Deployment Connectors (`gitops`, `compose`, `dokku`) | [.github/workflows/](.github/workflows/) | [docs/workflows.md](docs/workflows.md#deployment-connectors) |
| Reference Dockerfiles (7 stacks + Nginx SPA config) | [dockerfiles/](dockerfiles/) | [docs/dockerfiles.md](docs/dockerfiles.md) |
| Local Validation & Contract Tests | [Makefile](Makefile), [tests/](tests/) | [Contributing / Validation](#local-validation) |

---

## Quick Start

> [!IMPORTANT]
> **Cross-organization callers:** GitHub Actions does **not** forward secrets through `secrets: inherit` across different user accounts or GitHub organizations. Always pass `secrets:` explicitly when calling from an external organization.

### 1. Python Worker (`uv`) -> GHCR -> ArgoCD GitOps Bump

```yaml
# .github/workflows/ci.yml
name: CI
on: [pull_request, push]
jobs:
  ci:
    uses: astakhovaskold/ci-templates/.github/workflows/ci-python.yml@v1
    with:
      mypy_path: src/
```

```yaml
# .github/workflows/release.yml
name: Release
on:
  push:
    branches: [main]
  workflow_dispatch:
permissions:
  contents: read
  packages: write
jobs:
  publish:
    uses: astakhovaskold/ci-templates/.github/workflows/docker-publish.yml@v1
    with:
      tag_latest_on_default: true
      notify_on: always
    secrets:
      TELEGRAM_BOT_TOKEN: ${{ secrets.TELEGRAM_BOT_TOKEN }}
      TELEGRAM_CHAT_ID: ${{ secrets.TELEGRAM_CHAT_ID }}

  deploy:
    needs: publish
    uses: astakhovaskold/ci-templates/.github/workflows/deploy-gitops-bump.yml@v1
    with:
      infra_repo: owner/server-infra
      values_file: projects/my-worker/values.yaml
      service_name: worker
      new_tag: ${{ needs.publish.outputs.primary_tag }}
      notify_on: always
    secrets:
      INFRA_DEPLOY_KEY: ${{ secrets.INFRA_DEPLOY_KEY }}
      TELEGRAM_BOT_TOKEN: ${{ secrets.TELEGRAM_BOT_TOKEN }}
      TELEGRAM_CHAT_ID: ${{ secrets.TELEGRAM_CHAT_ID }}
```

### 2. Node.js Monorepo Service (External Organization + Build Environment)

```yaml
# .github/workflows/release-ui.yml
name: Release UI
on:
  workflow_dispatch:
permissions:
  contents: read
  packages: write
jobs:
  publish:
    uses: astakhovaskold/ci-templates/.github/workflows/docker-publish.yml@v1
    with:
      image_name: web-ui
      context: apps/ui
      dockerfile: apps/ui/Dockerfile
      environment: production-ui
      build_args: |
        NEXT_PUBLIC_API_URL=https://api.example.com
    secrets:
      GHCR_TOKEN: ${{ secrets.GHCR_WRITE_TOKEN }}
      BUILD_SECRETS: ${{ secrets.BUILD_SECRETS }}
      TELEGRAM_BOT_TOKEN: ${{ secrets.TELEGRAM_BOT_TOKEN }}
      TELEGRAM_CHAT_ID: ${{ secrets.TELEGRAM_CHAT_ID }}
```

### 3. Flutter Linux PR Verification

```yaml
# .github/workflows/ci.yml
name: Flutter CI
on: [pull_request, push]
jobs:
  ci:
    uses: astakhovaskold/ci-templates/.github/workflows/ci-flutter.yml@v1
```

---

## Notifications

`docker-publish.yml`, `deploy-gitops-bump.yml`, `deploy-compose-ssh.yml`, and `deploy-dokku-ssh.yml` send notifications out of the box when secrets are configured:

- **Telegram:** pass both `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID`
- **Slack:** pass `SLACK_WEBHOOK_URL`

If omitted, notifications cleanly skip. Control trigger behavior with `notify_on: failure | always | never` (default: `failure`).

---

## Local Validation

Validate YAML syntax, workflow contracts, and Dockerfile security rules locally:

```bash
make validate
```

Release updates with `v1` rolling major tag alongside semver tags (`v1.0.0`). See [LICENSE](LICENSE).

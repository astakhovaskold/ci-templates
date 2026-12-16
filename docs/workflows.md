# Workflows Reference

All reusable workflows live in [.github/workflows/](../.github/workflows/) and are invoked via `astakhovaskold/ci-templates/.github/workflows/<file>@v1`.

---

## CI Workflows

### `ci-node.yml`

Runs dependency installation, optional database migrations, typecheck, lint, tests, and build for `yarn` (v1 or Corepack v4+), `pnpm`, and `npm`.

| Input | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `working_directory` | string | `'.'` | Subdirectory for commands (`apps/ui`, etc.) |
| `node_version` | string | `'22'` | Node.js version |
| `package_manager` | string | `'yarn'` | `yarn`, `pnpm`, or `npm` |
| `pnpm_version` | string | `''` | Optional override; leave empty to use `packageManager` in `package.json` |
| `corepack` | boolean | `false` | Enable Corepack before install (ignored when `package_manager == 'pnpm'`) |
| `install_cmd` | string | `''` | Override default frozen install command |
| `lint_cmd` | string | `''` | Lint command (skipped when empty) |
| `lint_blocking` | boolean | `true` | Set `false` for report-only lint (`continue-on-error`) |
| `typecheck_cmd` | string | `''` | Typecheck command (skipped when empty) |
| `test_cmd` | string | `''` | Test command (skipped when empty) |
| `build_cmd` | string | `''` | Build command (skipped when empty) |
| `env_vars` | string | `''` | Multiline `KEY=VALUE` exported to `GITHUB_ENV` |
| `postgres_image` | string | `''` | Optional Postgres image (auto-exports `DATABASE_URL`) |
| `db_name` | string | `'app_ci'` | Database name for `postgres_image` |
| `postgres_image` | string | `''` | Optional container image (e.g. `postgres:16`, `postgis/postgis:17-3.5`) |
| `db_name` | string | `'app_ci'` | Database created when `postgres_image` is set |
| `db_migrate_cmd` | string | `''` | Migration command run after Postgres becomes ready on `127.0.0.1:5432` |

### `ci-python.yml`

Supports `uv` (default) and `pip` projects with `ruff`, `mypy`, and `pytest`.

| Input | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `working_directory` | string | `'.'` | Subdirectory for commands |
| `python_version` | string | `''` | Explicit version (defaults to `.python-version` or `3.12`) |
| `package_manager` | string | `'uv'` | `uv` or `pip` |
| `run_ruff_check` | boolean | `true` | Run `ruff check .` |
| `run_ruff_format` | boolean | `true` | Run `ruff format --check .` |
| `mypy_path` | string | `''` | Target path for `mypy` (empty skips) |
| `test_cmd` | string | `'pytest'` | Test command (empty skips) |
| `env_vars` | string | `''` | Multiline `KEY=VALUE` exported to `GITHUB_ENV` |
| `postgres_image` | string | `''` | Optional Postgres image (auto-exports `DATABASE_URL`) |
| `db_name` | string | `'app_ci'` | Database name for `postgres_image` |

### `ci-flutter.yml`

Linux PR/push verification for Flutter repositories.

| Input | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `working_directory` | string | `'.'` | Subdirectory containing `pubspec.yaml` |
| `java_version` | string | `'17'` | Temurin Java version |
| `flutter_channel` | string | `'stable'` | Flutter SDK channel |
| `run_gen_l10n` | boolean | `true` | Runs `flutter gen-l10n` automatically if `l10n.yaml` exists |
| `analyze_cmd` | string | `'flutter analyze --no-fatal-infos'` | Static analysis command |
| `test_cmd` | string | `'flutter test --exclude-tags=golden'` | Test command |
| `build_bundle` | boolean | `true` | Run `flutter build bundle` |

---

## Container Publishing

### `docker-publish.yml`

Builds with Docker Buildx, caches layers in GitHub Actions cache, pushes to OCI registry, and emits outputs for optional downstream deploy jobs.

**Generated Tags:**
- `sha-<7-char-commit>` (`primary_tag`, deterministic immutable release tag)
- Normalized branch name (e.g., `main`, `develop`)
- Semver tags `X.Y.Z` and `vX.Y.Z` on Git tags matching `vX.Y.Z`
- `latest` when `tag_latest_on_default: true` on repository default branch

| Input | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `image_name` | string | `''` | Repository path without registry (defaults to lowercase `<owner>/<repo>`) |
| `registry` | string | `'ghcr.io'` | Target OCI registry |
| `registry_username` | string | `''` | Registry login user (defaults to `github.actor`) |
| `context` | string | `'.'` | Docker build context |
| `dockerfile` | string | `'./Dockerfile'` | Path to Dockerfile |
| `cache_scope` | string | `''` | GHA cache scope |
| `platforms` | string | `'linux/amd64'` | Target platforms |
| `tag_latest_on_default` | boolean | `false` | Also tag `latest` on default branch |
| `build_args` | string | `''` | Multiline `KEY=VALUE` passed as Docker `--build-arg` |
| `notify_on` | string | `'failure'` | `failure`, `always`, or `never` |
| `environment` | string | `''` | Optional GitHub Environment holding build vars/secrets |

**Secrets (all optional):** `GHCR_TOKEN`, `BUILD_SECRETS` (BuildKit `--secret` lines), `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`, `SLACK_WEBHOOK_URL`.

**Outputs:** `image`, `primary_tag`, `tags`, `digest`.

---

## Deployment Connectors

### `deploy-gitops-bump.yml`

Clones the target GitOps infrastructure repository via deploy key, verifies `.services.<service_name>.image` exists (`yq -e`), updates `image.tag`, and pushes a commit so ArgoCD reconciles the rollout.

- **Inputs:** `infra_repo` *(req)*, `values_file` *(req)*, `service_name` *(req)*, `new_tag` *(req)*, `target_branch` (`'main'`), `notify_on` (`'failure'`).
- **Secrets:** `DEPLOY_KEY` *(req)*, `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`, `SLACK_WEBHOOK_URL`.

### `deploy-compose-ssh.yml`

Deploys a single service on a remote Docker Compose host over SSH without restarting `depends_on` siblings (`up -d --no-deps`). Credentials travel over SSH stdin rather than CLI arguments.

- **Inputs:** `deploy_path` *(req)*, `compose_service` *(req)*, `image` *(req)*, `tag` *(req)*, `image_env_var` (`'APP_IMAGE'`), `tag_env_var` (`'APP_TAG'`), `env_file` (`'.env'`), `environment` (`'production-deploy'`, `''` skips), `notify_on` (`'failure'`).
- **Variables:** `DEPLOY_SSH_HOST` *(req)*, `DEPLOY_SSH_USER` *(req)*, `DEPLOY_SSH_PORT` (`'22'`), `DEPLOY_GHCR_USERNAME`.
- **Secrets:** `DEPLOY_SSH_PRIVATE_KEY` *(req)*, `DEPLOY_KNOWN_HOSTS`, `DEPLOY_GHCR_READ_TOKEN`, `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`, `SLACK_WEBHOOK_URL`.

### `deploy-dokku-ssh.yml`

Deploys an immutable image digest to Dokku using `dokku git:from-image <app> <image>@<digest>`.

- **Inputs:** `dokku_app` *(req)*, `image` *(req)*, `digest` *(req)*, `environment` (`'production'`, `''` skips), `notify_on` (`'failure'`).
- **Secrets:** `DOKKU_HOST` *(req)*, `DOKKU_SSH_PRIVATE_KEY` *(req)*, `DOKKU_KNOWN_HOSTS` *(req)*, `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID`, `SLACK_WEBHOOK_URL`.

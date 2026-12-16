#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

PASS=0
FAIL=0

assert_ok() {
  local desc="$1"
  shift
  if "$@"; then
    echo "PASS: $desc"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $desc" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_ruby() {
  local desc="$1"
  local file="$2"
  local expr="$3"
  assert_ok "$desc" ruby -ryaml -e "
    doc = YAML.safe_load(File.read(ARGV[0]), permitted_classes: [], aliases: false)
    abort 'YAML is not a mapping' unless doc.is_a?(Hash)
    $expr
  " "$file"
}

echo "=== Core CI Workflows (Task 1.2) ==="

for wf in ci-node.yml ci-python.yml ci-flutter.yml; do
  path=".github/workflows/$wf"
  assert_ok "$wf exists" test -f "$path"
  if [[ -f "$path" ]]; then
    assert_ruby "$wf has workflow_call trigger and read contents permission" "$path" '
      on_block = doc["on"] || doc[true]
      wc = on_block.is_a?(Hash) ? on_block["workflow_call"] : nil
      abort "missing on.workflow_call" unless wc.is_a?(Hash)
      perms = doc["permissions"] || doc.dig("jobs", doc["jobs"].keys.first, "permissions")
      abort "missing contents: read" unless perms.is_a?(Hash) && perms["contents"] == "read"
    '
    assert_ok "$wf contains no hardcoded secrets or real domains" \
      bash -c "! grep -Eiq '(BEGIN .* PRIVATE KEY|ghp_[A-Za-z0-9]+|github_pat_|xoxb-|example\.real)' '$path'"
  fi
done

if [[ -f .github/workflows/ci-node.yml ]]; then
  assert_ruby "ci-node.yml defines required inputs and safe pnpm default" ".github/workflows/ci-node.yml" '
    on_block = doc["on"] || doc[true]
    inputs = on_block.dig("workflow_call", "inputs")
    expected = %w[working_directory node_version package_manager pnpm_version corepack install_cmd lint_cmd lint_blocking typecheck_cmd test_cmd build_cmd env_vars postgres_image db_name db_migrate_cmd]
    missing = expected - inputs.keys
    abort "missing inputs: #{missing}" unless missing.empty?
    abort "node_version default != 22" unless inputs.dig("node_version", "default").to_s == "22"
    abort "package_manager default != yarn" unless inputs.dig("package_manager", "default") == "yarn"
    abort "pnpm_version default must be empty so package.json packageManager does not conflict" unless inputs.dig("pnpm_version", "default").to_s == ""
  '
  assert_ok "ci-node.yml runs postgres conditionally on TCP 127.0.0.1:5432" \
    bash -c "! grep -q 'image: \${{ inputs.postgres_image }}' .github/workflows/ci-node.yml && grep -q 'POSTGRES_DB' .github/workflows/ci-node.yml && grep -Fq -- '-h 127.0.0.1 -p 5432' .github/workflows/ci-node.yml"
fi

if [[ -f .github/workflows/ci-python.yml ]]; then
  assert_ruby "ci-python.yml defines required uv/pip/ruff/mypy/pytest inputs" ".github/workflows/ci-python.yml" '
    on_block = doc["on"] || doc[true]
    inputs = on_block.dig("workflow_call", "inputs")
    expected = %w[working_directory python_version package_manager run_ruff_check run_ruff_format mypy_path test_cmd env_vars postgres_image db_name]
    missing = expected - inputs.keys
    abort "missing inputs: #{missing}" unless missing.empty?
    abort "package_manager default != uv" unless inputs.dig("package_manager", "default") == "uv"
  '
  assert_ok "ci-python.yml runs postgres conditionally on TCP 127.0.0.1:5432" \
    bash -c "! grep -q 'image: \${{ inputs.postgres_image }}' .github/workflows/ci-python.yml && grep -q 'POSTGRES_DB' .github/workflows/ci-python.yml && grep -Fq -- '-h 127.0.0.1 -p 5432' .github/workflows/ci-python.yml"
fi

if [[ -f .github/workflows/ci-flutter.yml ]]; then
  assert_ruby "ci-flutter.yml defines required flutter inputs" ".github/workflows/ci-flutter.yml" '
    on_block = doc["on"] || doc[true]
    inputs = on_block.dig("workflow_call", "inputs")
    expected = %w[working_directory java_version flutter_channel run_gen_l10n analyze_cmd test_cmd build_bundle]
    missing = expected - inputs.keys
    abort "missing inputs: #{missing}" unless missing.empty?
    abort "flutter_channel default != stable" unless inputs.dig("flutter_channel", "default") == "stable"
  '
fi

echo "=== Publish, Notify & Deploy Workflows (Task 1.3) ==="

assert_ok "relative _notify.yml is removed (external callers cannot invoke ./.github/workflows/)" \
  test ! -f .github/workflows/_notify.yml

for wf in docker-publish.yml deploy-gitops-bump.yml deploy-compose-ssh.yml deploy-dokku-ssh.yml; do
  path=".github/workflows/$wf"
  assert_ok "$wf exists" test -f "$path"
  if [[ -f "$path" ]]; then
    assert_ruby "$wf parses as valid workflow_call YAML" "$path" '
      on_block = doc["on"] || doc[true]
      wc = on_block.is_a?(Hash) ? on_block["workflow_call"] : nil
      abort "missing on.workflow_call" unless wc.is_a?(Hash)
    '
    assert_ok "$wf contains no hardcoded secrets or real domains" \
      bash -c "! grep -Eiq '(BEGIN .* PRIVATE KEY|ghp_[A-Za-z0-9]+|github_pat_|xoxb-|example\.real)' '$path'"
    assert_ok "$wf does not invoke relative ./.github/workflows/ calls" \
      bash -c "! grep -Fq './.github/workflows/' '$path'"
    assert_ok "$wf uses inline Telegram/Slack curl notification logic" \
      bash -c "grep -Fq 'api.telegram.org/bot' '$path' && grep -Fq 'SLACK_URL' '$path'"
  fi
done

if [[ -f .github/workflows/docker-publish.yml ]]; then
  assert_ruby "docker-publish.yml defines required inputs, secrets, outputs, and env split" ".github/workflows/docker-publish.yml" '
    on_block = doc["on"] || doc[true]
    wc = on_block["workflow_call"]
    expected_inputs = %w[image_name registry registry_username context dockerfile cache_scope platforms tag_latest_on_default build_args notify_on environment]
    missing_in = expected_inputs - wc["inputs"].keys
    abort "missing inputs: #{missing_in}" unless missing_in.empty?
    expected_secrets = %w[GHCR_TOKEN BUILD_SECRETS TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID SLACK_WEBHOOK_URL]
    missing_sec = expected_secrets - wc["secrets"].keys
    abort "missing secrets: #{missing_sec}" unless missing_sec.empty?
    expected_out = %w[image primary_tag tags digest]
    missing_out = expected_out - wc["outputs"].keys
    abort "missing outputs: #{missing_out}" unless missing_out.empty?
    jobs = doc["jobs"]
    abort "missing publish_default and publish_env jobs for optional environment" unless jobs.key?("publish_default") && jobs.key?("publish_env")
    abort "publish_default must not set environment" if jobs["publish_default"].key?("environment")
    abort "publish_env must set environment" unless jobs["publish_env"].key?("environment")
  '
  assert_ok "docker-publish.yml uses no ssh" \
    bash -c "! grep -Eiq '\bssh\b' .github/workflows/docker-publish.yml"
fi

if [[ -f .github/workflows/deploy-gitops-bump.yml ]]; then
  assert_ruby "deploy-gitops-bump.yml defines repo/file/service/tag inputs and DEPLOY_KEY" ".github/workflows/deploy-gitops-bump.yml" '
    on_block = doc["on"] || doc[true]
    wc = on_block["workflow_call"]
    missing_in = %w[infra_repo values_file service_name new_tag target_branch notify_on] - wc["inputs"].keys
    abort "missing inputs: #{missing_in}" unless missing_in.empty?
    missing_sec = %w[DEPLOY_KEY TELEGRAM_BOT_TOKEN TELEGRAM_CHAT_ID SLACK_WEBHOOK_URL] - wc["secrets"].keys
    abort "missing secrets: #{missing_sec}" unless missing_sec.empty?
  '
  assert_ok "deploy-gitops-bump.yml validates target path before mutating and avoids run-inline inputs" \
    bash -c "grep -Fq 'yq -e' .github/workflows/deploy-gitops-bump.yml && ! grep -Fq '\${{ inputs.target_branch }}' <(awk '/run:/,0' .github/workflows/deploy-gitops-bump.yml)"
fi

if [[ -f .github/workflows/deploy-compose-ssh.yml ]]; then
  assert_ruby "deploy-compose-ssh.yml splits default/env jobs for optional environment" ".github/workflows/deploy-compose-ssh.yml" '
    jobs = doc["jobs"]
    abort "missing deploy_default and deploy_env" unless jobs.key?("deploy_default") && jobs.key?("deploy_env")
    abort "deploy_default must not set environment" if jobs["deploy_default"].key?("environment")
    abort "deploy_env must set environment" unless jobs["deploy_env"].key?("environment")
  '
  assert_ok "deploy-compose-ssh.yml validates DEPLOY_USER and avoids positional \$9 token arg" \
    bash -c "grep -Fq 'DEPLOY_USER:?' .github/workflows/deploy-compose-ssh.yml && ! grep -Fq '\$9' .github/workflows/deploy-compose-ssh.yml && grep -Fq 'printf' .github/workflows/deploy-compose-ssh.yml"
fi

if [[ -f .github/workflows/deploy-dokku-ssh.yml ]]; then
  assert_ruby "deploy-dokku-ssh.yml splits default/env jobs for optional environment" ".github/workflows/deploy-dokku-ssh.yml" '
    jobs = doc["jobs"]
    abort "missing deploy_default and deploy_env" unless jobs.key?("deploy_default") && jobs.key?("deploy_env")
    abort "deploy_default must not set environment" if jobs["deploy_default"].key?("environment")
    abort "deploy_env must set environment" unless jobs["deploy_env"].key?("environment")
  '
fi

echo "=== Documentation Contracts ==="
assert_ok "LICENSE, docs/workflows.md, and docs/dockerfiles.md exist" \
  bash -c "test -f LICENSE && test -f docs/workflows.md && test -f docs/dockerfiles.md"
assert_ok "README.md YAML examples do not use secrets: inherit" \
  bash -c "! awk '/^\`\`\`yaml/,/^\`\`\`$/' README.md | grep -Fq 'secrets: inherit'"
assert_ok "README.md and docs/workflows.md document inputs, outputs, and deploy secrets" \
  bash -c "grep -Fq 'primary_tag' README.md && grep -Fq 'BUILD_SECRETS' docs/workflows.md && grep -Fq 'DEPLOY_KEY' docs/workflows.md && grep -Fq 'DOKKU_SSH_PRIVATE_KEY' docs/workflows.md"

if command -v actionlint >/dev/null 2>&1 && compgen -G ".github/workflows/*.yml" >/dev/null; then
  assert_ok "actionlint passes across workflows" actionlint .github/workflows/*.yml
fi

echo "=== Summary: $PASS passed, $FAIL failed ==="
[[ "$FAIL" -eq 0 ]]

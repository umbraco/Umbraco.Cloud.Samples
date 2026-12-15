#!/usr/bin/env bash
# Runs a Dependabot update job against the repository in the current directory.
#
# Usage: run-dependabot.sh <job-file> <result.jsonl>
#
# Downloads the Dependabot CLI, runs the job with --local (Dependabot reads the files from the
# checkout instead of cloning), and writes the result as JSON lines. Dependabot does not change
# any files itself: apply-updates.sh applies the result to the working tree.
#
# The Dependabot CLI runs the updater in Docker, so the agent needs Docker. The GitHub-hosted
# and Microsoft-hosted ubuntu-latest agents have it.
#
# Environment:
#   DEPENDABOT_CLI_VERSION     Version of the Dependabot CLI, for example v1.99.0. Required.
#   DEPENDABOT_PROVIDER        github or azure. Required: used as source.provider in the job file.
#   DEPENDABOT_REPO            owner/repo (GitHub) or org/project/_git/repo (Azure DevOps). Required.
#   DEPENDABOT_TIMEOUT         Maximum time for the update job (default 20m).
#   LOCAL_GITHUB_ACCESS_TOKEN  Optional. A read-only GitHub token. Dependabot uses it for GitHub API
#                              calls, such as fetching release notes, with a higher rate limit.

set -euo pipefail

job_file="${1:?Usage: run-dependabot.sh <job-file> <result.jsonl>}"
result_file="${2:?Usage: run-dependabot.sh <job-file> <result.jsonl>}"
version="${DEPENDABOT_CLI_VERSION:?Set DEPENDABOT_CLI_VERSION, for example v1.99.0}"
: "${DEPENDABOT_PROVIDER:?Set DEPENDABOT_PROVIDER to github or azure}"
: "${DEPENDABOT_REPO:?Set DEPENDABOT_REPO}"
export DEPENDABOT_PROVIDER DEPENDABOT_REPO
timeout="${DEPENDABOT_TIMEOUT:-20m}"

case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

tool_dir="$(mktemp -d)"
archive="dependabot-${version}-linux-${arch}.tar.gz"
base_url="https://github.com/dependabot/cli/releases/download/${version}"

echo "Downloading Dependabot CLI ${version}"
curl --fail --silent --show-error --location --output "$tool_dir/$archive" "$base_url/$archive"
expected_md5="$(curl --fail --silent --show-error --location "$base_url/$archive.md5" | awk '{print $1}')"
actual_md5="$(md5sum "$tool_dir/$archive" | awk '{print $1}')"
if [[ "$expected_md5" != "$actual_md5" ]]; then
  echo "Checksum mismatch for $archive: expected $expected_md5, got $actual_md5" >&2
  exit 1
fi
tar --extract --gzip --file "$tool_dir/$archive" --directory "$tool_dir" dependabot
"$tool_dir/dependabot" --version

# stdout is the result (JSON lines); the log goes to stderr.
set +e
"$tool_dir/dependabot" update \
  --file "$job_file" \
  --local . \
  --timeout "$timeout" > "$result_file"
exit_code=$?
set -e

# Fail on job errors, so a broken update never looks like "no updates".
errors="$(jq -R -c 'fromjson? | select(.type == "record_update_job_error" or .type == "record_update_job_unknown_error") | .data' "$result_file")"
if [[ -n "$errors" ]]; then
  echo "Dependabot reported errors:" >&2
  echo "$errors" >&2
  exit 1
fi
if [[ $exit_code -ne 0 ]]; then
  echo "Dependabot CLI exited with code $exit_code" >&2
  exit "$exit_code"
fi

count="$(jq -R -c 'fromjson? | select(.type == "create_pull_request")' "$result_file" | wc -l | tr -d ' ')"
echo "Dependabot proposed $count update(s)."

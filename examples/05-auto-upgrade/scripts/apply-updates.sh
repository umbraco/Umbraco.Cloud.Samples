#!/usr/bin/env bash
# Applies the updates from a Dependabot CLI result to the working tree.
#
# Usage: apply-updates.sh <result.jsonl> <metadata-dir>
#
# Writes the updated files of every proposed update (create_pull_request events) to the
# repository in the current directory, and writes the text Dependabot generated to <metadata-dir>:
#
#   title.txt           One line, for example "Bump the umbraco group with 3 updates"
#   body.md             Release notes and the list of updates, for a pull request description
#   commit-message.txt  The commit message
#   summary.md          A short "package: from -> to" list
#
# The working tree is unchanged when there are no updates; check with `git status --porcelain`.

set -euo pipefail

result_file="${1:?Usage: apply-updates.sh <result.jsonl> <metadata-dir>}"
metadata_dir="${2:?Usage: apply-updates.sh <result.jsonl> <metadata-dir>}"
mkdir -p "$metadata_dir"

events="$(mktemp)"
jq -R -c 'fromjson? | select(.type == "create_pull_request") | .data' "$result_file" > "$events"

if [[ ! -s "$events" ]]; then
  echo "No updates. The Umbraco packages are up to date within their major version."
  exit 0
fi

while IFS= read -r event; do
  while IFS= read -r file; do
    path="$(jq -r '(.directory + "/" + .name) | sub("^/+"; "")' <<< "$file")"
    # Only write inside the repository.
    if [[ "$path" == *..* || -z "$path" ]]; then
      echo "Refusing to write outside the repository: $path" >&2
      exit 1
    fi
    if [[ "$(jq -r '.deleted' <<< "$file")" == "true" ]]; then
      rm -f -- "$path"
      continue
    fi
    mkdir -p -- "$(dirname -- "$path")"
    if [[ "$(jq -r '.content_encoding' <<< "$file")" == "base64" ]]; then
      jq -j '.content' <<< "$file" | base64 --decode > "$path"
    else
      jq -j '.content' <<< "$file" > "$path"
    fi
    echo "Updated $path"
  done < <(jq -c '."updated-dependency-files"[]' <<< "$event")
done < "$events"

# With the umbraco group there is one event. If there are more, the text is combined.
jq -r -s 'map(."pr-title") | join("; ")' "$events" > "$metadata_dir/title.txt"
jq -r -s 'map(."pr-body") | join("\n\n---\n\n")' "$events" > "$metadata_dir/body.md"
jq -r -s 'map(."commit-message") | join("\n\n")' "$events" > "$metadata_dir/commit-message.txt"
jq -r -s '[.[].dependencies[] | "- `\(.name)`: \(."previous-version" // "?") → \(.version)"] | unique | .[]' \
  "$events" > "$metadata_dir/summary.md"

echo
cat "$metadata_dir/title.txt"
cat "$metadata_dir/summary.md"

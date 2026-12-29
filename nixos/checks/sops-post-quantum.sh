#!/usr/bin/env bash
# Fail unless every sops recipient in the repo is a post-quantum age key.
#
# Checks two places:
#   1. .sops.yaml creation rules: the recipients that new and re-keyed files get.
#   2. Every sops-encrypted file: the recipients it is actually encrypted to.
#
# Allowed: age recipients starting with "age1pq1" (ML-KEM-768 + X25519 hybrid,
# from `age-keygen -pq`, age >= 1.3). Everything else is rejected: classical
# age keys (age1...), plugin keys such as age1yubikey1..., SSH-derived keys,
# PGP, and cloud KMS / Vault key sources.
#
# Usage: run from the repo root. Needs yq-go and find.
#   bash nixos/checks/sops-post-quantum.sh
#   nix flake check        # runs this as checks.<system>.sops-post-quantum

set -euo pipefail

PQ_PREFIX="age1pq1"
# sops key sources other than age, in both .sops.yaml and file metadata.
NON_AGE_SOURCES='["pgp", "kms", "gcp_kms", "azure_kv", "azure_keyvault", "hc_vault", "hc_vault_transit_uri", "hckms"]'

failures=0
fail() {
  echo "FAIL: $*" >&2
  failures=$((failures + 1))
}

# Print one recipient per line from a stream of strings that may hold several
# comma- or whitespace-separated recipients.
split_recipients() {
  tr ',' '\n' | tr -d ' \t\r' | sed '/^$/d'
}

check_recipients() {
  local source="$1"
  local recipient
  while IFS= read -r recipient; do
    if [[ "$recipient" != "$PQ_PREFIX"* ]]; then
      fail "$source: recipient is not post-quantum: ${recipient:0:24}..."
    fi
  done
}

# 1. .sops.yaml creation rules
if [[ -f .sops.yaml ]]; then
  rules=$(yq 'explode(.) | .creation_rules // [] | length' .sops.yaml)
  for ((i = 0; i < rules; i++)); do
    rule="explode(.) | .creation_rules[$i]"
    label=".sops.yaml creation_rules[$i] ($(yq "$rule | .path_regex // \"<no path_regex>\"" .sops.yaml))"

    non_age=$(yq "[$rule | .. | select(tag == \"!!map\") | keys | .[] | select(. as \$k | $NON_AGE_SOURCES | any_c(. == \$k))] | unique | join(\", \")" .sops.yaml)
    [[ -n "$non_age" ]] && fail "$label: uses non-age key source(s): $non_age"

    recipients=$(yq "[$rule | (.age, (.key_groups[]? | .age)) | select(. != null) | ((select(tag == \"!!seq\") | .[]), select(tag == \"!!str\"))] | .[]" .sops.yaml | split_recipients)
    if [[ -z "$recipients" ]]; then
      fail "$label: has no age recipients"
    else
      check_recipients "$label" <<<"$recipients"
    fi
  done
fi

# 2. Every sops-encrypted YAML/JSON file (identified by a .sops.mac field)
checked=0
while IFS= read -r -d '' file; do
  yq -e '.sops.mac' "$file" >/dev/null 2>&1 || continue
  checked=$((checked + 1))

  non_age=$(yq "[.sops | .. | select(tag == \"!!map\") | to_entries | .[] | select(.key as \$k | $NON_AGE_SOURCES | any_c(. == \$k)) | select(.value != null and .value != []) | .key] | unique | join(\", \")" "$file")
  [[ -n "$non_age" ]] && fail "$file: encrypted with non-age key source(s): $non_age"

  recipients=$(yq '[.sops | .. | select(tag == "!!map") | select(has("recipient")) | .recipient] | .[]' "$file" | split_recipients)
  if [[ -z "$recipients" ]]; then
    fail "$file: has no age recipients"
  else
    check_recipients "$file" <<<"$recipients"
  fi
done < <(find . -path ./.git -prune -o -type f \( -name '*.yaml' -o -name '*.yml' -o -name '*.json' \) ! -name '.sops.yaml' -print0)

if ((failures > 0)); then
  echo "sops-post-quantum: $failures problem(s) found" >&2
  exit 1
fi
echo "sops-post-quantum: OK (.sops.yaml rules and $checked encrypted file(s) use only $PQ_PREFIX recipients)"

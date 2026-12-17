#!/bin/sh
# preflight.sh - show which AWS identity the next commands will run as.
#
# READ-ONLY. Makes exactly two calls: `aws sts get-caller-identity` and
# `aws configure get region` (a local config read). It creates, modifies and
# deletes nothing: no AWS resources, no files, no credentials, no sessions.
#
# Usage:  [AWS_PROFILE=name] [AWS_REGION=region] sh preflight.sh [EXPECTED_ACCOUNT_ID]
#   EXPECTED_ACCOUNT_ID may also come from the environment variable of the same name.
# Exit codes: 0 = identity printed (and matches, if an expected account was given)
#             1 = account does not match the expected account
#             2 = the identity lookup failed (no credentials, expired, network)
set -u

expected="${1:-${EXPECTED_ACCOUNT_ID:-}}"

if ! out=$(aws sts get-caller-identity --output text --query '[Account,Arn]' 2>&1); then
  echo "preflight: identity lookup failed: $out" >&2
  exit 2
fi

account=$(printf '%s\n' "$out" | awk '{print $1}')
arn=$(printf '%s\n' "$out" | awk '{print $2}')
region="${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2>/dev/null)}}"

echo "profile:   ${AWS_PROFILE:-<default credential chain>}"
echo "account:   $account"
echo "principal: $arn"
echo "region:    ${region:-<not set: pass --region on every command>}"

if [ -n "$expected" ] && [ "$expected" != "$account" ]; then
  echo "preflight: MISMATCH - expected account $expected, got $account. Stop." >&2
  exit 1
fi

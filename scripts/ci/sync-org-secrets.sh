#!/usr/bin/env bash
# Exports local sf CLI sfdxAuthUrls for uat and prod directly into GitHub Secrets
# without printing credentials to stdout or clipboard.
set -euo pipefail

REPO="${1:-acme-native-sdlc/native-sdlc}"

push_secret() {
  local alias="$1"
  local secret_name="$2"
  echo "==> Exporting ${alias} -> ${secret_name} (${REPO})..."
  local auth_url
  auth_url=$(sf org display --target-org "${alias}" --verbose --json \
    | node -e 'const d = JSON.parse(require("fs").readFileSync(0, "utf8")); if (!d.result || !d.result.sfdxAuthUrl) { console.error("Missing sfdxAuthUrl"); process.exit(1); } process.stdout.write(d.result.sfdxAuthUrl);')
  printf '%s' "${auth_url}" | gh secret set "${secret_name}" --repo "${REPO}"
}

push_secret "uat" "SF_UAT_AUTH_URL"
push_secret "prod" "SF_PROD_AUTH_URL"

echo "==> Current secrets in ${REPO}:"
gh secret list --repo "${REPO}"

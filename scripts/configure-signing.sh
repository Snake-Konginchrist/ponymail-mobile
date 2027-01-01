#!/usr/bin/env bash
# 仅向指定仓库的受限环境传递密钥，不写日志或命令行参数。
set +x
set -euo pipefail
cd "$(dirname "$0")/.."
repo=Snake-Konginchrist/ponymail-mobile
test "$(gh repo view --json nameWithOwner -q .nameWithOwner)" = "$repo"
git check-ignore -q android/key.properties
get(){ sed -n "s/^$1=//p" android/key.properties; }
file=$(get storeFile)
alias_name=$(get keyAlias)
export STORE_PASS="$(get storePassword)"
test -n "$(get keyPassword)"
fp=$(keytool -exportcert -keystore "$file" -alias "$alias_name" -storepass:env STORE_PASS | shasum -a 256 | cut -d' ' -f1)
test "$fp" = 52bc3090734f56fd78e3c8b8f0955bc919d6bc2d897d5786359adf01d36a3ceb
api="repos/$repo/environments/android-release"
gh api -X PUT "$api" -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true' --silent
if ! gh api "$api/deployment-branch-policies" --jq '.branch_policies[].name' | grep -qx main; then
 gh api -X POST "$api/deployment-branch-policies" -f name=main -f type=branch --silent
fi
put(){ gh secret set "$1" -R "$repo" --env android-release; }
base64 < "$file" | tr -d '\n' | put PM_KEYSTORE_BASE64
for pair in keyAlias:PM_KEY_ALIAS storePassword:PM_STORE_PASSWORD keyPassword:PM_KEY_PASSWORD;do
 printf '%s' "$(get "${pair%:*}")" | put "${pair#*:}"
done
gh secret list -R "$repo" --env android-release --json name -q '.[].name'

#!/usr/bin/env bash
# Render apps the way their ApplicationSets do and validate the result with kubeconform.
#
#   .github/scripts/validate-manifests.sh          # all apps
#   .github/scripts/validate-manifests.sh main     # only apps changed since a git ref
#
# Needs helm, yq, jq and kubeconform.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

K8S_VERSION=$(yq '.spec.kubernetes.version' infra/k8s/operators/tuppr/kubernetes-upgrade.yaml)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/charts" "$TMP/rendered" "$TMP/errors" "$TMP/schemas"
export K8S_VERSION TMP
# Ignore the Helm repositories configured on this machine.
export HELM_REPOSITORY_CONFIG="$TMP/repositories.yaml" HELM_REPOSITORY_CACHE="$TMP/helm-cache"

# --- Select apps. argocd/install is a kustomization with one Helm chart; treat it as an app.
{ find apps infra/k8s -name app-config.yaml -exec dirname {} \; | sort; echo argocd/install; } >"$TMP/apps"
if [[ $# -gt 0 ]]; then
  git -c core.quotePath=false diff --name-only --no-renames --merge-base "$1" >"$TMP/changed"
  # A change to one of these affects how every app is rendered or checked.
  if ! grep -qE '/applicationset\.yaml$|^argocd/applications/|^\.github/(scripts|workflows)/validate-manifests\.|^infra/k8s/operators/tuppr/kubernetes-upgrade\.yaml$' "$TMP/changed"; then
    awk 'NR == FNR { changed[$0]; next }
         { for (f in changed) if (index(f, $0 "/") == 1) { print; next } }' \
      "$TMP/changed" "$TMP/apps" >"$TMP/selected"
    mv "$TMP/selected" "$TMP/apps"
  fi
fi
if [[ ! -s "$TMP/apps" ]]; then
  echo "No app changed, nothing to validate"
  exit 0
fi

# --- Charts ask which APIs the cluster has; offer the ones this repo uses.
find apps infra/k8s -name '*.yaml' -exec awk '
  /^apiVersion:/ { v = $2 } /^kind:/ { print "--api-versions=" v; print "--api-versions=" v "/" $2 }' {} + |
  tr -d "\"'" | sort -u >"$TMP/api-versions"

# --- Render the charts, downloading each distinct one once.
app_chart() { # app -> "repo chart version", or nothing for an app without a chart
  if [[ "$1" == argocd/install ]]; then
    yq '.helmCharts[0] | [.repo, .name, .version] | join(" ")' "$1/kustomization.yaml"
  else
    yq '.app | select(.chart) | [.chartRepo, .chart, .chartVersion] | join(" ")' "$1/app-config.yaml"
  fi
}
chart_dir() { echo "$TMP/charts/$(tr -c 'a-zA-Z0-9.\n' _ <<<"$*")"; }
pull_chart() { # repo chart version
  local dir delay ref=("oci://$1/$2")
  [[ "$1" == https://* ]] && ref=("$2" --repo "$1")
  dir=$(chart_dir "$@")
  for delay in 2 10 0; do
    helm pull "${ref[@]}" --version "$3" --untar --untardir "$dir" >"$dir.log" 2>&1 && return
    rm -rf "$dir"
    sleep "$delay"
  done
}
render() { # app
  local app=$1 chart dir namespace=argocd flags=() flag
  local error="$TMP/errors/${app//\//:}" out="$TMP/rendered/$app"
  chart=$(app_chart "$app" 2>"$error") || return 0
  rm "$error"
  [[ -n "$chart" ]] || return 0
  # shellcheck disable=SC2086 # split into repo, chart and version
  dir=$(chart_dir $chart)
  if [[ ! -d "$dir" ]]; then
    { echo "cannot download chart $chart"; cat "$dir.log"; } >"$error"
    return 0
  fi
  while read -r flag; do flags+=("$flag"); done <"$TMP/api-versions"
  if [[ "$app" != argocd/install ]]; then
    namespace=$(yq '.app.namespace' "$app/app-config.yaml")
    [[ $(yq '.app.skipSchemaValidation' "$app/app-config.yaml") == true ]] && flags+=(--skip-schema-validation)
  fi
  mkdir -p "$out"
  helm template "$(basename "$app")" "$dir"/* --namespace "$namespace" --values "$app/values.yaml" \
    --include-crds --kube-version "$K8S_VERSION" "${flags[@]}" >"$out/chart.yaml" 2>"$out/log" ||
    cp "$out/log" "$error"
}
export -f app_chart chart_dir pull_chart render

while read -r app; do app_chart "$app" 2>/dev/null || true; done <"$TMP/apps" | sort -u |
  xargs -P 8 -L 1 bash -c 'pull_chart "$@"' _
xargs -P 8 -I {} bash -c 'render "$1"' _ {} <"$TMP/apps"

# --- Validate the charts, the raw manifests next to them, and the Argo CD resources.
{
  while read -r app; do
    find "$app" -name '*.yaml' ! -name app-config.yaml ! -name values.yaml ! -name kustomization.yaml
  done <"$TMP/apps"
  find apps infra/k8s -name applicationset.yaml
  find argocd/applications -name '*.yaml' ! -name kustomization.yaml
} | while read -r file; do
  # kubeconform -strict reports an overridden "<<" merge key as a duplicate, so resolve those first.
  if grep -q '<<: ' "$file"; then
    mkdir -p "$TMP/rendered/${file%/*}"
    yq 'explode(.)' "$file" >"$TMP/rendered/$file" 2>"$TMP/errors/${file//\//:}" && rm "$TMP/errors/${file//\//:}"
  else
    echo "$file"
  fi
done >"$TMP/files"
find "$TMP/rendered" -name '*.yaml' -size +0 >>"$TMP/files"

# One run, so each schema is downloaded once. Custom resources use the site from the
# yaml-language-server comments; "master" covers a Kubernetes version not published yet.
for delay in 20 0; do
  tr '\n' '\0' <"$TMP/files" | xargs -0 kubeconform -strict -ignore-missing-schemas -verbose \
    -output json -n 16 -cache "$TMP/schemas" -kubernetes-version "${K8S_VERSION#v}" \
    -schema-location default \
    -schema-location 'https://k8s-schemas.home-operations.com/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
    -schema-location 'https://raw.githubusercontent.com/yannh/kubernetes-json-schema/master/master-standalone-strict/{{.ResourceKind}}{{.KindSuffix}}.json' \
    >"$TMP/result.json" || true # invalid resources are reported below
  grep -q 'failed downloading schema' "$TMP/result.json" || break
  sleep "$delay"
done
jq -e '.resources | length > 0' "$TMP/result.json" >/dev/null || { echo "kubeconform did not run"; exit 1; }

# --- Report.
say() { # level, message on stdin
  if [[ -n "${GITHUB_ACTIONS:-}" ]]; then sed "s/^/::$1::/"; else sed "s/^/$1: /"; fi
}
jq -r '.resources[] | select(.status == "statusSkipped") | "\(.version)/\(.kind)"' "$TMP/result.json" |
  sort | uniq -c | sed 's/^ *\([0-9]*\) \(.*\)/no schema for \2, skipped \1 resource(s)/' | say notice
{
  for error in "$TMP"/errors/*; do
    [[ -e "$error" ]] || continue
    app=${error##*/}
    echo "${app//://}: $(tr '\n' ' ' <"$error")"
  done
  jq -r --arg root "$TMP/rendered/" '.resources[] | select(.status == "statusInvalid" or .status == "statusError")
    | "\(.filename | ltrimstr($root)): \(.kind)/\(.name): \(.msg | gsub("\n"; " "))"' "$TMP/result.json"
} | sort >"$TMP/failures"
say error <"$TMP/failures"
failed=$(sed -E 's#^((apps/[^/]+|infra/k8s/[^/]+|argocd)/[^/:]+).*#\1#' "$TMP/failures" | sort -u | wc -l)
echo "$(wc -l <"$TMP/apps") apps, $(jq -s '[.[].resources[] | select(.kind != "")] | length' "$TMP/result.json") resources, $((failed)) failed apps, ${SECONDS}s"
[[ ! -s "$TMP/failures" ]]

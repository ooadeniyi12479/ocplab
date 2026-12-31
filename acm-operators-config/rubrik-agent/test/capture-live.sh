#!/usr/bin/env bash
# Re-captures test/live-reference.yaml from the rubrik-agent install on the
# logged-in cluster. Only the fields the manifests define are kept: no
# Secrets, no generated metadata, no status, no API-server defaults.
# Requires: oc, jq, yq (mikefarah v4 or the python jq-wrapper).
set -euo pipefail
cd "$(dirname "$0")"
NS=${NS:-rubrik-agent}
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT

meta='{apiVersion, kind, metadata: ({name: .metadata.name} + (if .metadata.namespace then {namespace: .metadata.namespace} else {} end))}'
{
  oc get namespace "$NS" -o json                                   | jq -c "$meta"
  oc get serviceaccount rubrik-agent-sa -n "$NS" -o json           | jq -c "$meta + {imagePullSecrets}"
  oc get role rubrik-agent-rubrikcluster-reader -n "$NS" -o json   | jq -c "$meta + {rules}"
  oc get rolebinding rubrik-agent-rubrikcluster-reader -n "$NS" -o json | jq -c "$meta + {roleRef, subjects}"
  oc get deployment rubrik-appscontroller -n "$NS" -o json | jq -c "$meta + {spec: {
      selector: .spec.selector,
      template: {metadata: {labels: .spec.template.metadata.labels},
                 spec: {serviceAccountName: .spec.template.spec.serviceAccountName,
                        imagePullSecrets: .spec.template.spec.imagePullSecrets,
                        containers: [.spec.template.spec.containers[] | {name, image, securityContext, resources}]}}}}"
} > "$TMP"

{
  echo "# Captured $(date +%Y-%m-%d) from the running install on $(oc whoami --show-server | sed -E 's#https://api\.([^.]+).*#\1#')"
  echo "# (namespace $NS). Generated metadata, status and defaulted fields removed;"
  echo "# no Secrets. test/verify.sh compares overlays against this."
  echo "# Re-capture with: test/capture-live.sh"
  if yq --version 2>&1 | grep -qiE 'mikefarah|version v?4'; then yq -P -p json '.' "$TMP"
  else jq -s '.' "$TMP" | yq -y '.[]'; fi
} > live-reference.yaml

echo "wrote $(grep -c '^kind:' live-reference.yaml) objects to test/live-reference.yaml"

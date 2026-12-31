#!/usr/bin/env bash
# Verifies a rubrik-agent overlay against a reference manifest of the real
# agent (default: test/live-reference.yaml, captured from the running install
# on dell1ocp4sno1 by test/capture-live.sh; an RSC-generated manifest works too).
# Usage: test/verify.sh [overlay-dir] [reference-manifest]
# Requires: oc or kubectl, jq, and yq (either mikefarah v4 or the python jq-wrapper).
# Runs a server-side dry-run only if the cluster is reachable.
set -uo pipefail
cd "$(dirname "$0")/.."

OVERLAY=${1:-overlays/test}
MANIFEST=${2:-test/live-reference.yaml}
EXPECTED_TAG=9.6.1
NS=rubrik-agent
DEPLOY=rubrik-appscontroller
SA=rubrik-agent-sa
ROLE=rubrik-agent-rubrikcluster-reader
KUBECTL=$(command -v oc || command -v kubectl)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
fail=0
pass() { printf '  \033[32mPASS\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=1; }
# check NAME GOT WANT - fails on mismatch AND when either side is empty/null
check(){
  if [ -z "$2" ] || [ "$2" = null ] || [ -z "$3" ] || [ "$3" = null ]; then bad "$1 (empty: got='$2' want='$3')"
  elif [ "$2" == "$3" ]; then pass "$1"; else bad "$1 (got: $2 | want: $3)"; fi; }

# YAML stream -> JSON array, whichever yq flavour is installed
to_json() {
  if yq --version 2>&1 | grep -qiE 'mikefarah|version v?4'; then yq -o=json -I=0 '.' "$1" | jq -s 'map(select(. != null))'
  else yq -c '.' "$1" | jq -s 'map(select(. != null))'; fi; }

echo "== Build $OVERLAY"
if ! $KUBECTL kustomize "$OVERLAY" > "$TMP/out.yaml" 2> "$TMP/err"; then
  cat "$TMP/err"; bad "kustomize build"; exit 1
fi
to_json "$TMP/out.yaml" > "$TMP/r.json"; to_json "$MANIFEST" > "$TMP/m.json"
pass "kustomize build ($(jq length "$TMP/r.json") objects)"

# -S: sort object keys so field order (kustomize reorders) never causes a diff
R() { jq -cS "$1" "$TMP/r.json"; }
M() { jq -cS "$1" "$TMP/m.json"; }
DEP=".[] | select(.kind==\"Deployment\" and .metadata.name==\"$DEPLOY\")"
SAQ=".[] | select(.kind==\"ServiceAccount\" and .metadata.name==\"$SA\")"
ROLEQ=".[] | select(.kind==\"Role\" and .metadata.name==\"$ROLE\")"
RBQ=".[] | select(.kind==\"RoleBinding\" and .metadata.name==\"$ROLE\")"
POD="$DEP | .spec.template.spec"
C0="$POD | .containers[0]"

echo "== Placeholders / version"
if grep -q REPLACE_ME "$TMP/out.yaml"; then bad "REPLACE_ME still present"; else pass "no REPLACE_ME left"; fi
img=$(jq -r "$C0 | .image" "$TMP/r.json")
check "image tag is $EXPECTED_TAG" "${img##*:}" "$EXPECTED_TAG"

echo "== Compare with reference ($MANIFEST)"
kinds='[.[] | .kind + "/" + .metadata.name] | sort'
missing=$(jq -n --argjson r "$(R "$kinds")" --argjson m "$(M "$kinds")" '$m - $r | join(", ")' -r)
[ -z "$missing" ] && pass "every reference object is rendered" || bad "missing from render: $missing"
check "Deployment selector (immutable)" "$(R "$DEP | .spec.selector")"          "$(M "$DEP | .spec.selector")"
check "image"                  "$(R "$C0 | .image")"                    "$(M "$C0 | .image")"
check "container name"         "$(R "$C0 | .name")"                     "$(M "$C0 | .name")"
check "serviceAccountName"     "$(R "$POD | .serviceAccountName")"      "$(M "$POD | .serviceAccountName")"
check "pod imagePullSecrets"   "$(R "$POD | .imagePullSecrets")"        "$(M "$POD | .imagePullSecrets")"
check "SA imagePullSecrets"    "$(R "$SAQ | .imagePullSecrets")"        "$(M "$SAQ | .imagePullSecrets")"
check "container securityContext" "$(R "$C0 | .securityContext")"       "$(M "$C0 | .securityContext")"
check "container resources"    "$(R "$C0 | .resources")"                "$(M "$C0 | .resources")"
check "Role rules"             "$(R "$ROLEQ | .rules")"                 "$(M "$ROLEQ | .rules")"
check "RoleBinding roleRef"    "$(R "$RBQ | .roleRef")"                 "$(M "$RBQ | .roleRef")"
check "RoleBinding subjects"   "$(R "$RBQ | .subjects")"                "$(M "$RBQ | .subjects")"

echo "== Internal consistency"
sel=$(R "$DEP | .spec.selector.matchLabels | to_entries")
tpl=$(R "$DEP | .spec.template.metadata.labels")
jq -en --argjson s "$sel" --argjson t "$tpl" 'all($s[]; $t[.key] == .value)' >/dev/null \
  && pass "selector matches pod template labels" || bad "selector $sel not in template labels $tpl"
ps=$(jq -r "$POD | .imagePullSecrets[]?.name" "$TMP/r.json" | sort -u)
for s in $ps; do
  if jq -e --arg s "$s" '.[] | select((.kind=="Secret" or .kind=="SealedSecret") and .metadata.name==$s)' "$TMP/r.json" >/dev/null; then
    pass "pull secret $s is provided by the overlay"
  else echo "  NOTE pull secret $s not in this overlay (must already exist on the cluster)"; fi
done
wrong=$(R "[.[] | select(.metadata.namespace != null and .metadata.namespace != \"$NS\") | .kind+\"/\"+.metadata.name] | join(\", \")")
[ "$wrong" = '""' ] && pass "all namespaced objects in $NS" || bad "outside $NS ns: $wrong"

echo "== Server-side dry-run"
if $KUBECTL auth can-i create deployments -n "$NS" --request-timeout=5s >/dev/null 2>&1; then
  $KUBECTL apply --dry-run=server -f "$TMP/out.yaml" > "$TMP/dry" 2>&1 && pass "server dry-run" || { cat "$TMP/dry"; bad "server dry-run"; }
else echo "  SKIP cluster not reachable / not logged in"; fi

echo; [ $fail -eq 0 ] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED"
exit $fail

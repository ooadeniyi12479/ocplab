# RSC-provided resources (not in Git yet)

The appscontroller reads its configuration from a **`RubrikCluster`** custom
resource (`rubrikclusters.clusters.kupr.rubrik.com`). On start-up it looks up
the CDM id there and exits if it can't:

```
ERROR setup unable to get cdm id {"error": "the server could not find the requested
resource (get rubrikclusters.clusters.kupr.rubrik.com)"}
```

Both pieces come from Rubrik Security Cloud (RSC → Inventory → Kubernetes →
Add cluster) and are **not** guessed here:

| Resource | Where it goes |
|---|---|
| CRD `rubrikclusters.clusters.kupr.rubrik.com` (and any other `*.kupr.rubrik.com` CRDs) | `base/crds/` – same on every cluster; add to `base/kustomization.yaml` |
| `RubrikCluster` resource (CDM id, RSC endpoint) | `overlays/<cluster>/` – per cluster |
| Registration token / credentials it references | `overlays/<cluster>/*.sealedsecret.yaml` – sealed with `kubeseal --controller-namespace sealed-secrets` |
| Extra RBAC the operator needs (cluster-wide read, snapshots) | `base/rbac.yaml` |

Then remove the `replicas: 0` patch from the cluster's overlay.

## Sample wiring

[`../test/sample-rsc/`](../test/sample-rsc) shows the same layout with a
**sample** manifest ([`../test/sample-rsc-manifest.yaml`](../test/sample-rsc-manifest.yaml)):
the Rubrik objects are real (captured from the live install), the CRD,
RubrikCluster, credentials and extra ClusterRole are **invented**. CI checks it
with `test/verify.sh test/sample-rsc test/sample-rsc-manifest.yaml`. Copy its
files to the destinations above once the real versions arrive.

## Probe results (2026-12-31, dell1ocp4sno1)

The real agent image (9.6.1) was run once as a standalone pod against the
sample CRD and RubrikCluster (all removed afterwards):

| Setup | Agent output |
|---|---|
| no CRD (original state) | `unable to get cdm id … could not find the requested resource (get rubrikclusters.clusters.kupr.rubrik.com)` |
| sample CRD (served as v1, v1beta1, v1alpha1) + sample RubrikCluster `rubrik-cluster` | `unable to get cdm id … no valid RubrikCluster object found` |

So the group/kind/plural are right and the agent can list RubrikClusters with
the existing Role, but it validates the object's content: the field names
(and possibly the object name or a status) must match what RSC generates.
They can't be guessed reliably – wait for the RSC manifest.

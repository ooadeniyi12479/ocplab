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

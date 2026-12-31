# Rubrik Kubernetes agent (appscontroller 9.6.2) – GitOps runbook

Deploys the Rubrik Kubernetes agent – the **appscontroller** operator
(Rubrik KUPR) – to OpenShift with OpenShift GitOps (Argo CD).

The manifests are modelled on the install found on **dell1ocp4sno1**
(namespace `rubrik-agent`, created 2026-11-14), so Argo CD adopts those live
objects unchanged. `test/live-reference.yaml` is a capture of that install and
CI checks every overlay against it.

> **Status:** the agent is deployed with `replicas: 0`. It cannot start until
> the **RubrikCluster CRD and resource** from RSC are added – see
> [`rsc/README.md`](rsc/README.md). Without them it exits with
> `unable to get cdm id … (get rubrikclusters.clusters.kupr.rubrik.com)`.

## Layout

```
rubrik-agent/
├── base/                    Namespace rubrik-agent, SA rubrik-agent-sa, Role/RoleBinding
│                            rubrik-agent-rubrikcluster-reader, Deployment rubrik-appscontroller
│                            (image tag pinned here)
├── overlays/
│   ├── dell1ocp4sno1/       plain Argo CD Application; sealed dockerhub-pull-secret; replicas 0
│   ├── local-cluster/       unused template (the hub runs overlay dell1ocp4sno1; the ApplicationSet skips local-cluster)
│   └── test/                CI fixture
├── rsc/README.md            what RSC must provide (CRD, RubrikCluster, token, extra RBAC)
└── test/
    ├── live-reference.yaml  captured from the running install (no secrets)
    ├── capture-live.sh      re-captures it from the logged-in cluster
    └── verify.sh            render an overlay and compare it with a reference manifest
```

| Object | Name |
|---|---|
| Namespace | `rubrik-agent` (never pruned/deleted by Argo CD) |
| ServiceAccount | `rubrik-agent-sa` |
| Role / RoleBinding | `rubrik-agent-rubrikcluster-reader` – get/list/watch `rubrikclusters.clusters.kupr.rubrik.com` |
| Deployment / container | `rubrik-appscontroller` / `appscontroller` (selector `app: rubrik-appscontroller`, immutable) |
| Image | `docker.io/rubrikinc/appscontroller:9.6.2` (public Docker Hub repo) |
| Pull secret | `dockerhub-pull-secret` - Docker Hub account `spcsng` + access token (SealedSecret per cluster) |
| Security | runs under the default `restricted-v2` SCC |

## How it is deployed

| Cluster | Mechanism |
|---|---|
| dell1ocp4sno1 (no ACM) | Application `rubrik-agent` in [`gitops/argocd/clusters/dell1ocp4sno1`](../../gitops/argocd/clusters/dell1ocp4sno1), child of the `dell1ocp4sno1-cluster-config` root app |
| ACM managed clusters | ApplicationSet in [`gitops/acm/rubrik-agent`](../../gitops/acm/rubrik-agent) – label a cluster `gitops=ocplab` + `backup=rubrik` and add `overlays/<name>` |

Controller RBAC (apply once by hand): [`gitops/rbac/rubrik-agent-rbac.yaml`](../../gitops/rbac/rubrik-agent-rbac.yaml).
Secrets are sealed with the Sealed Secrets controller in namespace
`sealed-secrets` (`kubeseal --controller-namespace sealed-secrets`).

## Starting the agent

1. **Get the RSC manifest** for the cluster (RSC → Inventory → Kubernetes →
   Add cluster). Save it outside the repo – it contains credentials.
2. **Compare** it with the overlay:
   ```bash
   cd acm-operators-config/rubrik-agent
   test/verify.sh overlays/dell1ocp4sno1 ~/Downloads/rsc-dell1ocp4sno1.yaml
   ```
   Every `FAIL` names a value to bring over. If RSC uses a newer image tag,
   change `newTag` in `base/kustomization.yaml` and `EXPECTED_TAG` in `test/verify.sh`.
3. **Add what RSC provides** as listed in [`rsc/README.md`](rsc/README.md):
   CRDs → `base/crds/`, the RubrikCluster resource → the overlay, its
   credentials → a SealedSecret in the overlay, extra RBAC → `base/rbac.yaml`.
4. **Remove the `replicas: 0` patch** from the overlay, open a PR, merge.
   Argo CD rolls it out; check with
   ```bash
   oc get pods -n rubrik-agent
   oc logs -n rubrik-agent deploy/rubrik-appscontroller | tail
   ```
   The cluster should then appear as **Connected** in RSC.

## Another cluster

Copy `overlays/dell1ocp4sno1` to `overlays/<name>` and replace the sealed
pull secret – a SealedSecret only decrypts on the cluster it was sealed for:
see `overlays/local-cluster/secret.example.yaml` for both ways to create it.

## Upgrading
Change `newTag` in `base/kustomization.yaml` and `EXPECTED_TAG` in
`test/verify.sh`; after the rollout, refresh the reference with
`test/capture-live.sh`.

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `unable to get cdm id … rubrikclusters.clusters.kupr.rubrik.com` | RubrikCluster CRD/resource missing – step 3 |
| `ImagePullBackOff` | `dockerhub-pull-secret` missing, sealed for another cluster, or the spcsng access token revoked/expired (also: Docker Hub rate limit) |
| SealedSecret `Synced=False` "already exists" | an unmanaged Secret with that name exists: `oc annotate secret <name> -n rubrik-agent sealedsecrets.bitnami.com/managed=true` |
| `forbidden` errors in the agent log after start-up | operator needs more RBAC – take it from the RSC manifest into `base/rbac.yaml` |
| Argo sync: `attempting to grant RBAC permissions not currently held` | `gitops/rbac/rubrik-agent-rbac.yaml` not applied |

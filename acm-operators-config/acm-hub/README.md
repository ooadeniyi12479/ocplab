# ACM hub on dell1ocp4sno1

Red Hat Advanced Cluster Management (ACM 5.0, channel `release-5.0`) installed
with OLM and managed by Argo CD. It makes dell1ocp4sno1 (single-node
OpenShift 4.22) the ACM hub; ACM registers the hub itself as the managed
cluster `local-cluster`.

| Path | What | Argo CD Application (sync wave) |
|------|------|------|
| `operator/` | Namespace `open-cluster-management`, OperatorGroup, Subscription | `acm-operator` (0) |
| `multiclusterhub/` | `MultiClusterHub` with `availabilityConfig: Basic` (SNO) | `acm-multiclusterhub` (1) |

Both Applications live in `gitops/argocd/clusters/dell1ocp4sno1/` and are
created by the root app `dell1ocp4sno1-cluster-config`.

## One-time prerequisite

The GitOps controller needs rights on `multiclusterhubs`:

```sh
oc apply -f gitops/rbac/argocd-acm-rbac.yaml
```

## Safety

- Everything carries `Prune=false,Delete=false`. Deleting the
  MultiClusterHub uninstalls ACM and detaches every managed cluster, so
  Argo CD never deletes it, even if it is removed from Git.
- `.spec.overrides` on the MultiClusterHub is ignored for diffs (the
  operator fills in defaults there).

## Check

```sh
oc get csv -n open-cluster-management
oc get multiclusterhub -n open-cluster-management   # STATUS: Running
oc get managedcluster                              # local-cluster  True  True
```

## Uninstall (manual, deliberate)

Delete the two Argo CD Applications first (resources stay, `Delete=false`),
then `oc delete multiclusterhub multiclusterhub -n open-cluster-management`,
wait for it to finish, then remove the Subscription and CSV.

## Rubrik agent and local-cluster

The Rubrik agent on this cluster is deployed by the plain Application
`rubrik-agent` (overlay `dell1ocp4sno1`). Do **not** also apply the ACM
ApplicationSet in `gitops/acm/rubrik-agent/` to this hub: it targets
`local-cluster`, which is the same cluster, and two Argo CD apps would fight
over the same objects in namespace `rubrik-agent`. That ApplicationSet is for
other clusters this hub manages.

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

## Managed clusters (spokes)

`managed-clusters/` holds one `ManagedCluster` + `KlusterletAddonConfig`
per imported cluster (Argo CD app `acm-managed-clusters`, wave 2). Current
spokes: **dell1ocp4sno2**.

Import credentials never go in Git. Before adding a cluster file, create a
one-time auto-import secret on the hub (ACM deletes it after the import):

```sh
oc login --context ... https://api.<cluster>:6443          # the new cluster
T=$(oc --context <new-cluster-context> whoami -t)
oc create namespace <cluster>                              # on the hub
oc create secret generic auto-import-secret -n <cluster> \
  --from-literal=autoImportRetry=5 \
  --from-literal=server=https://api.<cluster>:6443 \
  --from-literal=token="$T"
```

Labels on the ManagedCluster opt it into the hub's ApplicationSets
(`gitops/acm`, Argo CD app `acm-spoke-gitops`, wave 3):

| Label | Effect |
|-------|--------|
| `gitops: ocplab` | Placement `ocplab-spokes` -> registered in the hub Argo CD (GitOpsCluster) and gets the Sealed Secrets controller |
| `backup: rubrik` | Placement `rubrik-clusters` -> Rubrik agent from `rubrik-agent/overlays/<cluster>` (needs `gitops: ocplab` too) |

## Rubrik agent and local-cluster

The Rubrik agent on this cluster is deployed by the plain Application
`rubrik-agent` (overlay `dell1ocp4sno1`). The ACM ApplicationSet in
`gitops/acm/rubrik-agent/` is for the spokes only: its Placement excludes
`local-cluster` (this same cluster), otherwise two Argo CD apps would fight
over the objects in namespace `rubrik-agent`.

# Red Hat OpenShift GitOps

Installed on **dell1ocp4sno1** (OpenShift 4.22) – GitOps operator 1.23.1.

`operator/` contains the Namespace `openshift-gitops-operator`, an
AllNamespaces OperatorGroup and a Subscription pinned to channel
`gitops-1.23` (`redhat-operators`). The operator creates the default Argo CD
instance in namespace `openshift-gitops`.

## Apply
```bash
oc apply -k acm-operators-config/openshift-gitops/operator
oc get csv -n openshift-gitops-operator -w      # wait for ... Succeeded
oc get pods -n openshift-gitops                 # all Running
oc get route openshift-gitops-server -n openshift-gitops -o jsonpath='{.spec.host}'
```
Log in to the console with OpenShift credentials (cluster-admins are Argo CD admins).

## Upgrades
Bump `channel` in `operator/subscription.yaml` (e.g. `gitops-1.24`) and apply.

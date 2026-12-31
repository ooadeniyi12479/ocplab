# LVM Storage (LVMS)

Installed on **dell1ocp4sno1** (OpenShift 4.22, single node) – LVMS 4.22.1.

| Folder | Contents |
|---|---|
| `operator/` | Namespace `openshift-lvm-storage`, OperatorGroup, Subscription (`stable-4.22`, `redhat-operators`) |
| `lvmcluster/` | `LVMCluster` – volume group `vg1` on the node's four empty 50 GiB disks (sdb–sde, by-path names), thin pool `thin-pool-1` (90 %, overprovision ×10) |

Result: default StorageClass **`lvms-vg1`** and VolumeSnapshotClass **`lvms-vg1`**
(thin provisioning is what enables CSI snapshots, needed by the Rubrik agent).

## Apply
```bash
oc apply -k acm-operators-config/lvms/operator
oc get csv -n openshift-lvm-storage -w          # wait for lvms-operator ... Succeeded
oc apply -k acm-operators-config/lvms/lvmcluster
oc get lvmcluster -n openshift-lvm-storage      # STATUS Ready
oc get sc,volumesnapshotclass
```

## Another cluster
`lvmcluster.yaml` lists this node's disks. For a different node, find unused
disks and their stable names first:
```bash
oc debug node/<node> -- chroot /host lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT
oc debug node/<node> -- chroot /host ls -l /dev/disk/by-path/
```
Disks must have no partitions or filesystem signatures; LVMS will not wipe
them (`forceWipeDevicesAndDestroyAllData: false`). Also match the
Subscription `channel` to the cluster's OpenShift minor version.

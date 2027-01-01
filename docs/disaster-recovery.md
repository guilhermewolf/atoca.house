# Disaster recovery

Rebuild the cluster from this repo, 1Password and the R2 backups.

**[UNTESTED]** = never run end to end. The bootstrap charts were only rendered and
compared with the live cluster (2027-01-01). Rehearse on spare hardware and remove
the marks as steps are proven.

| Data | Recovered from |
|---|---|
| Cluster state (etcd) | Git. Or the daily etcd snapshot in the R2 bucket `atoca-house-etcd` (03:30, 30 days) |
| Talos/Kubernetes CAs and keys | 1Password, vault `K8s-Admin`, item `talos` |
| App secrets | 1Password, vault `K8s` |
| Postgres | R2 bucket `atoca-house-postgres`: daily base backup (02:00) + WAL, 30 days |
| App volumes | Restic repos on R2 (Volsync), daily |
| PVCs without a `backup.yaml` | Nothing. They are lost |

## 0. Choose the path

- **One node lost:** `just talos apply-node <node> --insecure` and let etcd and Ceph heal. Stop here.
- **etcd quorum lost, disks intact:** restore an etcd snapshot (1a). This is the only
  path that keeps the Ceph data.
- **Everything lost:** full rebuild (1b onwards).

> **Ceph warning.** `rook-ceph-cluster` sets `wipeDevicesFromOtherClusters: true`. On a
> rebuilt cluster, syncing it **wipes the old OSD disks**. Do not pass step 5 while you
> still hope to read them.

## 1. Talos and etcd

Workstation: `just check-tools`, `op signin`, and a talosconfig. The recipes read both
`endpoints` and `nodes` from it, and with no `nodes` the `talos` stage silently does nothing:

```bash
talosctl config endpoint 192.168.40.11 192.168.40.12 192.168.40.13 192.168.40.14
talosctl config node node-01 node-02 node-03 node-04   # names, not IPs: they select infra/talos/nodes/<name>.yaml.j2
for n in node-01 node-02 node-03 node-04; do dig +short $n; done   # LAN DNS must resolve them
```

**1a. etcd snapshot.** `talos-backup` uploads one every night. Download the newest object from
the R2 bucket `atoca-house-etcd`, then decrypt it with the private key from 1Password (vault
`K8s-Admin`, item `talos-backup-age-key`). Proven on 2027-01-01: it decrypts and its checksum is
valid. It contains every Secret, so delete the decrypted file afterwards.

```bash
age -d -i key.txt <file>.snap.zst.age | zstd -d > etcd.snap
```

**Restoring it [UNTESTED].** Apply the Talos config to the nodes and wait until every node shows
`joining` in `talosctl get etcdmembershipstatus`. Then, on **one** node and instead of a normal
bootstrap, run the command below. Wiping EPHEMERAL to get to `joining` also wipes `/var/lib/rook`
(the Ceph mons).

```bash
talosctl -n 192.168.40.11 bootstrap --recover-from=./etcd.snap
```

The cluster comes back with its old state. Check Ceph and Postgres health; skip the rest.

**1b. Fresh install.** Boot every node from the Talos ISO (maintenance mode), then do step 2
**before** running anything else.

## 2. Give Postgres a new archive folder in Git [UNTESTED]

`cluster.yaml` always bootstraps with `recovery` from R2, so a rebuild never creates an
empty Postgres. But the restored cluster may not archive into the folder it restores from.
Until you change one line, the restore stops and Postgres stays down. Push this to `main`
before step 4.

In `apps/data/cnpg-cluster/cluster.yaml`, add `serverName` to the `plugins` entry:

```yaml
  plugins:
    - name: barman-cloud.cloudnative-pg.io
      isWALArchiver: true
      parameters:
        barmanObjectName: r2
        serverName: postgres-v2 # NEW archive folder, never one already used
```

Leave `externalClusters` alone: `origin` is the folder the lost cluster wrote to. To restore
to a point in time instead of the latest WAL, also add:

```yaml
  bootstrap:
    recovery:
      source: origin
      recoveryTarget:
        targetTime: "2027-01-01T00:00:00Z"
```

- Forgot it? `kubectl logs -n cnpg-cluster <pod> -c bootstrap-instance` (or
  `-c plugin-barman-cloud`) shows `WAL archive check failed: Expected empty archive`.
  Nothing was restored or overwritten. Push the new name and sync `cnpg-cluster` again. If
  the pod still fails, delete the `postgres` Cluster (it holds no data yet) and sync.
- Never set `cnpg.io/skipEmptyWalArchiveCheck`. With it, a rehearsal built from this repo
  would write into the live cluster's archive.
- Set `serverName` under the plugin `parameters`, not in the ObjectStore, where it must stay empty.
- Keep `imageName` on the same Postgres major version as the backup (17).
- Keep the new `serverName` for good. Step 6 points `origin` at it for the next rebuild.

Role passwords are not backed up. ESO generates new `pguser-*` Secrets and the
`DatabaseRole` objects set them on the recovered roles; the superuser password is also new.

## 3. Bootstrap [UNTESTED]

```bash
just bootstrap
export KUBECONFIG=$PWD/kubeconfig   # every later command uses this file
```

| Stage | Does |
|---|---|
| `talos`, `kube`, `kubeconfig node`, `wait` | Config, etcd bootstrap, kubeconfig on a node IP (`k8s.internal` is a Cilium VIP that does not exist yet) |
| `namespaces`, `resources` | Namespaces, and the 1Password Connect credentials via `op inject` |
| `crds` | Prometheus, Gateway API, Envoy, Grafana, external-dns and ArgoCD CRDs |
| `apps` | cilium → coredns → spegel → cert-manager → external-secrets → one-password → argocd |

Cilium starts without Hubble, which needs cert-manager. ArgoCD enables it in step 4.
Each stage can be rerun alone, for example `just bootstrap apps`, but only until step 4.

**Secrets check.** Nothing later works without these:

```bash
kubectl get clustersecretstore onepassword-connect   # Ready
kubectl get externalsecret -n argocd                 # all Ready
```

## 4. Hand over to ArgoCD [UNTESTED]

```bash
just bootstrap gitops
kubectl config set-context --current --namespace=argocd
```

`root` syncs itself and creates every Application. SSO is down, so sync the apps with the
core CLI: `argocd app sync <app> --core`.

If the ApplicationSets have automated sync, all apps start at once and retry until their
dependencies exist. Step 2 must be on `main`, and the volume warning in step 7 applies at once.

The `cilium` app turns on cluster-wide default deny, so the bootstrap apps need their own
policies first. The `argocd` app cannot sync until the Pocket ID CRDs exist, so apply its
policy by hand:

```bash
kubectl apply --server-side -f argocd/install/networkpolicy.yaml
for a in external-secrets one-password cert-manager spegel coredns; do argocd app sync $a --core; done
argocd app sync pocket-id --core   # CRDs for the OIDC clients; the instance itself stays unhealthy for now
argocd app sync cilium --core
argocd app sync argocd --core
```

If something loses its network: `hubble observe --verdict DROPPED` in the node's cilium pod.

## 5. Storage [UNTESTED]

**This wipes the old Ceph disks.** Sync in order, each healthy before the next:

`snapshot-controller` → `openebs` → `rook-ceph-operator` → `rook-ceph-csi-drivers` →
`rook-ceph-cluster` → `volsync-system`

```bash
kubectl get cephcluster -n rook-ceph                  # HEALTH_OK
kubectl get storageclass,volumesnapshotclass          # ceph-block, openebs-hostpath, csi-ceph-blockpool
```

## 6. Postgres [UNTESTED]

Tested on 2027-01-01: a throwaway Cluster with the same `origin` restored all databases from
R2 in about 4 minutes, with row counts matching the live ones. Not tested: the full rebuild,
archiving under a new `serverName`, and the role passwords.

It needs, in this order: `ceph-block`, cert-manager with the `postgres-ca` issuer, the
`onepassword-connect` store (R2 keys), the operator, the Barman plugin. Then the cluster:

```bash
kubectl get clusterissuer postgres-ca                 # Ready
argocd app sync trust-manager --core                  # gives apps the new postgres-ca
argocd app sync cloudnative-pg --core
argocd app sync plugin-barman-cloud --core
kubectl get crd objectstores.barmancloud.cnpg.io
argocd app sync cnpg-cluster --core
kubectl get cluster -n cnpg-cluster -w                # "Cluster in healthy state", 3/3
```

Before starting any app that uses Postgres:

- Databases are there: `kubectl exec -n cnpg-cluster <primary> -c postgres -- psql -c '\l+'`
- The cluster condition `ContinuousArchiving` is `True`.
- A new base backup completed: `kubectl get backup -n cnpg-cluster`. Until then the new
  timeline has no restore point.

Then set `serverName` under `externalClusters` to the same new name (`postgres-v2`) and push.
Both names are equal in normal operation. Skip this and the next rebuild restores the old,
stale folder.

## 7. App volumes (Volsync) [UNTESTED]

Sync `dragonfly-operator`, `dragonfly-cluster`, `envoy-gateway` and `k8tz`, then the apps in
small batches. There are two kinds of `restore.yaml`:

- **Without `destinationPVC`** (the PVC has `dataSourceRef`): automatic. The pod stays
  Pending until the restore finishes.
- **With `destinationPVC`:** the restore writes into the live PVC while the app is already
  running on it. List them with `git grep -l 'destinationPVC:' -- '*restore.yaml'`.
  For each one, right after the sync:

  ```bash
  kubectl scale -n <app> deploy/<app> --replicas=0    # pause its KEDA ScaledObject too, if any
  kubectl wait -n <app> replicationdestination/<app>-restore \
    --for=jsonpath='{.status.lastManualSync}'=restore-once --timeout=2h
  kubectl get replicationdestination -n <app> <app>-restore -o jsonpath='{.status.latestMoverStatus.result}'
  kubectl scale -n <app> deploy/<app> --replicas=1
  ```

An empty restic repo also counts as success and gives an empty volume, so look at the data.
Backups run nightly: finish or pause the apps that are not restored yet
(`spec.paused: true` on the ReplicationSource), so that empty volumes do not push good
snapshots out of retention.

## 8. Finish

- `kubectl get applications -n argocd`: everything Synced and Healthy.
- `just kube snapshot` takes fresh backups of every volume.
- Take a fresh etcd snapshot: `kubectl -n talos-backup create job --from=cronjob/talos-backup manual`.
- Record here what failed and remove the **[UNTESTED]** marks you proved.

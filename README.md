<div align="center">

<img src="./docs/assets/atoca-house.png" alt="AtocaHouse" width="250">

## A Toca - K8s

My _Personal_ Kubernetes GitOps Repository

_... managed with ArgoCD and GitHub Actions_

</div>

<div align="center">

[![Kubernetes](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fkubernetes_version%3Fformat%3Dshields&style=for-the-badge&logo=kubernetes&color=grey&label=%20)](https://kubernetes.io/)&nbsp;&nbsp;
[![Talos](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Ftalos_version%3Fformat%3Dshields&style=for-the-badge&logo=talos&color=grey&label=%20)](https://talos.dev)&nbsp;&nbsp;
[![Argocd](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fargocd_version%3Fformat%3Dshields&style=for-the-badge&logo=argo&color=grey&label=%20)](https://argo-cd.readthedocs.io/en/stable/)&nbsp;&nbsp;
[![Unraid](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Funraid_version%3Fformat%3Dshields&style=for-the-badge&logo=unraid&color=grey&label=%20)](https://unraid.net/)&nbsp;&nbsp;
</div>

<div align="center">

[![Home-Internet](https://img.shields.io/endpoint?url=https%3A%2F%2Fstatus.atoca.house%2Fapi%2Fv1%2Fendpoints%2Fconnectivity_cloudflare%2Fhealth%2Fbadge.shields&style=for-the-badge&logo=ubiquiti&logoColor=white&label=Home%20Internet)](https://status.atoca.house)&nbsp;&nbsp;
[![Status-Page](https://img.shields.io/endpoint?url=https%3A%2F%2Fstatus.atoca.house%2Fapi%2Fv1%2Fendpoints%2Fconnectivity_google%2Fhealth%2Fbadge.shields&style=for-the-badge&logo=statuspage&logoColor=white&label=Status%20Page)](https://status.atoca.house)&nbsp;&nbsp;
[![Alertmanager](https://img.shields.io/endpoint?url=https%3A%2F%2Fstatus.atoca.house%2Fapi%2Fv1%2Fendpoints%2Finternal_kube-prometheus-stack-moni-alertmanager%2Fhealth%2Fbadge.shields&style=for-the-badge&logo=prometheus&logoColor=white&label=Alertmanager)](https://status.atoca.house)

</div>

<div align="center">

![Cluster](https://img.shields.io/badge/Cluster-grey?style=flat-square&logo=kubernetes)&nbsp;&nbsp;
[![Age-Days](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_age_days%3Fformat%3Dshields&style=flat-square&label=Age)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;
[![Uptime-Days](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_uptime_days%3Fformat%3Dshields&style=flat-square&label=Uptime)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;
[![Node-Count](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_node_count%3Fformat%3Dshields&style=flat-square&label=Nodes)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;
[![Pod-Count](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_pod_count%3Fformat%3Dshields&style=flat-square&label=Pods)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;
[![CPU-Usage](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_cpu_usage%3Fformat%3Dshields&style=flat-square&label=CPU)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;
[![Memory-Usage](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_memory_usage%3Fformat%3Dshields&style=flat-square&label=Memory)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;
[![Alerts](https://img.shields.io/endpoint?url=https%3A%2F%2Fkromgo.atoca.house%2Fbadges%2Fcluster_alert_count%3Fformat%3Dshields&style=flat-square&label=Alerts)](https://github.com/home-operations/kromgo/)&nbsp;&nbsp;

</div>

---

## 📖 Overview

This is a mono repository for my home infrastructure and Kubernetes cluster implementing GitOps practices using [Talos Linux](https://talos.dev/), [Kubernetes](https://kubernetes.io/), [ArgoCD](https://argoproj.github.io/argo-cd/), and [GitHub Actions](https://github.com/features/actions). The repository manages 140+ applications (~80 user-facing apps and ~60 infrastructure components) across a hyper-converged Kubernetes cluster, with automated dependency updates via [Renovate](https://renovatebot.com/).

---

### Installation

My cluster is a 4-node high-availability setup running **Talos Linux** with **Kubernetes**. All four nodes are control planes (no dedicated workers) and provide both compute and distributed storage via Rook-Ceph. Each node contributes:

- **Compute:** Kubernetes workload scheduling (`node-04` also carries an NVIDIA GPU for AI workloads)
- **Storage:** 1TB NVMe disk for Ceph distributed block storage
- **Control Plane:** etcd member and Kubernetes API server

Ceph uses **3-way replication** with a host failure domain, tolerating one node failure while keeping data available. Initial bootstrap is managed with [Helmfile](https://github.com/helmfile/helmfile) and [Just](https://github.com/casey/just); ArgoCD then takes over using ApplicationSets that auto-discover every `app-config.yaml` in the repo. Talos and Kubernetes upgrades are automated in-cluster by [tuppr](https://github.com/home-operations/tuppr).

---

### Core Components

**Networking & Ingress:** [Cilium](https://cilium.io/) provides eBPF-based networking and announces LoadBalancer IPs over BGP to the UniFi gateway. [Envoy Gateway](https://gateway.envoyproxy.io/) implements Gateway API with separate internal and external gateways, while [Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) exposes the external one. [External-DNS](https://github.com/kubernetes-sigs/external-dns) syncs records to Cloudflare and UniFi. [Multus](https://github.com/k8snetworkplumbingwg/multus-cni) attaches pods to extra VLANs, and [Gluetun](https://github.com/qdm12/gluetun) routes selected traffic through a VPN.

**Security & Secrets:** [Cert-Manager](https://cert-manager.io/) automates TLS via Cloudflare DNS-01, with [Trust-Manager](https://cert-manager.io/docs/trust/trust-manager/) distributing the internal CA. [External Secrets Operator](https://external-secrets.io/) pulls secrets from 1Password via [1Password Connect](https://github.com/1Password/connect-helm-charts). [CrowdSec](https://www.crowdsec.net/) with an Envoy bouncer blocks malicious traffic and runs AppSec/WAF at the gateway, and [Trivy Operator](https://github.com/aquasecurity/trivy-operator) scans workloads for vulnerabilities. [Authelia](https://www.authelia.com/) + [LLDAP](https://github.com/lldap/lldap) provide SSO.

**Storage & Backup:** [Rook-Ceph](https://rook.io/) provides replicated block storage (RBD) across the nodes, [OpenEBS](https://openebs.io/) provides node-local volumes, and [Garage](https://garagehq.deuxfleurs.fr/) serves in-cluster S3. Bulk media lives on the Unraid NAS over NFS. [Volsync](https://volsync.readthedocs.io/) backs up PVCs daily with Restic to Cloudflare R2 and restores them automatically on recreate. [Spegel](https://github.com/spegel-org/spegel) runs a stateless cluster-local OCI image mirror.

**Data Management:** [CloudNativePG](https://cloudnative-pg.io/) runs a 3-instance HA PostgreSQL cluster with quorum sync replication, PgBouncer pooling, and WAL archiving + base backups to Cloudflare R2 via the barman-cloud plugin. [Dragonfly Operator](https://github.com/dragonflydb/dragonfly-operator) provides a Redis-compatible in-memory datastore.

**Monitoring & Observability:** [Kube-Prometheus-Stack](https://github.com/prometheus-operator/kube-prometheus) delivers Prometheus and Alertmanager, with [Grafana](https://grafana.com/) for dashboards. [Victoria Logs](https://victoriametrics.com/products/victorialogs/) aggregates logs via [Fluent-Bit](https://fluentbit.io/). [Gatus](https://github.com/TwiN/gatus) provides uptime monitoring and [Headlamp](https://headlamp.dev/) a Kubernetes dashboard. Exporters (Blackbox, Smartctl, Speedtest, Unpoller, DCGM) cover the network, disks, internet and GPU. [KEDA](https://keda.sh/) scales NAS-dependent apps to zero when the NAS is offline.

**AI & MCP:** [Ollama](https://ollama.com/) runs local models on the GPU node behind [LiteLLM](https://github.com/BerriAI/litellm), with [Open WebUI](https://openwebui.com/), [Qdrant](https://qdrant.tech/) and [SearXNG](https://github.com/searxng/searxng). The [ToolHive operator](https://github.com/stacklok/toolhive) runs a fleet of MCP servers (ArgoCD, Grafana, Home Assistant, *arr, kubesearch, ...) behind a single MCP gateway.

**Automation & CI/CD:** [Actions Runner Controller](https://github.com/actions/actions-runner-controller) runs self-hosted GitHub Actions runners in-cluster (including [argocd-diff-preview](https://github.com/dag-andersen/argocd-diff-preview) on PRs), and a Forgejo runner serves the in-cluster [Forgejo](https://forgejo.org/). [Renovate Bot](https://renovatebot.com/) opens PRs for dependency updates with custom auto-merge rules.

**Cluster Utilities:** [Descheduler](https://github.com/kubernetes-sigs/descheduler) optimizes pod placement, [Reloader](https://github.com/stakater/Reloader) restarts pods on config changes, [k8tz](https://github.com/k8tz/k8tz) injects the timezone into every pod, and [Metrics Server](https://github.com/kubernetes-sigs/metrics-server) provides resource metrics. NVIDIA and AMD device plugins expose GPUs to workloads.

---

### Directories

This Git repository contains the following directories.

```sh
📁 .github                # GitHub workflows (OpenTofu, argocd-diff-preview, tagging, labels)
📁 .renovate              # Renovate configuration (auto-merge, grouping)
📁 apps                   # User-facing applications by category (~80 apps)
  └─📁 ai                 # Ollama, LiteLLM, Open WebUI, Qdrant, SearXNG, ai-memory
  └─📁 auth               # Authelia, LLDAP
  └─📁 communication      # TheLounge
  └─📁 data               # CloudNativePG cluster, Dragonfly cluster
  └─📁 home-automation    # Bambuddy, LedFx, Skylight
  └─📁 livestream         # Ontime, Companion, camera control
  └─📁 mcp                # MCP servers + MCP gateway
  └─📁 media              # Jellyfin, Sonarr, Radarr, Prowlarr, qBittorrent, etc.
  └─📁 monitoring         # Seerr, Web-Check, UniFi Toolkit
  └─📁 productivity       # n8n, Outline, Nextcloud, Forgejo, Vikunja, Mealie, etc.
📁 argocd                 # ArgoCD root app and projects
📁 bootstrap              # Initial cluster bootstrap with Helmfile + Just
📁 docker
  └─📁 unraid             # Docker Compose stacks for the Unraid NAS (deployed by doco-cd)
📁 docs                   # Documentation and assets
📁 infra                  # Core infrastructure
  └─📁 k8s                # Kubernetes infrastructure by category (~60 apps)
    └─📁 cluster-management # CNPG/Dragonfly operators, Descheduler, Reloader, Spegel, k8tz
    └─📁 monitoring       # Prometheus, Grafana, Victoria Logs, Gatus, exporters, KEDA
    └─📁 networking       # Cilium, Envoy Gateway, Cloudflare, CoreDNS, Multus, Gluetun
    └─📁 operators        # ARC runners, Forgejo runner, ToolHive, tuppr, GPU plugins
    └─📁 security         # Cert-Manager, External Secrets, 1Password, CrowdSec, Trivy
    └─📁 storage          # Rook-Ceph, OpenEBS, Garage, Volsync
  └─📁 talos              # Talos Linux machine configs (Jinja2 templates)
  └─📁 terraform          # OpenTofu for Cloudflare (DNS, R2, Tunnel, Access)
```

---

### Networking

| Name                         | CIDR                            |
| ---------------------------- | ------------------------------- |
| Server VLAN (nodes, NAS)     | `192.168.40.0/24`               |
| LoadBalancer pool (BGP)      | `192.168.60.1 - 192.168.60.239` |
| External gateway             | `192.168.60.10`                 |
| Internal gateway             | `192.168.60.11`                 |
| Kubernetes pods (Cilium)     | `10.244.0.0/16`                 |
| Kubernetes services          | `10.96.0.0/12`                  |

---

## ☁️ Cloud Dependencies

While most of my infrastructure and workloads are self-hosted, I rely on cloud services for critical functions that need to remain available regardless of cluster status.

| Service                                   | Use                                               | Cost             |
| ----------------------------------------- | ------------------------------------------------- | ---------------- |
| [1Password](https://1password.com/)       | Secrets management with 1Password Connect         | ~$65/yr          |
| [Cloudflare](https://www.cloudflare.com/) | Domain, DNS, R2 object storage, Zero Trust Tunnel | ~$30/yr          |
| [GitHub](https://github.com/)             | Repository hosting, CI/CD workflows               | Free             |
| [Tailscale](https://tailscale.com/)       | VPN service for secure remote access              | Free             |
|                                           |                                                   | Total: ~$7.90/mo |

---

## 🔧 Hardware

| Device                      | Count | OS Disk Size | Data Disk Size   | RAM  | CPU           | Operating System | Purpose                 |
| --------------------------- | ----- | ------------ | ---------------- | ---- | ------------- | ---------------- | ----------------------- |
| Mini PC                     | 3     | 256GB NVMe   | 1TB NVMe         | 32GB | Ryzen 7 4800H | Talos Linux      | K8s control plane nodes |
| AI PC (NVIDIA GPU)          | 1     | 250GB SSD    | 1TB NVMe         | 32GB | Ryzen 5 5600X | Talos Linux      | K8s control plane + GPU |
| Asustor AS5404T             | 1     | 32GB (USB)   | 4x 1TB + 4x 12TB | 32GB | Intel Celeron | Unraid           | NAS (external storage)  |
| Unifi Cloud Gateway Max     | 1     | -            | -                | -    | -             | -                | Router                  |
| Unifi USW Enterprise 24 PoE | 1     | -            | -                | -    | -             | -                | 2.5Gb PoE Switch        |

---

## 🤝 Gratitude and Thanks

Thanks to all the people who share their knowledge and experience on GitHub. I have learned a lot from the homelab and Kubernetes communities.

- [k8s-at-home](https://github.com/topics/k8s-at-home) - Community of homelabbers running Kubernetes
- [Christian Lempa](https://www.youtube.com/@christianlempa) - Excellent homelab content
- [pi-cluster](https://github.com/ricsanfre/pi-cluster) - Comprehensive homelab documentation
- [Techno Tim](https://www.youtube.com/@TechnoTim) - Homelab and infrastructure tutorials

---

## 📜 Changelog

See my _awful_ [commit history](https://github.com/guilhermewolf/atoca.house/commits/main)

---

## 🔏 License

See [LICENSE](./LICENSE)

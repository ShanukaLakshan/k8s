# Kubernetes Deployment — native-code

Kubernetes manifests for deploying the **native-code** application (API, worker, MongoDB, Nginx). Uses [Kustomize](https://kustomize.io/) for configuration management.

## Architecture

| Component        | Description                                                  |
|-----------------|--------------------------------------------------------------|
| **API**         | Web API (2 replicas, port 8000) with health checks          |
| **Worker**      | Background worker (1 replica)                                |
| **MongoDB**     | Database (StatefulSet)                                      |
| **Nginx**       | Reverse proxy for the API                                   |
| **Monitoring**  | Optional Prometheus + Grafana + node-exporter + kube-state-metrics |

## Prerequisites

- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [Docker](https://www.docker.com/) (to build images)
- Kubernetes cluster (local: [Minikube](https://minikube.sigs.k8s.io/), [Kind](https://kind.sigs.kubernetes.io/), [Rancher Desktop](https://rancherdesktop.io/))

## Quick Start

Build the image and deploy:

```bash
# From project root (where Makefile, Dockerfile, run.sh live)
make k8s-deploy
```

Or build first, then apply:

```bash
make k8s-build
make k8s-apply
```

Expose the API locally:

```bash
make k8s-expose
# API: http://localhost:8000
```

## Makefile Targets

### Docker Compose
| Target  | Description         |
|---------|---------------------|
| `build` | Build images        |
| `up`    | Start via `run.sh`  |
| `down`  | Stop                |
| `logs`  | Follow logs         |

### Kubernetes
| Target            | Description                                      |
|-------------------|--------------------------------------------------|
| `k8s-build`       | Build Docker image `native-code:latest`          |
| `k8s-deploy`      | Create namespace, apply manifests, set images, rollout |
| `k8s-apply`       | Apply manifests only                             |
| `k8s-rollout`     | Rebuild, load into Rancher Desktop, rollout      |
| `k8s-delete`      | Delete all resources + namespace                 |
| `k8s-monitoring`  | Deploy Prometheus + Grafana + exporters          |
| `k8s-pods`        | List pods in namespace                           |
| `k8s-expose`      | Port-forward API to localhost:8000               |
| `k8s-expose-all`  | Expose API, Grafana, Prometheus                  |
| `k8s-expose-stop` | Stop all port-forwards                           |
| `k8s-rollback`    | Rollback API + worker to previous version       |
| `k8s-availability`| Run availability test during rollout (HEALTH_URL optional) |

### Variables
| Variable | Default     | Description                |
|----------|-------------|----------------------------|
| `IMAGE`  | `native-code` | Docker image name         |
| `TAG`    | `latest`    | Image tag                  |
| `K8S_NS` | `native-code` | Kubernetes namespace    |

## Image Loading (Local Clusters)

- **Rancher Desktop**: `k8s-rollout` loads via `nerdctl -n k8s.io`.
- **Minikube**: `minikube image load native-code:latest`
- **Kind**: `kind load docker-image native-code:latest`
- **Remote**: `docker push native-code:latest` (then use image pull secrets if private)

## Monitoring

```bash
make k8s-monitoring
make k8s-expose-all
```

| Service    | URL                   | Default Credentials |
|------------|-----------------------|---------------------|
| API        | http://localhost:8000 | —                   |
| Grafana    | http://localhost:3000 | admin / admin       |
| Prometheus | http://localhost:9090 | —                   |

## Ingress

For clusters with an Ingress controller (e.g. nginx-ingress), use `ingress.yaml` instead of the Nginx deployment. Remove `nginx-*` from `kustomization.yaml` if switching to Ingress.

## Project Layout

```
k8s/
├── kustomization.yaml      # Main Kustomize config
├── namespace.yaml
├── api-deployment.yaml
├── api-service.yaml
├── worker-deployment.yaml
├── mongodb-statefulset.yaml
├── mongodb-service.yaml
├── nginx-configmap.yaml
├── nginx-deployment.yaml
├── nginx-service.yaml
├── ingress.yaml            # Optional Ingress
└── monitoring/
    ├── kustomization.yaml
    ├── prometheus-*.yaml
    ├── grafana-*.yaml
    ├── node-exporter.yaml
    └── kube-state-metrics.yaml
```

## Health & Rollout

- API has `livenessProbe` and `readinessProbe` on `/health`
- Rolling update uses `maxUnavailable: 0` to maintain availability
- Failed rollouts trigger automatic rollback
- `k8s-availability` exercises the API during rollout (requires `HEALTH_URL` or uses `http://localhost:30080/health`)

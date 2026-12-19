# DevOps Lab: a job-ready platform on your laptop

One small app (an "orders" API) running through the toolchain most DevOps / SRE / Platform job ads ask for:

| Area | Tool in this lab | Why employers want it |
|---|---|---|
| Source control | **Git + GitHub** | Every team; PRs and code review |
| CI/CD | **GitHub Actions** | Most-used CI for new projects |
| Containers | **Docker**, Docker Compose | Basis of everything else |
| Orchestration | **Kubernetes** (kind, 3 nodes) | The #1 platform skill |
| Packaging | **Helm** | How apps are shipped to Kubernetes |
| Infrastructure as Code | **Terraform** | The #1 IaC tool |
| GitOps | **Argo CD** | Standard for Kubernetes deployments |
| Observability | **OpenTelemetry**, Prometheus, Grafana, Jaeger | Fast-growing; on-call and SRE work |
| Security | **Trivy** image scanning, non-root containers | "DevSecOps" requirement |

## Architecture

```
                 GitHub repo ──push──▶ GitHub Actions: test ▸ lint ▸ build ▸ Trivy scan ▸ push to GHCR ▸ bump tag
                      ▲                                                                       │
                      └──────────────────── Argo CD watches the repo ◀────────────────────────┘
                                                   │ deploys
┌──────────────────────────── kind cluster "devops-lab" (Terraform installs the platform) ────────────────────────────┐
│  demo ns:           demo-app (2 pods) ──OTLP──▶ observability ns: OpenTelemetry Collector ──traces──▶ Jaeger        │
│                                                                         └──metrics──▶ monitoring ns: Prometheus ─▶ Grafana │
│                                                                                               └──▶ Alertmanager      │
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Quick start

Requires Colima running (`colima start --cpu 4 --memory 8`).

```bash
make up        # cluster + platform + app (about 5 minutes the first time)
make traffic   # send requests for 60s so there's data to look at
make urls      # list the UIs
make help      # all commands
make down      # delete everything
```

| UI | URL | Login |
|---|---|---|
| App (Swagger) | http://localhost:8000/docs | none |
| Grafana | http://localhost:3000 | admin / admin, then open dashboard **Demo App (RED metrics)** |
| Prometheus | http://localhost:9090 | none (Alerts tab shows the demo-app rules) |
| Jaeger | http://localhost:16686 | none, pick service **demo-app** |
| Argo CD | http://localhost:8088 | admin / `make argocd-password` |

No Kubernetes? `make compose-up` runs the app and the same observability stack in Docker Compose.
Use either Compose or kind, not both: they use the same ports.

## Layout

```
app/            FastAPI app + OpenTelemetry, tests, Dockerfile (multi-stage, non-root)
compose/        Docker Compose version of the stack
k8s/            kind cluster config (1 control plane + 2 workers, port mappings)
charts/demo-app Helm chart: Deployment, Service, Grafana dashboard, Prometheus alerts
terraform/      Platform layer: namespaces, Jaeger, OTel Collector, kube-prometheus-stack, Argo CD
gitops/         Argo CD Application + values the pipeline updates
.github/        CI/CD pipeline
scripts/        traffic generator
cka-lab/        CKA exam practice: 17 graded questions on a kubeadm cluster (see cka-lab/README.md)
```

---

# Labs

Do them in order. Each lab ends with **break it on purpose** tasks; that's where most of the learning happens.
Stuck? Paste the error into Claude and ask *why*, not just *how to fix*.

### Lab 1: Git & GitHub
```bash
git init -b main && git add . && git commit -m "Initial lab platform"
gh repo create devops-lab --public --source . --push
```
- Create a branch `feature/discount`, add a `discount` field to `Order` in `app/main.py`, add a test, push, open a PR with `gh pr create`.
- Watch the pipeline run on the PR in the **Actions** tab. Merge it.
- **Break it:** push a PR with a failing test. Confirm CI blocks it. Add a branch protection rule requiring CI to pass.

### Lab 2: Docker
- Read `app/Dockerfile`: why two stages? Why `USER 10001`? Compare image size: `docker images demo-app`.
- `make compose-up`, then `docker compose -f compose/docker-compose.yml logs -f otel-collector`.
- **Break it:** remove `.dockerignore`, rebuild, compare build time and size. Run the container as root and see what Trivy says.

### Lab 3: Kubernetes
```bash
kubectl config use-context kind-devops-lab
kubectl -n demo get deploy,rs,pods,svc -o wide
kubectl -n demo scale deploy demo-app --replicas=4
kubectl -n demo delete pod <one-pod>        # watch it come back
kubectl -n demo logs -l app.kubernetes.io/name=demo-app -f
```
- Do a rolling update: `make build deploy VERSION=v2`, watch `kubectl -n demo get pods -w`.
- **Break it:** set the image tag to one that doesn't exist (`helm upgrade ... --set image.tag=nope`), diagnose `ImagePullBackOff` with `kubectl describe pod`. Lower the memory limit to `20Mi` and diagnose `OOMKilled`. Change the readiness probe path and see why traffic stops.

### Lab 4: Helm
- `helm template demo-app charts/demo-app | less`: see what Helm generates.
- `helm -n demo history demo-app`, then `helm -n demo rollback demo-app 1`.
- **Exercise:** add an optional `HorizontalPodAutoscaler` template (install metrics-server first) and a `values-prod.yaml`.

### Lab 5: Terraform
```bash
cd terraform && terraform plan       # nothing to change
terraform state list
```
- Change `chart_versions` or a value in `values/`, run `plan` and read the diff before `apply`.
- **Exercise:** add a `loki` helm_release for logs. Move the state to a remote backend (e.g. S3 via LocalStack or Terraform Cloud).
- **Break it:** `kubectl delete deploy jaeger -n observability`, then `terraform plan`. Terraform spots the drift.

### Lab 6: CI/CD with GitHub Actions
- Read `.github/workflows/ci.yml`: jobs, `needs`, caching, `permissions`, conditional steps.
- After a push to `main`, find your image at `github.com/<you>?tab=packages` and make the package **public** (needed for kind to pull it in Lab 7).
- **Exercise:** make Trivy fail the build (`exit-code: "1"`). Add a job matrix to test Python 3.12 and 3.13. Add a manual approval with an `environment`.

### Lab 7: GitOps with Argo CD
```bash
helm --kube-context kind-devops-lab -n demo uninstall demo-app
# edit gitops/argocd-app.yaml: set YOUR_GITHUB_USER, then commit and push
kubectl --context kind-devops-lab apply -f gitops/argocd-app.yaml
```
- Open Argo CD at http://localhost:8088. Push a code change and watch CI bump `gitops/values-kind.yaml` and Argo CD deploy it.
- **Break it:** `kubectl -n demo scale deploy demo-app --replicas=0` and watch Argo CD's *self-heal* put it back.

### Lab 8: OpenTelemetry & observability
- `make traffic`, then in Jaeger find the slowest `/slow` trace and the custom spans `validate-order` and `save-order`.
- In Grafana: the dashboard shows the **RED** signals (Rate, Errors, Duration). In Prometheus → Alerts: `DemoAppHighErrorRate` fires because `/error` fails.
- Read `terraform/values/otel-collector.yaml`: receivers → processors → exporters pipelines.
- **Exercise:** add a new endpoint with a custom span and metric, deploy it, and find it in both tools. Route alerts from Alertmanager to a Slack webhook. Add Loki and send logs there instead of `debug`.
- **Interview prep:** explain the difference between metrics, traces and logs, and what the Collector buys you vs. sending straight to a backend.

### Lab 9: DevSecOps
- `brew install trivy`, then `trivy image demo-app:v1` and `trivy config terraform/ charts/`.
- **Exercise:** add `checkov` or `tfsec` and `kube-linter` to the pipeline. Add a Kubernetes `NetworkPolicy` that only lets the app talk to the Collector.

### Next: AI in DevOps
With this platform running you have real logs, metrics, traces and a cluster to point an AI agent at:
- a Claude-powered **Kubernetes troubleshooting agent** (read-only tools: `get_pods`, `get_logs`, `get_events`, query Prometheus),
- an **MCP server** exposing this cluster to Claude,
- a GitHub Action where Claude **reviews PRs and explains `terraform plan`** output.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| kind node stays `NotReady`, kubelet log says `too many open files` | `make cluster` raises the Colima inotify limit; after a Colima restart run `make cluster` again, then `docker restart devops-lab-worker` |
| Port already in use | Stop Compose (`make compose-down`) or whatever else uses 8000/3000/9090/16686/8088 |
| Metrics take a while to appear | The app exports every 10s and Prometheus scrapes every 30s; wait a minute |
| Helm release in Terraform shows `failed` | `helm -n <ns> status <name>`, check pod logs, fix, `helm -n <ns> uninstall <name>`, `make platform` |

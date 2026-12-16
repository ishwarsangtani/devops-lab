# DevOps lab: one command per step. Run `make help` to list them.
CLUSTER  := devops-lab
CONTEXT  := kind-$(CLUSTER)
VERSION  ?= $(shell git rev-parse --short HEAD 2>/dev/null || echo dev)
IMAGE    := demo-app:$(VERSION)
KUBECTL  := kubectl --context $(CONTEXT)
HELM     := helm --kube-context $(CONTEXT)

.DEFAULT_GOAL := help
.PHONY: help up down cluster platform build deploy test lint traffic urls status argocd-password compose-up compose-down

help: ## List the commands
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

up: cluster platform build deploy urls ## Create everything: cluster, platform tools, app

cluster: ## Create the 3-node kind cluster
	@# kind needs more inotify instances than the Colima VM allows by default (resets when Colima restarts)
	@command -v colima >/dev/null && colima ssh -- sudo sysctl -qw fs.inotify.max_user_instances=8192 fs.inotify.max_user_watches=1048576 || true
	@kind get clusters | grep -qx $(CLUSTER) || kind create cluster --config k8s/kind-config.yaml
	@$(KUBECTL) wait --for=condition=Ready nodes --all --timeout=180s

platform: ## Install OTel Collector, Jaeger, Prometheus, Grafana, Argo CD with Terraform
	terraform -chdir=terraform init -upgrade -input=false
	terraform -chdir=terraform apply -auto-approve -input=false

build: ## Build the app image and load it into kind
	docker build --build-arg APP_VERSION=$(VERSION) -t $(IMAGE) app
	kind load docker-image $(IMAGE) --name $(CLUSTER)

deploy: ## Deploy the app with Helm
	$(HELM) upgrade --install demo-app charts/demo-app -n demo --create-namespace \
	  --set image.tag=$(VERSION) --wait --timeout 3m
	$(KUBECTL) -n demo get pods -o wide

test: ## Run the app's unit tests
	cd app && (test -d .venv || python3.12 -m venv .venv) && .venv/bin/pip -q install -r requirements-dev.txt && .venv/bin/pytest -q

lint: ## Lint Python, Helm and Terraform
	cd app && .venv/bin/ruff check .
	helm lint charts/demo-app
	terraform -chdir=terraform fmt -check -recursive

traffic: ## Send a mix of normal, slow and failing requests for 60s
	@./scripts/traffic.sh 60

urls: ## Show the web UIs
	@echo "App         http://localhost:8000/docs"
	@echo "Grafana     http://localhost:3000   (admin / admin)"
	@echo "Prometheus  http://localhost:9090"
	@echo "Jaeger      http://localhost:16686"
	@echo "Argo CD     http://localhost:8088   (admin / run: make argocd-password)"

status: ## Show what's running in the cluster
	$(KUBECTL) get pods -A

argocd-password: ## Print the Argo CD admin password
	@$(KUBECTL) -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo

down: ## Delete the cluster (everything in it is removed)
	kind delete cluster --name $(CLUSTER)
	rm -f terraform/terraform.tfstate terraform/terraform.tfstate.backup

compose-up: ## Run app + observability with Docker Compose instead (no Kubernetes)
	docker compose -f compose/docker-compose.yml up -d --build

compose-down: ## Stop the Compose stack
	docker compose -f compose/docker-compose.yml down

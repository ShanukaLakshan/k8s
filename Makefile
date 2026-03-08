# native_code - Docker Compose & Kubernetes

.PHONY: build up down logs k8s-deploy k8s-delete k8s-build k8s-apply

# Docker Compose
build:
	docker compose build

up:
	./run.sh

down:
	docker compose down

logs:
	docker compose logs -f

# Kubernetes
IMAGE ?= native-code
TAG ?= latest
K8S_NS ?= native-code

k8s-build:
	docker build -t $(IMAGE):$(TAG) .
	@echo "For remote cluster: docker push $(IMAGE):$(TAG)"
	@echo "For minikube: minikube image load $(IMAGE):$(TAG)"
	@echo "For kind: kind load docker-image $(IMAGE):$(TAG)"

# Build + rollout. For Rancher Desktop: loads image into k8s.io so cluster sees it.
k8s-rollout: k8s-apply
	$(eval ROLLOUT_TAG := v$(shell date +%s))
	docker build -t $(IMAGE):$(ROLLOUT_TAG) .
	docker tag $(IMAGE):$(ROLLOUT_TAG) $(IMAGE):latest
	@if command -v nerdctl >/dev/null 2>&1; then \
	  echo "Loading image into Rancher Desktop (k8s.io)..."; \
	  docker save $(IMAGE):$(ROLLOUT_TAG) | nerdctl -n k8s.io load -; \
	fi
	kubectl set image deployment/api api=$(IMAGE):$(ROLLOUT_TAG) -n $(K8S_NS)
	kubectl set image deployment/worker worker=$(IMAGE):$(ROLLOUT_TAG) -n $(K8S_NS)
	@echo "Rolling out $(IMAGE):$(ROLLOUT_TAG)..."
	@kubectl rollout status deployment/api deployment/worker -n $(K8S_NS) --timeout=120s || \
	 (echo "Rollout failed, reverting to previous version..."; \
	  kubectl rollout undo deployment/api deployment/worker -n $(K8S_NS); \
	  kubectl rollout status deployment/api deployment/worker -n $(K8S_NS); \
	  echo "Reverted. Old version is running."; exit 1)

k8s-deploy: k8s-build
	kubectl create namespace $(K8S_NS) --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -k k8s/
	kubectl set image deployment/api api=$(IMAGE):$(TAG) -n $(K8S_NS)
	kubectl set image deployment/worker worker=$(IMAGE):$(TAG) -n $(K8S_NS)
	@echo "Waiting for rollout..."
	@kubectl rollout status deployment/api deployment/worker -n $(K8S_NS) --timeout=120s || \
	 (echo "Rollout failed, reverting..."; kubectl rollout undo deployment/api deployment/worker -n $(K8S_NS); exit 1)
	@echo "Get API URL: kubectl get svc nginx -n $(K8S_NS)"

k8s-apply:
	kubectl apply -k k8s/

k8s-delete:
	kubectl delete -k k8s/
	kubectl delete namespace $(K8S_NS) --ignore-not-found

k8s-monitoring:
	kubectl apply -k k8s/monitoring/
	@echo "Access: make k8s-expose-all (runs port-forwards in background)"

k8s-pods:
	@echo "native_code pods (api, worker, nginx, mongodb):"
	@kubectl get pods -n $(K8S_NS) -o wide

# Expose API via port-forward in background (survives terminal close)
k8s-expose:
	@nohup kubectl port-forward svc/nginx 8000:80 -n $(K8S_NS) > /dev/null 2>&1 &
	@echo "API:  http://localhost:8000 (running in background)"
	@echo "Stop: make k8s-expose-stop"

# Expose API + Grafana + Prometheus in background
k8s-expose-all:
	@nohup kubectl port-forward svc/nginx 8000:80 -n $(K8S_NS) > /dev/null 2>&1 &
	@nohup kubectl port-forward svc/grafana 3000:3000 -n monitoring > /dev/null 2>&1 &
	@nohup kubectl port-forward svc/prometheus 9090:9090 -n monitoring > /dev/null 2>&1 &
	@echo "API:       http://localhost:8000"
	@echo "Grafana:   http://localhost:3000 (admin/admin)"
	@echo "Prometheus: http://localhost:9090"
	@echo "Stop:      make k8s-expose-stop"

# Stop all port-forwards
k8s-expose-stop:
	@pkill -f "kubectl port-forward" 2>/dev/null && echo "Port-forwards stopped" || echo "No port-forwards running"

# Manual rollback to previous version
k8s-rollback:
	kubectl rollout undo deployment/api deployment/worker -n $(K8S_NS)
	kubectl rollout status deployment/api deployment/worker -n $(K8S_NS)
	@echo "Rolled back to previous version."

# Availability test for k8s (API at localhost:30080 or localhost:8000 if using k8s-expose)
k8s-availability:
	./tests/availability_during_rollout.sh $(or $(HEALTH_URL),http://localhost:30080/health)

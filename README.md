# Microservices on Kubernetes: autoscaling, CI/CD and observability

[![CI/CD Pipeline](https://github.com/boterooyola/microservices-kubernetes-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/boterooyola/microservices-kubernetes-platform/actions/workflows/ci.yml)

A polyglot microservices application (Go, Java, Node.js, Python) packaged with Docker, deployed to Kubernetes with Horizontal Pod Autoscalers, tested end to end on every push, and monitored with Prometheus, Grafana and Zipkin.

> **Scope of my work.** The application code (the four APIs and the original Vue frontend) comes from the open-source [elgris/microservice-app-example](https://github.com/elgris/microservice-app-example). This project is about the **platform around it**: containerization, Kubernetes manifests, autoscaling, secrets handling, the CI/CD pipeline and the monitoring stack. I only touched application code where the integration needed it (for example, Redis authentication in the log processor).

## Architecture

```mermaid
flowchart LR
    U[User] --> FE[Frontend<br/>Nginx]
    U --> AUTH[auth-api<br/>Go]
    U --> TODOS[todos-api<br/>Node.js]
    AUTH -->|validates users| USERS[users-api<br/>Java / Spring Boot]
    TODOS -->|todo events| REDIS[(Redis<br/>pub/sub)]
    REDIS --> LOG[log-processor<br/>Python]
    REDIS --> EXP[redis-exporter]
    EXP --> PROM[Prometheus]
    PROM --> GRAF[Grafana]
    TODOS -.traces.-> ZIP[Zipkin]
    USERS -.traces.-> ZIP
```

| Service | Stack | Port | Role |
|---|---|---|---|
| frontend | Nginx | 8090 (Compose), 30080 (K8s NodePort) | Landing page with links to the tools |
| auth-api | Go | 8000 | Login and JWT issuing |
| users-api | Java, Spring Boot | 8083 | User data |
| todos-api | Node.js | 8082 | Todo CRUD, publishes events to Redis |
| log-processor | Python | — | Consumes todo events from Redis |
| redis | Redis 7 | 6379 (internal) | Message broker |
| redis-exporter | — | 9121 | Redis metrics for Prometheus |
| prometheus | — | 9090 | Metrics collection |
| grafana | — | 3000 | Dashboards |
| zipkin | — | 9411 | Distributed tracing |

## What this project demonstrates

- **Containerization**: a Dockerfile per service, multi-stage builds for Go and Java, and a 10-service Docker Compose stack.
- **Kubernetes**: Deployments, ClusterIP and NodePort Services, ConfigMaps, Secrets, liveness and readiness probes, and resource requests and limits.
- **Autoscaling**: five HPAs (2 to 10 replicas, 70% CPU and 80% memory targets) with tuned scale-up and scale-down behavior.
- **Secrets handling**: no credentials in the repository. `deploy.sh` creates the Kubernetes Secret from `.env`, and CI generates random secrets on every run.
- **CI/CD**: every push builds all images, validates the manifests, lints the scripts, checks for committed secrets and runs end-to-end tests on Docker Compose **and** on a real Kubernetes cluster (kind).
- **Observability**: Prometheus scraping Redis, Grafana with a provisioned datasource, and Zipkin traces.

## CI/CD pipeline

| Job | What it checks |
|---|---|
| Build | Builds the five application images (with layer caching). |
| Lint and validate | `docker compose config`, Kubernetes schema validation with kubeconform, shellcheck, and a check that no `.env` or Secret manifest with real values is committed. |
| End-to-end (Docker Compose) | Starts the full stack and runs `scripts/smoke-test.sh`, then checks that Prometheus scrapes Redis and that Grafana is healthy. |
| End-to-end (Kubernetes) | Creates a kind cluster, loads the images, deploys with `deploy.sh`, checks the HPAs and runs the same smoke test through port-forwarding. |

The smoke test follows a real request path: log in through `auth-api` (which validates the user against `users-api`), check that `todos-api` rejects requests without a token, list and create a todo with the JWT, and confirm that the create event reached the `log-processor` through Redis.

## Run it

### Docker Compose

```bash
cp .env.example .env      # then replace the placeholder secrets
docker compose up -d --build
./scripts/smoke-test.sh   # optional: end-to-end check
```

| URL | |
|---|---|
| http://localhost:8090 | Frontend |
| http://localhost:9090 | Prometheus |
| http://localhost:3000 | Grafana (credentials from `.env`) |
| http://localhost:9411 | Zipkin |

Demo login: `admin` / `admin`.

```bash
TOKEN=$(curl -s -X POST localhost:8000/login -H 'Content-Type: application/json' \
  -d '{"username":"admin","password":"admin"}' | jq -r .accessToken)
curl -s -H "Authorization: Bearer $TOKEN" localhost:8082/todos
```

### Kubernetes

Requires `kubectl` pointing to a cluster (kind, Minikube or Docker Desktop) and the images available to it. The deployments use `imagePullPolicy: Never`, so build the images locally:

```bash
docker build -t auth-api:latest ./auth-api
docker build -t users-api:latest ./users-api
docker build -t todos-api:latest ./todos-api
docker build -t log-processor:latest ./log-message-processor
docker build -t frontend:latest ./frontend
# kind only: kind load docker-image auth-api:latest users-api:latest todos-api:latest log-processor:latest frontend:latest

cp .env.example .env      # then replace the placeholder secrets
./k8s-manifests/deploy.sh
kubectl get hpa -w        # watch the autoscalers
```

The HPAs need [metrics-server](https://github.com/kubernetes-sigs/metrics-server) to read CPU and memory usage.

## Repository layout

```
.github/workflows/ci.yml   CI/CD pipeline
docker-compose.yml         Local stack (10 services)
k8s-manifests/
├── configmaps/            Non-sensitive configuration
├── deployments/           Six Deployments (including Redis)
├── services/              ClusterIP and NodePort Services
├── hpa/                   Five Horizontal Pod Autoscalers
├── secrets/               Example Secret (real one is created by deploy.sh)
└── deploy.sh              One-command deployment
config/                    Prometheus and Grafana configuration
scripts/smoke-test.sh      End-to-end test used by CI
auth-api/ users-api/ todos-api/ log-message-processor/ frontend/
```

## Known limitations

- The frontend is a static landing page served by Nginx; the original Vue app is kept in `frontend/src` but is not built.
- Prometheus does not scrape application metrics yet: `auth-api` and `todos-api` do not expose `/metrics`, and `users-api` runs Spring Boot 1.5, which does not expose `/actuator/prometheus`.
- Redis runs as a single replica without persistence in Kubernetes. It is meant for demos, not production.
- Prometheus, Grafana and Zipkin run only in the Docker Compose stack. In Kubernetes, the services log a warning when they cannot reach Zipkin.

## License

MIT. See [LICENSE](LICENSE). The application code is from [elgris/microservice-app-example](https://github.com/elgris/microservice-app-example), also MIT licensed.

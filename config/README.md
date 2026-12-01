# Monitoring configuration

Mounted into the containers by `docker-compose.yml`.

- **prometheus.yml**: scrape configuration. Prometheus collects Redis metrics through `redis-exporter` and its own metrics.
- **grafana/**: provisioning for Grafana. The Prometheus datasource is configured automatically.

| Tool | URL | Notes |
|---|---|---|
| Prometheus | http://localhost:9090 | Targets: `redis`, `prometheus` |
| Grafana | http://localhost:3000 | User and password come from `GF_SECURITY_ADMIN_USER` / `GF_SECURITY_ADMIN_PASSWORD` in `.env` |
| Zipkin | http://localhost:9411 | Distributed traces from `todos-api` and `users-api` |

Application-level metrics for the APIs are not scraped yet: `auth-api` and `todos-api` do not expose `/metrics`, and `users-api` runs Spring Boot 1.5, which does not expose `/actuator/prometheus`.

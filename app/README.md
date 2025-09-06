# Prod‑Ready Flask Starter — Step 1 (Local App + Docker)

This is Step 1 of the interview‑ready cloud project. You can run a containerized Flask API locally with Docker Compose and a Postgres DB, with `/health` and `/items` endpoints and basic tests.

## Quick start

### 0) Prereqs
- Docker Desktop
- (Optional) Python 3.12 + `pip` if you want to run tests locally without Docker
- `git`

### 1) Run locally with Docker Compose
```bash
# From repo root
docker compose up --build -d

# Health check
curl -s http://localhost:8080/health | jq

# Create an item
curl -s -X POST http://localhost:8080/items \
  -H 'Content-Type: application/json' \
  -d '{"name":"first-item"}' | jq

# List items
curl -s http://localhost:8080/items | jq
```

### 2) Run tests
You can run tests locally with Python or inside a container.

**Local Python (if you have Python 3.12):**
```bash
python -m venv .venv && source .venv/bin/activate
pip install -r app/requirements.txt
pytest -q
```

**Or via a throwaway container:**
```bash
docker run --rm -v "$PWD":/work -w /work python:3.12-slim \
  bash -lc "pip install -r app/requirements.txt && pytest -q"
```

### 3) Stop & clean up
```bash
docker compose down -v
```

## Endpoints

- `GET /health` → `{"status":"ok"}`
- `GET /items` → list all items
- `POST /items` with body `{"name":"..."}`
  - Returns created item with id and timestamps

## How it works

- **Flask** app served by **gunicorn** on port **8080**
- **SQLAlchemy** with **DATABASE_URL** from env (defaults to SQLite if not set)
- **Docker Compose** provides a local **Postgres** (db) service and builds the API

## Next steps (Step 2 preview)

- Terraform VPC + ECR + ECS + RDS skeleton
- Separate `envs/dev` and `envs/prod`
- GitHub Actions CI (build/test/scan) and CD (deploy to ECS)
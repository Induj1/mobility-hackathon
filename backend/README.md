# Secure OTA Backend

## Setup

```bash
pip install -r requirements.txt
```

## Start

```bash
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

## URLs

| Page | URL |
|------|-----|
| Attacker Dashboard | http://localhost:8000/dashboard |
| Corporate Portal | http://localhost:8000/corporate |
| API Docs | http://localhost:8000/docs |

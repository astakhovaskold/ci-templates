# syntax=docker/dockerfile:1.7
# Python worker with headless Chromium / Playwright support (non-root)

FROM python:3.13-slim AS runtime
WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright

COPY pyproject.toml ./
RUN apt-get update \
 && apt-get install -y --no-install-recommends libatomic1 \
 && pip install --upgrade pip \
 && python -c 'import subprocess,tomllib; deps=tomllib.load(open("pyproject.toml","rb")).get("project",{}).get("dependencies",[]); subprocess.check_call(["pip","install",*deps]) if deps else None' \
 && playwright install --with-deps chromium \
 && rm -rf /var/lib/apt/lists/*

COPY . .
RUN pip install --no-deps . \
 && useradd --create-home --uid 1001 --shell /bin/bash appuser \
 && chown -R appuser:appuser /app /ms-playwright

USER appuser
CMD ["python", "-m", "app"]

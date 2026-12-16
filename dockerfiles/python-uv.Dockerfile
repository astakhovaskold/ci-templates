# syntax=docker/dockerfile:1.7
# Python worker or Telegram bot managed by uv (non-root)

FROM ghcr.io/astral-sh/uv:python3.12-bookworm-slim AS runtime
WORKDIR /app

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_NO_CACHE=1 \
    PATH="/app/.venv/bin:${PATH}"

RUN useradd --create-home --uid 1001 --shell /bin/bash appuser

COPY pyproject.toml uv.lock .python-version* ./
RUN uv sync --frozen --no-install-project --no-dev

COPY . .
RUN uv sync --frozen --no-dev && chown -R appuser:appuser /app

USER appuser
# Override CMD per project (e.g. ["python", "-m", "my_worker.daemon"]):
CMD ["python", "-m", "app"]

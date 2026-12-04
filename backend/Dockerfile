FROM ghcr.io/astral-sh/uv:0.13.13 AS uv

FROM python:3.15.2-slim-trixie AS builder
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

FROM python:3.15.2-slim-trixie
RUN useradd --system --uid 1001 --no-create-home app
WORKDIR /app
COPY --from=builder /app/.venv /app/.venv
COPY app.py ./
ENV PATH="/app/.venv/bin:$PATH" \
    PYTHONUNBUFFERED=1
USER 1001
EXPOSE 5000
CMD ["waitress-serve", "--listen=*:5000", "app:app"]

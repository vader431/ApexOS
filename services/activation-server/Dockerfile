# Multi-stage lightweight Dockerfile for Apex OS Activation Server
FROM python:3.12-slim

WORKDIR /app

# Set non-interactive and unbuffered environment
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APEX_DB_PATH=/data/apex_licenses.db

# Install minimal runtime dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Copy packages and server source
COPY packages/apex-licensing /app/packages/apex-licensing
COPY services/activation-server /app/services/activation-server

# Install Python requirements
RUN pip install --no-cache-dir fastapi uvicorn[standard] pydantic

# Create persistent storage volume mountpoint
RUN mkdir -p /data

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:8000/health || exit 1

WORKDIR /app/services/activation-server
CMD ["python", "main.py", "--host", "0.0.0.0", "--port", "8000"]


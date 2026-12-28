# -- Build Stage --
FROM python:3.11-slim AS builder

WORKDIR /app

# Install build dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .

# Install dependencies into a local directory for copying
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --user --no-cache-dir -r requirements.txt

# -- Runtime Stage --
FROM python:3.11-slim

WORKDIR /app

# Install runtime dependencies for OpenCV and PaddleOCR
RUN apt-get update && apt-get install -y --no-install-recommends \
    libglib2.0-0 \
    libgl1 \
    libgomp1 \
    libsm6 \
    libxext6 \
    libxrender-dev \
    && rm -rf /var/lib/apt/lists/*

# Create a non-root user for security
RUN groupadd -r appuser && useradd -r -g appuser -d /app appuser

# Copy installed Python packages from builder
COPY --from=builder --chown=appuser:appuser /root/.local /home/appuser/.local

# appuser's HOME is /app, so the copied user-site packages are not found
# automatically; point PYTHONPATH (and PATH for console scripts) at them.
ENV PATH="/home/appuser/.local/bin:${PATH}"
ENV PYTHONPATH="/home/appuser/.local/lib/python3.11/site-packages"

# Copy the application code
COPY --chown=appuser:appuser . .

# Set environment variables
ENV FLASK_APP=app.py
ENV FLASK_DEBUG=false
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

# Change ownership of the uploads and db directories if needed
RUN mkdir -p uploads && chown -R appuser:appuser uploads

# Switch to the non-root user
USER appuser

EXPOSE 5000

# Render (and most PaaS hosts) inject $PORT; bind to it, defaulting to 5000 locally.
# --timeout 120: free-tier CPU is slow and first OCR load is heavy; the
# default 30s worker timeout can kill the worker during boot/first request.
CMD ["sh", "-c", "gunicorn --bind 0.0.0.0:${PORT:-5000} --workers 1 --threads 4 --timeout 120 --graceful-timeout 30 app:app"]

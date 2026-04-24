# ──────────────────────────────────────────────────────────────────────────────
# Stage 1 – dependency builder
# ──────────────────────────────────────────────────────────────────────────────
FROM python:3.10-slim AS builder

WORKDIR /build

# System build deps (needed by some Python wheels)
RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc \
        g++ \
        libffi-dev \
        libssl-dev \
    && rm -rf /var/lib/apt/lists/*

# Upgrade pip and install all Python dependencies into a separate prefix
COPY requirements.txt ./
RUN pip install --upgrade pip \
 && pip install --no-cache-dir --prefix=/install -r requirements.txt


# ──────────────────────────────────────────────────────────────────────────────
# Stage 2 – runtime image
# ──────────────────────────────────────────────────────────────────────────────
FROM python:3.10-slim AS runtime

# ── Install Chrome + ChromeDriver (required for Selenium scrapers) ─────────────
RUN apt-get update && apt-get install -y --no-install-recommends \
        wget \
        gnupg \
        unzip \
        curl \
        ca-certificates \
        # Chrome runtime libs
        libnss3 \
        libatk1.0-0 \
        libatk-bridge2.0-0 \
        libcups2 \
        libdrm2 \
        libxkbcommon0 \
        libxcomposite1 \
        libxdamage1 \
        libxfixes3 \
        libxrandr2 \
        libgbm1 \
        libasound2 \
        libpango-1.0-0 \
        libpangocairo-1.0-0 \
        libgtk-3-0 \
    && wget -q -O /tmp/chrome.deb \
        "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" \
    && apt-get install -y /tmp/chrome.deb \
    && rm /tmp/chrome.deb \
    # webdriver-manager will handle chromedriver automatically at runtime
    && rm -rf /var/lib/apt/lists/*

# ── Copy installed Python packages from builder ───────────────────────────────
COPY --from=builder /install /usr/local

# ── App source ────────────────────────────────────────────────────────────────
WORKDIR /app

COPY src/       ./src/
COPY config/    ./config/
COPY run_dashboard.py ./

# ── Non-root user for security ─────────────────────────────────────────────────
RUN useradd --create-home --shell /bin/bash appuser \
    && chown -R appuser:appuser /app
USER appuser

# ── Runtime env defaults (override via --env-file or -e at docker run) ────────
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PORT=5000 \
    # Tell webdriver-manager to cache drivers inside the container
    WDM_LOG=0 \
    WDM_LOCAL=1

# Chrome flags for headless container environment
ENV CHROME_OPTIONS="--headless --no-sandbox --disable-dev-shm-usage --disable-gpu"

EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=10s --start-period=15s --retries=3 \
    CMD curl -f http://localhost:5000/api/health || exit 1

CMD ["python", "run_dashboard.py"]

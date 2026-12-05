FROM python:3.15-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e

RUN apt-get update \
 && apt-get install -y --only-upgrade --no-install-recommends \
    libssl3t64=3.5.10-1~deb13u1 \
    openssl=3.5.10-1~deb13u1 \
    openssl-provider-legacy=3.5.10-1~deb13u1 \
    libzstd1=1.5.7+dfsg-1+deb13u1 \
 && rm -rf /var/lib/apt/lists/*

ENV PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt requirements.lock ./
RUN pip install --no-cache-dir --require-hashes -r requirements.lock -r requirements.txt
COPY app.py .
USER 10001:10001
EXPOSE 5000
HEALTHCHECK --interval=15s --timeout=3s CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/healthz',timeout=2).close()"]
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--worker-tmp-dir", "/dev/shm", "--access-logfile", "-", "app:app"]

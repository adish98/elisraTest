FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app.py .

EXPOSE 5000

# Runs as root on purpose: the app reads the host's /var/run/docker.sock, whose owner and
# group differ between Docker Desktop and Linux hosts. Access to that socket is
# root-equivalent anyway, so a non-root user would add no real isolation here.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--access-logfile", "-", "app:app"]

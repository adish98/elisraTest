# Job 2: start from the default (official) nginx image and modify it into a reverse proxy.
ARG BASE_IMAGE=nginx:stable-alpine
FROM ${BASE_IMAGE}

# 1) Remove the default "Welcome to nginx" server block that ships with the image.
RUN rm -f /etc/nginx/conf.d/default.conf

# 2) Add the reverse-proxy server block. At start-up the official image runs envsubst on
#    /etc/nginx/templates/*.template and writes the result to /etc/nginx/conf.d/.
COPY templates/default.conf.template /etc/nginx/templates/default.conf.template

# Upstream = the Flask container (Docker container name / Kubernetes Service name).
ENV UPSTREAM_HOST=flask-app \
    UPSTREAM_PORT=5000

EXPOSE 80

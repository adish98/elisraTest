FROM nginxinc/nginx-unprivileged:stable-alpine-slim@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6
COPY templates/default.conf.template /etc/nginx/templates/default.conf.template
ENV UPSTREAM_HOST=flask-app UPSTREAM_PORT=5000 NGINX_ENVSUBST_OUTPUT_DIR=/tmp
USER 0:0
RUN apk add --no-cache nginx=1.30.8-r1 \
 && apk upgrade --no-cache \
 && sed -i 's@/etc/nginx/conf.d/\*.conf@/tmp/default.conf@' /etc/nginx/nginx.conf
USER 101:101
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s CMD ["wget", "-qO", "/dev/null", "http://127.0.0.1:8080/nginx-health"]

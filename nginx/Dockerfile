FROM nginxinc/nginx-unprivileged:stable-alpine@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
COPY templates/default.conf.template /etc/nginx/templates/default.conf.template
ENV UPSTREAM_HOST=flask-app UPSTREAM_PORT=5000 NGINX_ENVSUBST_OUTPUT_DIR=/tmp
USER 0:0
RUN sed -i 's@/etc/nginx/conf.d/\*.conf@/tmp/default.conf@' /etc/nginx/nginx.conf
USER 101:101
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s CMD ["wget", "-qO", "/dev/null", "http://127.0.0.1:8080/nginx-health"]

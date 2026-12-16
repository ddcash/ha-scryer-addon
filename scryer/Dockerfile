# Keep this tag in step with "version" in config.yaml.
FROM ghcr.io/scryer-media/scryer:0.23.3

RUN apk add --no-cache jq nginx

COPY --chmod=0755 run.sh /run.sh
COPY nginx.conf.template /etc/scryer-nginx.conf.template

ENTRYPOINT ["/run.sh"]

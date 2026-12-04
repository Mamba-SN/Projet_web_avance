FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# Installation de Varnish et varnish-modules (inclut vmod_vsthrottle) depuis le même dépôt Debian
# pour garantir la compatibilité ABI sans compilation lourde.
RUN apt-get -o Acquire::ForceIPv4=true update && \
    apt-get -o Acquire::ForceIPv4=true install -y --no-install-recommends \
      varnish \
      varnish-modules \
      curl \
      ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Répertoire VSM partagé avec prometheus_varnish_exporter
RUN mkdir -p /var/lib/varnish/varnishd && chown -R vcache:varnish /var/lib/varnish

COPY default.vcl /etc/varnish/default.vcl

EXPOSE 80

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -fsS http://127.0.0.1:80/health > /dev/null || exit 1

CMD ["varnishd", "-F", "-f", "/etc/varnish/default.vcl", "-a", ":80", "-s", "malloc,256m", "-n", "/var/lib/varnish/varnishd"]

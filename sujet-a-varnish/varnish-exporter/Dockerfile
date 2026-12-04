FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# Installation de varnish (pour le binaire varnishstat compatible ABI) et prometheus-varnish-exporter
RUN apt-get -o Acquire::ForceIPv4=true update && \
    apt-get -o Acquire::ForceIPv4=true install -y --no-install-recommends \
      varnish \
      prometheus-varnish-exporter && \
    rm -rf /var/lib/apt/lists/*

EXPOSE 9131

ENTRYPOINT ["prometheus-varnish-exporter"]
CMD ["-n", "/var/lib/varnish/varnishd", "-web.listen-address=:9131", "-no-exit"]

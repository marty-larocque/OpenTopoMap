FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    postgresql-14 postgresql-14-postgis-3 postgresql-contrib \
    osm2pgsql osmium-tool \
    gdal-bin python3-gdal \
    mapnik-utils python3-mapnik \
    python3-pil \
    fonts-dejavu-core fonts-dejavu-extra unifont \
    curl wget unzip ca-certificates gosu \
    && rm -rf /var/lib/apt/lists/*

# The OpenTopoMap checkout is bind-mounted at runtime (see run.sh) so style
# edits on the host take effect without rebuilding the image.
VOLUME /opt/OpenTopoMap
WORKDIR /opt/pipeline

COPY scripts/ /opt/pipeline/scripts/
RUN chmod +x /opt/pipeline/scripts/*.sh

ENTRYPOINT ["/opt/pipeline/scripts/entrypoint.sh"]

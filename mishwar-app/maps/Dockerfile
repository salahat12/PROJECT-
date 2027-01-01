# Downloads the OpenStreetMap extract and cuts out the area Mishwar works in.
FROM debian:12-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl osmium-tool \
    && rm -rf /var/lib/apt/lists/*
COPY cut.sh /cut.sh
ENTRYPOINT ["sh", "/cut.sh"]

# QLever (SPARQL engine) for Google Cloud Run, with the Olympics index baked in.
# Built by cloudbuild.yaml: the index files (olympics.*) are produced in ./index
# by the official QLever image and copied into /data below.
FROM docker.io/adfreiburg/qlever:latest

USER root
RUN mkdir -p /data && chown qlever:qlever /data
COPY --chown=qlever:qlever index/ /data/
COPY start.sh /qlever/start.sh
RUN chmod 755 /qlever/start.sh

USER qlever
WORKDIR /data

# Cloud Run injects $PORT (default 8080) and sends requests to 0.0.0.0:$PORT.
# The stock entrypoint of the base image is meant for interactive `docker run`
# use (it rewrites UIDs and exits without a TTY), so we replace it with our own
# foreground start script.
ENTRYPOINT ["/qlever/start.sh"]

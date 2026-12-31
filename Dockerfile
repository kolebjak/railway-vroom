# VROOM route optimisation engine, packaged for Railway and paired with Valhalla.
#
# Wraps the upstream image (vroom + the vroom-express HTTP API) with an entrypoint
# that generates config.yml from environment variables and binds the ports Railway
# actually routes to. See entrypoint.sh for the reasoning.
FROM ghcr.io/vroom-project/vroom-docker:v1.15.0

COPY entrypoint.sh /railway_entrypoint.sh
COPY forward.js /railway_forward.js

# Upstream's HEALTHCHECK polls localhost:3000, which the entrypoint always serves.
EXPOSE 3000

ENTRYPOINT ["bash", "/railway_entrypoint.sh"]
CMD []

# Grafana with the Amazon Managed Prometheus data source built in.
# The app subnets have no internet route, so plugins cannot be installed at runtime.
FROM docker.io/grafana/grafana:13.4.1

ENV GF_PATHS_PLUGINS=/opt/grafana-plugins

USER root
RUN mkdir -p /opt/grafana-plugins \
  && grafana cli --pluginsDir /opt/grafana-plugins plugins install grafana-amazonprometheus-datasource 3.3.6
USER 472

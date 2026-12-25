#!/usr/bin/env bash
# Puts the collector and Grafana images in private ECR, because the cluster has no internet route.
# Images that are already there are skipped.
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_REGION=us-east-1 AWS_PAGER=""

# Reads the image names from variables.tf, so versions are set in one place.
image() { grep -oE "[0-9]+\.dkr\.ecr\.[a-z0-9-]+\.amazonaws\.com/$1:[^\"]+" variables.tf; }
OTEL=$(image otel-collector-contrib)
GRAFANA=$(image grafana-amp)

missing() {
  local path=${1#*/} err
  local repo=${path%%:*} tag=${path##*:}
  if err=$(aws ecr describe-images --repository-name "$repo" --image-ids imageTag="$tag" 2>&1 >/dev/null); then
    echo "already in ECR: $path"
    return 1
  fi
  case $err in
    *RepositoryNotFoundException*) aws ecr create-repository --repository-name "$repo" --tags Key=project,Value=roboshop >/dev/null ;;
    *ImageNotFoundException*) ;;
    *) echo "$err" >&2; exit 1 ;;
  esac
}

push() {
  aws ecr get-login-password | docker login --username AWS --password-stdin "${1%%/*}"
  docker push "$1"
}

if missing "$OTEL"; then
  docker pull --platform linux/amd64 "docker.io/otel/opentelemetry-collector-contrib:${OTEL##*:}"
  docker tag "docker.io/otel/opentelemetry-collector-contrib:${OTEL##*:}" "$OTEL"
  push "$OTEL"
fi

if missing "$GRAFANA"; then
  docker build --platform linux/amd64 -t "$GRAFANA" grafana
  push "$GRAFANA"
fi

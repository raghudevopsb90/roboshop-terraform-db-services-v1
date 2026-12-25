# Usage: make apply env=dev    installs everything: images, Prometheus, OTEL collector, Grafana
#        make verify env=dev   checks the pods and that metrics are arriving
#        make password         prints the Grafana admin password
#        make plan env=dev     previews changes
#        make destroy env=dev  removes everything except the images, including the metrics history

env ?= dev

# The AWS provider needs about 700 MB, which does not fit in /home on the server.
export TF_DATA_DIR := /var/tmp/roboshop-monitoring-tf-$(env)

.PHONY: images init plan apply verify password destroy

images:
	bash scripts/images.sh

init:
	rm -rf $(TF_DATA_DIR) *.auto.tfvars
	terraform init -backend-config=env-$(env)/state.tfvars
	# Copies this environment's inputs here so Terraform auto-loads them.
	cp env-$(env)/*.auto.tfvars .

plan: init
	terraform plan

apply: images init
	terraform apply -auto-approve
	@echo "Done. Metrics start arriving in about 2 minutes: make verify env=$(env)"

verify:
	kubectl -n observability rollout status daemonset/otel-collector --timeout=60s
	kubectl -n observability rollout status deployment/grafana --timeout=60s
	bash scripts/query.sh roboshop-$(env)-eks 'count(k8s_pod_phase)'

password:
	@kubectl -n observability get secret grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo

destroy: init
	terraform destroy -auto-approve

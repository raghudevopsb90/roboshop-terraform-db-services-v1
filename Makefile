# Usage: make apply env=dev   |   make destroy env=prod

init:
	rm -rf .terraform *.auto.tfvars
	terraform init -backend-config=env-$(env)/state.tfvars
	# Copies this environment's inputs into the root so Terraform auto-loads them.
	cp env-$(env)/*.auto.tfvars .

plan: init
	terraform plan

apply: init
	terraform apply -auto-approve

destroy: init
	$(MAKE) k8s-cleanup
	terraform destroy -auto-approve

k8s-cleanup:
	vpc_name=$$(sed -n 's/^vpc_name *= *"\([^"]*\)".*/\1/p' vpc.auto.tfvars); \
	region=$$(sed -n 's/^aws_region *= *"\([^"]*\)".*/\1/p' common.auto.tfvars); \
	if [ -z "$$vpc_name" ] || [ -z "$$region" ]; then \
	  echo "vpc_name and aws_region are required for Kubernetes cleanup"; \
	  exit 1; \
	fi; \
	CLUSTER_NAME="$$vpc_name-eks" AWS_REGION="$$region" NAMESPACE=monitoring APP_NAMESPACE=roboshop \
	  ./scripts/k8s-destroy-cleanup.sh

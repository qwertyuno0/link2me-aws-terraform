#!/usr/bin/env bash
set -euo pipefail

INFRA_DIR="$HOME/project/link2me-infra"

echo "==> Destroying the dev environment (ALB, servers, database, cache, network)"
cd "$INFRA_DIR/environments/dev"
terraform destroy -auto-approve -input=false

echo
echo "Dev destroyed. ECR and the state bucket are kept."
echo "To remove those too (always AFTER dev):"
echo "  cd $INFRA_DIR/bootstrap && terraform destroy"

et -euo pipefail

REGION=ap-south-1
APP_DIR="$HOME/project/link2me"
INFRA_DIR="$HOME/project/link2me-infra"
APP_TAG=v2          # must match image_tag in environments/dev/main.tf
MIGRATE_TAG=migrate

echo "==> 1/4 Bootstrap: ECR repository and state bucket"
cd "$INFRA_DIR/bootstrap"
terraform init -input=false
terraform apply -auto-approve -input=false
ECR_URL=$(terraform output -raw repository_url)

echo "==> 2/4 Log in to ECR"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${ECR_URL%%/*}"

image_exists() {
	  aws ecr describe-images --repository-name link2me --image-ids imageTag="$1" --region "$REGION" > /dev/null 2>&1
  }

echo "==> 3/4 Build and push images (skipped if already in ECR)"
if ! image_exists "$APP_TAG"; then
	  docker build -t "link2me:$APP_TAG" "$APP_DIR"
	    docker tag "link2me:$APP_TAG" "$ECR_URL:$APP_TAG"
	      docker push "$ECR_URL:$APP_TAG"
fi
if ! image_exists "$MIGRATE_TAG"; then
	  docker build --target builder -t "link2me:$MIGRATE_TAG" "$APP_DIR"
	    docker tag "link2me:$MIGRATE_TAG" "$ECR_URL:$MIGRATE_TAG"
	      docker push "$ECR_URL:$MIGRATE_TAG"
fi
image_exists "$APP_TAG" && image_exists "$MIGRATE_TAG" || { echo "Images missing in ECR, stopping."; exit 1; }

echo "==> 4/4 Create the dev environment"
cd "$INFRA_DIR/environments/dev"
terraform init -input=false
terraform apply -auto-approve -input=false

echo
echo "Done. Wait about 5 minutes for the servers to boot, then open:"
terraform output -raw alb_url
echo

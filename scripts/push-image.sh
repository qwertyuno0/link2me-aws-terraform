#!/usr/bin/env bash
# Build the app from ~/project/link2me and push it to ECR as <tag>.
# Usage: ./scripts/push-image.sh v3
set -euo pipefail

TAG="${1:?usage: push-image.sh <tag>   for example: push-image.sh v3}"
REGION=ap-south-1
APP_DIR="$HOME/project/link2me"

cd "$HOME/project/link2me-infra/bootstrap"
ECR_URL=$(terraform output -raw repository_url)

aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${ECR_URL%%/*}"

# Tags are never overwritten: a version is pushed once and stays the same.
for t in "$TAG" "migrate-$TAG"; do
  if aws ecr describe-images --repository-name link2me --image-ids imageTag="$t" --region "$REGION" > /dev/null 2>&1; then
    echo "ERROR: $t already exists in ECR. Choose a new tag."
    exit 1
  fi
done

docker build --provenance=false -t "link2me:$TAG" "$APP_DIR"
docker build --provenance=false --target builder -t "link2me:migrate-$TAG" "$APP_DIR"

docker tag "link2me:$TAG" "$ECR_URL:$TAG"
docker tag "link2me:migrate-$TAG" "$ECR_URL:migrate-$TAG"
docker push "$ECR_URL:$TAG"
docker push "$ECR_URL:migrate-$TAG"

echo "Pushed $TAG and migrate-$TAG. Run the Release workflow with image_tag=$TAG"

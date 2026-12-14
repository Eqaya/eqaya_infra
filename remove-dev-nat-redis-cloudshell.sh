#!/usr/bin/env bash
# Removes the DEV NAT gateway and the DEV Redis node. Touches nothing in prod.
# Run in AWS CloudShell (us-east-1). Without "apply" it only shows what exists.
#   bash remove-dev-nat-redis-cloudshell.sh          # look only
#   bash remove-dev-nat-redis-cloudshell.sh apply    # delete
set -euo pipefail
export AWS_DEFAULT_REGION=us-east-1
NAT=nat-05a79bd977cd6d037            # eqaya-dev-vpc-us-east-1a
RTB=rtb-041f08fa4b252b947            # eqaya-dev-vpc-private
EIP=eipalloc-0f7876ed3bd396f01       # 44.193.180.72, used only by the dev NAT
REDIS=eqaya-dev-redis
REDIS_SUBNETS=eqaya-dev-redis-subnet

echo "== NAT gateway =="
aws ec2 describe-nat-gateways --nat-gateway-ids "$NAT" \
  --query 'NatGateways[0].[NatGatewayId,State,Tags[?Key==`Name`]|[0].Value]' --output text
echo "== Redis =="
aws elasticache describe-cache-clusters --cache-cluster-id "$REDIS" \
  --query 'CacheClusters[0].[CacheClusterId,CacheNodeType,CacheClusterStatus]' --output text || true

if [ "${1:-}" != "apply" ]; then
  echo; echo "Looked only. Nothing was changed. Add the word apply to delete."; exit 0
fi

NAME=$(aws ec2 describe-nat-gateways --nat-gateway-ids "$NAT" --query 'NatGateways[0].Tags[?Key==`Name`]|[0].Value' --output text)
case "$NAME" in eqaya-dev-*) ;; *) echo "NAT name is '$NAME', not a dev one. Stopping."; exit 1;; esac

echo "Removing the default route from the dev private route table..."
aws ec2 delete-route --route-table-id "$RTB" --destination-cidr-block 0.0.0.0/0 || true
echo "Deleting the dev NAT gateway (takes a minute or two)..."
aws ec2 delete-nat-gateway --nat-gateway-id "$NAT" >/dev/null
aws ec2 wait nat-gateway-deleted --nat-gateway-ids "$NAT"
echo "Releasing its public address..."
aws ec2 release-address --allocation-id "$EIP"

echo "Deleting dev Redis (takes a few minutes)..."
aws elasticache delete-cache-cluster --cache-cluster-id "$REDIS" >/dev/null
aws elasticache wait cache-cluster-deleted --cache-cluster-id "$REDIS"
aws elasticache delete-cache-subnet-group --cache-subnet-group-name "$REDIS_SUBNETS"

echo "Done. Dev NAT gateway and dev Redis are gone."

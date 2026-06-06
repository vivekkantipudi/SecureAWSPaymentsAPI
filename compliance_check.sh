#!/bin/bash
# compliance_check.sh
# Validates that the deployed infrastructure meets fintech security and compliance standards.

# Fail script on any error
set -e

# Load environment variables
if [ -f .env ]; then
    export $(cat .env | sed 's/#.*//g' | xargs)
fi

# Default endpoint
ENDPOINT=${AWS_ENDPOINT_URL:-http://localhost:4566}
WORKSPACE=${1:-dev}
BUCKET_NAME="fintech-payment-events-$WORKSPACE"
TABLE_NAME="transactions-$WORKSPACE"
POLICY_NAME="lambda-payment-processor-policy-$WORKSPACE"

echo "=============================================="
echo "  Compliance Checks - Workspace: $WORKSPACE"
echo "=============================================="
echo ""

# -----------------------------------------------
# CHECK 1: S3 Public Access Block
# -----------------------------------------------
echo "[CHECK 1] Verifying S3 Public Access Block on bucket: $BUCKET_NAME..."
PUBLIC_ACCESS_BLOCK=$(aws --endpoint-url=$ENDPOINT s3api get-public-access-block --bucket $BUCKET_NAME 2>&1)

BLOCK_PUBLIC_ACLS=$(echo $PUBLIC_ACCESS_BLOCK | jq '.PublicAccessBlockConfiguration.BlockPublicAcls')
BLOCK_PUBLIC_POLICY=$(echo $PUBLIC_ACCESS_BLOCK | jq '.PublicAccessBlockConfiguration.BlockPublicPolicy')
IGNORE_PUBLIC_ACLS=$(echo $PUBLIC_ACCESS_BLOCK | jq '.PublicAccessBlockConfiguration.IgnorePublicAcls')
RESTRICT_PUBLIC_BUCKETS=$(echo $PUBLIC_ACCESS_BLOCK | jq '.PublicAccessBlockConfiguration.RestrictPublicBuckets')

if [[ "$BLOCK_PUBLIC_ACLS" == "true" && \
      "$BLOCK_PUBLIC_POLICY" == "true" && \
      "$IGNORE_PUBLIC_ACLS" == "true" && \
      "$RESTRICT_PUBLIC_BUCKETS" == "true" ]]; then
    echo "  ✓ SUCCESS: S3 bucket has public access block fully enabled."
else
    echo "  ✗ FAILURE: S3 public access block is not correctly configured."
    echo "    BlockPublicAcls=$BLOCK_PUBLIC_ACLS, BlockPublicPolicy=$BLOCK_PUBLIC_POLICY"
    echo "    IgnorePublicAcls=$IGNORE_PUBLIC_ACLS, RestrictPublicBuckets=$RESTRICT_PUBLIC_BUCKETS"
    exit 1
fi
echo ""

# -----------------------------------------------
# CHECK 2: S3 Encryption (aws:kms)
# -----------------------------------------------
echo "[CHECK 2] Verifying S3 Encryption on bucket: $BUCKET_NAME..."
BUCKET_ENCRYPTION=$(aws --endpoint-url=$ENDPOINT s3api get-bucket-encryption --bucket $BUCKET_NAME 2>&1)
SSE_ALGORITHM=$(echo $BUCKET_ENCRYPTION | jq -r '.ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm')

if [[ "$SSE_ALGORITHM" == "aws:kms" ]]; then
    echo "  ✓ SUCCESS: S3 bucket is encrypted with aws:kms."
else
    echo "  ✗ FAILURE: S3 bucket encryption is not aws:kms. Found: $SSE_ALGORITHM"
    exit 1
fi
echo ""

# -----------------------------------------------
# CHECK 3: DynamoDB Encryption
# -----------------------------------------------
echo "[CHECK 3] Verifying DynamoDB Encryption on table: $TABLE_NAME..."
TABLE_DESCRIPTION=$(aws --endpoint-url=$ENDPOINT dynamodb describe-table --table-name $TABLE_NAME 2>&1)
SSE_STATUS=$(echo $TABLE_DESCRIPTION | jq -r '.Table.SSEDescription.Status')

if [[ "$SSE_STATUS" == "ENABLED" || "$SSE_STATUS" == "ENABLING" ]]; then
    echo "  ✓ SUCCESS: DynamoDB table encryption is enabled."
else
    echo "  ✗ FAILURE: DynamoDB encryption is not enabled. Status: $SSE_STATUS"
    exit 1
fi
echo ""

# -----------------------------------------------
# CHECK 4: S3 Versioning
# -----------------------------------------------
echo "[CHECK 4] Verifying S3 Versioning on bucket: $BUCKET_NAME..."
VERSIONING=$(aws --endpoint-url=$ENDPOINT s3api get-bucket-versioning --bucket $BUCKET_NAME 2>&1)
VERSIONING_STATUS=$(echo $VERSIONING | jq -r '.Status')

if [[ "$VERSIONING_STATUS" == "Enabled" ]]; then
    echo "  ✓ SUCCESS: S3 bucket versioning is enabled."
else
    echo "  ✗ FAILURE: S3 bucket versioning is not enabled. Status: $VERSIONING_STATUS"
    exit 1
fi
echo ""

# -----------------------------------------------
# CHECK 5: IAM Policy - No Wildcard Actions
# -----------------------------------------------
echo "[CHECK 5] Verifying IAM policy for wildcard actions..."

# Find the policy ARN
POLICY_ARN=$(aws --endpoint-url=$ENDPOINT iam list-policies --scope Local --query "Policies[?PolicyName=='$POLICY_NAME'].Arn" --output text 2>&1)

if [[ -z "$POLICY_ARN" || "$POLICY_ARN" == "None" ]]; then
    echo "  ✗ FAILURE: Could not find IAM policy: $POLICY_NAME"
    exit 1
fi

POLICY_VERSION=$(aws --endpoint-url=$ENDPOINT iam get-policy --policy-arn $POLICY_ARN --query 'Policy.DefaultVersionId' --output text 2>&1)
POLICY_DOC=$(aws --endpoint-url=$ENDPOINT iam get-policy-version --policy-arn $POLICY_ARN --version-id $POLICY_VERSION 2>&1)

# Extract all actions and check for wildcards
# We allow logs: actions but nothing else with wildcards
WILDCARD_ACTIONS=$(echo $POLICY_DOC | jq -r '
  .PolicyVersion.Document.Statement[].Action |
  if type == "array" then .[] else . end |
  select(contains("*"))
' 2>/dev/null || true)

# Filter out acceptable log actions (they don't have wildcards in the action names anyway)
FORBIDDEN_WILDCARDS=""
if [[ -n "$WILDCARD_ACTIONS" ]]; then
    while IFS= read -r action; do
        if [[ ! "$action" =~ ^logs: ]]; then
            FORBIDDEN_WILDCARDS="$FORBIDDEN_WILDCARDS $action"
        fi
    done <<< "$WILDCARD_ACTIONS"
fi

FORBIDDEN_WILDCARDS=$(echo "$FORBIDDEN_WILDCARDS" | xargs)

if [[ -z "$FORBIDDEN_WILDCARDS" ]]; then
    echo "  ✓ SUCCESS: No forbidden wildcard actions found in IAM policy."
else
    echo "  ✗ FAILURE: Forbidden wildcard actions found: $FORBIDDEN_WILDCARDS"
    exit 1
fi
echo ""

# -----------------------------------------------
# CHECK 6: Lambda Function Exists
# -----------------------------------------------
FUNCTION_NAME="process-payment-$WORKSPACE"
echo "[CHECK 6] Verifying Lambda function exists: $FUNCTION_NAME..."
LAMBDA_CONFIG=$(aws --endpoint-url=$ENDPOINT lambda get-function --function-name $FUNCTION_NAME 2>&1)

if echo "$LAMBDA_CONFIG" | jq -e '.Configuration.FunctionName' > /dev/null 2>&1; then
    echo "  ✓ SUCCESS: Lambda function '$FUNCTION_NAME' exists."
else
    echo "  ✗ FAILURE: Lambda function '$FUNCTION_NAME' not found."
    exit 1
fi
echo ""

# -----------------------------------------------
# CHECK 7: S3 Bucket Notification → Lambda Trigger
# -----------------------------------------------
echo "[CHECK 7] Verifying S3 → Lambda event trigger..."
NOTIFICATION_CONFIG=$(aws --endpoint-url=$ENDPOINT s3api get-bucket-notification-configuration --bucket $BUCKET_NAME 2>&1)

LAMBDA_CONFIGS=$(echo $NOTIFICATION_CONFIG | jq -r '.LambdaFunctionConfigurations // [] | length')

if [[ "$LAMBDA_CONFIGS" -gt 0 ]]; then
    echo "  ✓ SUCCESS: S3 bucket has Lambda trigger configured."
else
    echo "  ✗ FAILURE: No Lambda trigger found on S3 bucket."
    exit 1
fi
echo ""

echo "=============================================="
echo "  ✓ All Compliance Checks Passed!"
echo "=============================================="

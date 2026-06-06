# ============================================================================
# Outputs - Expose key resource identifiers
# ============================================================================

output "kms_key_id" {
  description = "The ID of the customer-managed KMS key"
  value       = aws_kms_key.fintech_key.key_id
}

output "kms_key_arn" {
  description = "The ARN of the customer-managed KMS key"
  value       = aws_kms_key.fintech_key.arn
}

output "s3_bucket_name" {
  description = "The name of the payment events S3 bucket"
  value       = aws_s3_bucket.payment_events.id
}

output "s3_bucket_arn" {
  description = "The ARN of the payment events S3 bucket"
  value       = aws_s3_bucket.payment_events.arn
}

output "dynamodb_table_name" {
  description = "The name of the transactions DynamoDB table"
  value       = aws_dynamodb_table.transactions.name
}

output "dynamodb_table_arn" {
  description = "The ARN of the transactions DynamoDB table"
  value       = aws_dynamodb_table.transactions.arn
}

output "lambda_function_name" {
  description = "The name of the payment processor Lambda function"
  value       = aws_lambda_function.process_payment_lambda.function_name
}

output "lambda_function_arn" {
  description = "The ARN of the payment processor Lambda function"
  value       = aws_lambda_function.process_payment_lambda.arn
}

output "iam_role_name" {
  description = "The name of the Lambda execution IAM role"
  value       = aws_iam_role.lambda_payment_processor_role.name
}

output "iam_role_arn" {
  description = "The ARN of the Lambda execution IAM role"
  value       = aws_iam_role.lambda_payment_processor_role.arn
}

output "iam_policy_arn" {
  description = "The ARN of the Lambda IAM policy"
  value       = aws_iam_policy.lambda_policy.arn
}

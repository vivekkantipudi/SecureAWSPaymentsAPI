# 🔐 Secure AWS Payments API — Infrastructure as Code

A production-grade fintech infrastructure built with **Terraform** and tested locally using **LocalStack**. This project demonstrates how to build a secure, event-driven, serverless payment processing pipeline on AWS — entirely defined as code.

---

## 📋 Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Tech Stack](#tech-stack)
- [Prerequisites](#prerequisites)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Deployment](#deployment)
- [Compliance Checks](#compliance-checks)
- [End-to-End Testing](#end-to-end-testing)
- [Security Features](#security-features)
- [Multi-Environment Support](#multi-environment-support)
- [Troubleshooting](#troubleshooting)

---

## Overview

This project simulates the work of a cloud engineer at a fintech startup. The goal is to build the core infrastructure for a **payments API** where:

- Everything is defined as **Infrastructure as Code** (no manual setup)
- All resources are tested **locally** before touching a real AWS account
- Security is built-in from day one — encryption, least-privilege access, no public data

### What Does It Do?

1. A client uploads a payment event file (JSON) to an **S3 bucket**
2. The upload automatically triggers a **Lambda function**
3. The Lambda reads the file and writes a transaction record to **DynamoDB**
4. All data is **encrypted** using a customer-managed **KMS key**
5. The Lambda has **only the exact permissions** it needs — nothing more

---

## Architecture

```
┌──────────────┐       ┌─────────────────────────┐       ┌───────────────────┐
│   Client     │       │   S3 Bucket             │       │   Lambda Function │
│  (uploads    │──────▶│  payment-events         │──────▶│  processPayment   │
│   JSON file) │       │  (encrypted, versioned, │       │  (reads S3 file,  │
│              │       │   no public access)     │       │   writes to DB)   │
└──────────────┘       └─────────────────────────┘       └────────┬──────────┘
                                                                  │
                        ┌─────────────────────────┐               │
                        │   KMS Key               │               │
                        │  (encrypts S3 &         │               │
                        │   DynamoDB data)         │               │
                        └─────────────────────────┘               │
                                                                  ▼
                                                         ┌───────────────────┐
                                                         │  DynamoDB Table   │
                                                         │  transactions     │
                                                         │  (encrypted)      │
                                                         └───────────────────┘
```

---

## Tech Stack

| Tool | Purpose |
|------|---------|
| **Terraform** | Infrastructure as Code — defines all AWS resources |
| **LocalStack** | Local AWS emulator — test everything without real AWS costs |
| **Docker** | Runs the LocalStack container |
| **AWS CLI** | Interact with AWS services from the command line |
| **Python 3.9** | Lambda function runtime |
| **Bash** | Compliance checking script |

---

## Prerequisites

Make sure you have these installed on your system:

- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [Terraform](https://developer.hashicorp.com/terraform/downloads) (v1.5+)
- [AWS CLI](https://aws.amazon.com/cli/) (v2)
- [Git](https://git-scm.com/)
- `jq` (JSON processor for the compliance script)

---

## Project Structure

```
SecureAWSPaymentsAPI/
├── src/
│   └── process_payment.py    # Lambda function code
├── docker-compose.yml         # LocalStack container config
├── main.tf                    # All Terraform resources (13 resources)
├── variables.tf               # Configurable Terraform variables
├── outputs.tf                 # Resource ARNs, names, and IDs
├── compliance_check.sh        # Security compliance validation (7 checks)
├── .env.example               # Environment variables template
├── .gitignore                 # Files excluded from version control
└── README.md                  # This file
```

---

## Getting Started

### 1. Clone the Repository

```bash
git clone <repository-url>
cd SecureAWSPaymentsAPI
```

### 2. Set Up Environment Variables

```bash
cp .env.example .env
source .env    # Linux/Mac
# On Windows PowerShell:
# $env:AWS_ACCESS_KEY_ID="test"
# $env:AWS_SECRET_ACCESS_KEY="test"
# $env:AWS_DEFAULT_REGION="us-east-1"
# $env:AWS_ENDPOINT_URL="http://localhost:4566"
```

### 3. Start LocalStack

```bash
docker compose up -d
```

Verify it's running:
```bash
curl http://localhost:4566/_localstack/health
```

### 4. Initialize Terraform

```bash
terraform init
```

---

## Deployment

### Create Workspaces

```bash
terraform workspace new dev
terraform workspace new staging
terraform workspace select dev
```

### Deploy to Dev

```bash
terraform apply -auto-approve
```

This creates **13 resources**: KMS key, S3 bucket (with versioning, encryption, public access block), DynamoDB table, IAM role + policy, Lambda function, S3 trigger, and Lambda permission.

---

## Compliance Checks

Run the automated security compliance script:

```bash
chmod +x compliance_check.sh
./compliance_check.sh dev
```

The script validates 7 security checks:

| # | Check | What It Verifies |
|---|-------|-----------------|
| 1 | S3 Public Access Block | All 4 public access settings are blocked |
| 2 | S3 Encryption | Bucket uses `aws:kms` encryption |
| 3 | DynamoDB Encryption | Table SSE is enabled with KMS |
| 4 | S3 Versioning | Bucket versioning is enabled |
| 5 | IAM No-Wildcard Actions | No `*` wildcards in IAM policy actions |
| 6 | Lambda Function | Function exists and is configured |
| 7 | S3 → Lambda Trigger | Event notification is properly set up |

---

## End-to-End Testing

### Upload a Test Payment Event

```bash
echo '{"paymentId": "PAY-001", "amount": 250.00, "currency": "USD"}' > payment.json

aws --endpoint-url http://localhost:4566 s3 cp payment.json s3://fintech-payment-events-dev/
```

### Verify the Transaction Record

Wait ~10 seconds, then:

```bash
aws --endpoint-url http://localhost:4566 dynamodb scan --table-name transactions-dev
```

You should see a record with `Status: "PROCESSED"` and the `ObjectKey` matching your uploaded file.

---

## Security Features

### 🔑 Encryption at Rest
- Customer-managed **KMS key** with automatic key rotation
- S3 bucket encrypted with `aws:kms`
- DynamoDB table encrypted with the same KMS key

### 🛡️ Least-Privilege IAM
The Lambda function can **only**:
- `s3:GetObject` — read from the payment-events bucket
- `dynamodb:PutItem` — write to the transactions table
- `kms:Decrypt` / `kms:GenerateDataKey` — use the encryption key
- `logs:*` — write CloudWatch logs

**No wildcard (`*`) actions** are used for S3 or DynamoDB.

### 🚫 No Public Data
All four S3 public access block settings are enabled:
- Block Public ACLs ✅
- Block Public Policy ✅
- Ignore Public ACLs ✅
- Restrict Public Buckets ✅

---

## Multi-Environment Support

The project uses **Terraform workspaces** to manage separate environments:

```bash
terraform workspace list       # See all workspaces
terraform workspace select dev # Switch to dev
terraform workspace select staging # Switch to staging
```

All resource names include the workspace name:
- S3: `fintech-payment-events-{workspace}`
- DynamoDB: `transactions-{workspace}`
- Lambda: `process-payment-{workspace}`

Each workspace has its own isolated Terraform state.

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| `docker compose up` fails | Make sure Docker Desktop is running |
| S3 bucket creation fails with DNS error | Ensure `s3_use_path_style = true` is in the provider config |
| LocalStack crashes on startup | Use volume mount `/var/lib/localstack` (not `/tmp/localstack`) |
| Lambda not triggered after S3 upload | Check `aws_lambda_permission` and `aws_s3_bucket_notification` resources |
| `terraform init` fails | Check internet connection — it needs to download providers |
| Compliance script fails with `jq not found` | Install `jq`: `sudo apt install jq` or `choco install jq` |

---

## License

This project is for educational purposes.

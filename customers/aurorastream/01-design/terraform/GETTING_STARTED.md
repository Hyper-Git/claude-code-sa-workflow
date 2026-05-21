# Getting Started with Terraform — AuroraStream Phase 1

**Who this guide is for:** The AuroraStream engineering team (Sofia's team).  
**Assumed prior knowledge:** None. This guide assumes you have never used Terraform before.  
**Time to complete:** 1–2 hours for first-time setup; ~10 minutes for subsequent deploys.

---

## What Is Terraform and Why Are We Using It?

Terraform is a tool that lets you describe your AWS infrastructure as code — the same way you describe your application. Instead of clicking through the AWS console and trying to remember what you clicked, you write a `.tf` file that says "I want a VPC with these settings," and Terraform creates it.

**Why does this matter for AuroraStream?**
- Every environment (dev, staging, prod) is provisioned identically from the same code
- Changes go through Git review — no more "who clicked what in prod"
- If something breaks, you can see exactly what changed in a git diff
- Future phases (ECS Fargate, Aurora Global Database) follow the same pattern — you learn once

---

## Step 0: Install Required Tools

You need to do this once per machine. If someone on the team already has these installed, pair with them first.

### Terraform

**Windows (recommended: winget)**
```powershell
winget install --id Hashicorp.Terraform
# Verify:
terraform version
# Should show: Terraform v1.6.x or later
```

**Mac (Homebrew)**
```bash
brew tap hashicorp/tap
brew install hashicorp/tap/terraform
terraform version
```

**Linux**
```bash
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install terraform
terraform version
```

### AWS CLI

**Windows**
```powershell
winget install --id Amazon.AWSCLI
aws --version
```

**Mac**
```bash
brew install awscli
aws --version
```

**Linux**
```bash
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip && sudo ./aws/install
aws --version
```

---

## Step 1: Configure AWS Credentials

Terraform uses your AWS credentials to create resources. You need an IAM user or role with permissions.

**Ask your AWS account admin to create an IAM user for you** with the `PowerUserAccess` managed policy (or a scoped policy if your org requires least-privilege for human users too).

Then configure the CLI:

```bash
aws configure
# Enter when prompted:
# AWS Access Key ID: <your key ID>
# AWS Secret Access Key: <your secret key>
# Default region: eu-west-1
# Default output format: json
```

Verify it works:
```bash
aws sts get-caller-identity
# Should return your account ID, user ARN, and user ID
# If this fails, your credentials are wrong — check with your AWS admin
```

---

## Step 2: Create the Terraform State Infrastructure (ONE-TIME ONLY)

**Why this step?** Terraform stores a record of everything it has created in a "state file." In a team, everyone needs to share the same state file — otherwise two people running Terraform at the same time would create conflicts. We store the state file in an S3 bucket and use DynamoDB to prevent two people from running Terraform simultaneously.

**This is the chicken-and-egg problem:** the S3 bucket and DynamoDB table that will store Terraform state cannot themselves be managed by Terraform (yet). You create them manually once, then Terraform manages everything else.

Run these commands once — they create the state infrastructure:

```bash
# --- Create the S3 state bucket ---
# Note: S3 bucket names are globally unique. Replace "aurorastream-terraform-state"
# if this name is already taken (you'll get an error saying so).

aws s3api create-bucket \
  --bucket aurorastream-terraform-state \
  --region eu-west-1 \
  --create-bucket-configuration LocationConstraint=eu-west-1

# GDPR Art.32: Enable encryption on the state bucket
aws s3api put-bucket-encryption \
  --bucket aurorastream-terraform-state \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {
        "SSEAlgorithm": "aws:kms"
      },
      "BucketKeyEnabled": true
    }]
  }'

# Enable versioning: if the state file is accidentally corrupted,
# you can restore a previous version
aws s3api put-bucket-versioning \
  --bucket aurorastream-terraform-state \
  --versioning-configuration Status=Enabled

# Block all public access to the state bucket
aws s3api put-public-access-block \
  --bucket aurorastream-terraform-state \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"


# --- Create the DynamoDB state lock table ---
# This prevents two people from running "terraform apply" at the same time.
# The table needs exactly one attribute: "LockID" (string).

aws dynamodb create-table \
  --table-name aurorastream-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region eu-west-1

echo "State infrastructure created successfully."
echo "S3 bucket: aurorastream-terraform-state"
echo "DynamoDB table: aurorastream-terraform-locks"
```

Verify the bucket exists:
```bash
aws s3 ls | grep aurorastream-terraform-state
# Should print a line with the bucket name
```

---

## Step 3: Create the CodeStar Connection to GitHub (ONE-TIME ONLY)

The CI/CD pipeline needs to connect to your GitHub repository. AWS uses "CodeStar Connections" for this.

1. Open the AWS Console: https://eu-west-1.console.aws.amazon.com/codesuite/settings/connections
2. Click **Create connection**
3. Select **GitHub** as the provider
4. Name it: `aurorastream-github`
5. Click **Connect to GitHub** — GitHub will ask you to authorise the AWS Connector app
6. After authorising, click **Update pending connection** → **Connect**
7. The status should change to **Available**
8. Copy the Connection ARN (format: `arn:aws:codestar-connections:eu-west-1:ACCOUNT_ID:connection/UUID`)
9. Paste the ARN into `terraform.tfvars` as `codestar_connection_arn`

**If you skip this step**, CodePipeline will be created but the Source stage will fail immediately. You can fix it later by updating `codestar_connection_arn` and re-running `terraform apply`.

---

## Step 4: Create an ACM Certificate for Your Domain (ONE-TIME ONLY)

The ALB serves HTTPS — it needs an SSL/TLS certificate for your domain.

**Option A — New certificate from ACM (recommended if you control DNS)**:
```bash
aws acm request-certificate \
  --domain-name "streaming.aurorastream.com" \
  --subject-alternative-names "*.aurorastream.com" \
  --validation-method DNS \
  --region eu-west-1

# Note the CertificateArn in the output
# Then follow the DNS validation instructions in the ACM console:
# ACM → Certificates → your cert → "Create records in Route 53" button
# (or add the CNAME records to your DNS provider manually)
```

**Option B — Import an existing certificate**:
```bash
aws acm import-certificate \
  --certificate fileb://certificate.pem \
  --private-key fileb://private-key.pem \
  --certificate-chain fileb://chain.pem \
  --region eu-west-1
```

After creating/importing, copy the Certificate ARN and paste it into `terraform.tfvars` as `acm_certificate_arn`:
```
acm_certificate_arn = "arn:aws:acm:eu-west-1:ACCOUNT_ID:certificate/YOUR-CERT-UUID"
```

**If you skip this step**: Terraform will still apply successfully — the HTTPS listener is simply not created. The ALB will respond on port 80 with an HTTP→HTTPS redirect, but no HTTPS endpoint will exist until you set `acm_certificate_arn` and re-run `terraform apply`.

---

## Step 5: Create Your Variables File

Copy the example file and fill in your real values:

```bash
cd terraform/
cp terraform.tfvars.example terraform.tfvars
```

Open `terraform.tfvars` in your text editor and update:

| Variable | What to put |
|----------|-------------|
| `ec2_ami_id` | Latest Amazon Linux 2023 AMI (see command below) |
| `artifacts_bucket_suffix` | Your 12-digit AWS account ID |
| `codestar_connection_arn` | ARN from Step 3 |
| `acm_certificate_arn` | ARN from Step 4 (leave empty to skip HTTPS for now) |
| `alarm_email` | Your team's on-call email address |

Find the latest Amazon Linux 2023 AMI:
```bash
aws ssm get-parameter \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --region eu-west-1 \
  --query Parameter.Value \
  --output text
# Copy the output (looks like ami-0abc123...) into terraform.tfvars as ec2_ami_id
```

Find your AWS account ID:
```bash
aws sts get-caller-identity --query Account --output text
# Copy the 12-digit number into terraform.tfvars as artifacts_bucket_suffix
```

**Important:** Add `terraform.tfvars` to `.gitignore` before committing anything:
```bash
echo "terraform.tfvars" >> .gitignore
echo ".terraform/" >> .gitignore
echo "*.tfstate" >> .gitignore
echo "*.tfstate.backup" >> .gitignore
echo "phase1.tfplan" >> .gitignore
```

---

## Step 6: Initialise Terraform

This downloads the AWS provider plugin and connects to the S3 backend you created in Step 2.

```bash
terraform init

# Expected output:
# Initializing the backend...
# Successfully configured the backend "s3"!
# Initializing provider plugins...
# - Installing hashicorp/aws v5.xx.x...
# - Installing hashicorp/random v3.x.x...
# Terraform has been successfully initialized!
```

If you see an error about the S3 bucket not existing, go back to Step 2.

---

## Step 7: Preview What Terraform Will Create

Before creating anything, always run `plan` first. It shows you exactly what will change without making any changes.

```bash
terraform plan -out=phase1.tfplan

# This will print a long list of resources to be created.
# Look for anything that says "destroy" or "replace" — those are potentially dangerous.
# For a first-time apply, everything should say "create".

# Count the resources to be created:
terraform plan -out=phase1.tfplan 2>&1 | grep "Plan:"
# Example: "Plan: 73 to add, 0 to change, 0 to destroy."
```

Read through the plan. If anything looks wrong, fix the `terraform.tfvars` or `.tf` files and run `plan` again.

---

## Step 8: Apply (Create the Infrastructure)

```bash
terraform apply phase1.tfplan

# Terraform will create resources in dependency order.
# This takes approximately 15-25 minutes (RDS Aurora takes the longest — ~10 min).
# Do not interrupt it once started.

# When complete, you'll see:
# Apply complete! Resources: 73 added, 0 changed, 0 destroyed.
# Followed by the outputs section with ALB DNS, Aurora endpoints, etc.
```

**If `apply` fails partway through:**
- Read the error message carefully
- Fix the underlying issue (most common: missing permissions, wrong variable value)
- Run `terraform plan` again — Terraform will only create the remaining resources
- Run `terraform apply` again — it will pick up where it left off

---

## Step 9: Post-Apply Manual Steps

After `terraform apply` completes successfully:

1. **Configure DNS:** Create a CNAME or Alias record pointing your domain to the ALB DNS name:
   ```bash
   terraform output alb_dns_name
   # Create: streaming.aurorastream.com → <output value>
   ```

2. **Subscribe to alerts:** Go to the SNS console → Topics → `aurorastream-dev-alerts` → Create subscription → Email → Enter your team inbox. Click the confirmation link AWS sends.

3. **Retrieve the database password:** The Aurora master password is stored in Secrets Manager.
   ```bash
   terraform output aurora_master_user_secret_arn
   # Then:
   aws secretsmanager get-secret-value \
     --secret-id <arn from above> \
     --query SecretString \
     --output text
   # Use the password field to update your application's database configuration.
   ```

4. **Update the application config:** Update `application.properties` or `application.yml` in your Java app with the new Aurora and Redis endpoints:
   ```bash
   terraform output app_config_summary
   ```

5. **Add buildspec.yml to the app repo:** See the sample in `README.md`. Without this file, CodeBuild will fail.

6. **Bookmark the dashboard:**
   ```bash
   terraform output cloudwatch_dashboard_url
   ```

---

## Day-to-Day Terraform Commands

Once set up, these are the commands you'll use regularly:

```bash
# See what's currently deployed (useful for understanding the state)
terraform show

# Get the value of a specific output
terraform output alb_dns_name

# Preview a change you made to a .tf file
terraform plan

# Apply a change after reviewing the plan
terraform apply

# Destroy ALL resources (only use this when tearing down dev environments)
# WARNING: This deletes the database. Make sure you have a backup.
terraform destroy
```

---

## Troubleshooting Common Issues

### "Error: NoCredentialProviders"
Your AWS credentials aren't configured. Run `aws configure` again and verify with `aws sts get-caller-identity`.

### "Error: BucketAlreadyExists" on the state bucket
The bucket name `aurorastream-terraform-state` is taken (by you or someone else). Add a unique suffix:
```bash
# In the create-bucket command in Step 2, change to:
--bucket aurorastream-terraform-state-<your-account-id>
# And update the backend block in main.tf to match.
```

### "Error: InvalidParameterException: DBClusterIdentifier ... already exists"
You previously ran `terraform apply` and it partially succeeded. Run `terraform plan` — Terraform will detect what already exists and skip it.

### "Error: AccessDeniedException"
Your IAM user/role doesn't have permission to create the resource. Contact your AWS admin to add the missing permission.

### "Error: The certificate ARN ... is not valid"
You haven't updated the certificate ARN in `compute.tf`. See Step 4 for how to create/import a certificate.

### Pipeline runs but CodeBuild fails with "YAML_FILE_ERROR: buildspec not found"
You need to add `buildspec.yml` to the root of your application repository. See the sample in `README.md`.

---

## Getting Help

- **Terraform documentation:** https://registry.terraform.io/providers/hashicorp/aws/latest/docs
- **AWS Console:** https://eu-west-1.console.aws.amazon.com/
- **CloudWatch dashboard:** `terraform output cloudwatch_dashboard_url`
- **Build logs:** AWS Console → CodeBuild → Build History → click a build → "View logs"
- **Deployment logs:** AWS Console → CodeDeploy → Deployments → click a deployment → "View events"

If you are stuck, run `terraform plan` first — it often gives you a clear error message explaining exactly what is wrong.

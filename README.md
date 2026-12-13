# Terraform AWS Infrastructure

This project provisions baseline AWS infrastructure with Terraform:

- Terraform remote state backend (S3 + DynamoDB lock)
- network stack (VPC, public/private subnets, IGW, NAT, route tables)
- ECR repository for Docker images
- EKS cluster + node group for application deployment

## What is created

### Root modules

- `module.s3_backend` — S3 bucket for `tfstate` and DynamoDB table for state locking
- `module.vpc` — VPC and networking resources
- `module.ecr` — ECR repository + policy for push/pull in the current AWS account
- `module.eks` — EKS cluster, IAM roles, and managed node group
- `module.jenkins` — Jenkins deployment via Helm
- `module.argo_cd` — Argo CD core + applications chart
- `module.rds` — database module with Aurora/RDS switch

### Module details

- `modules/s3-backend`
  - `aws_s3_bucket` + versioning + ownership controls
  - `aws_s3_bucket_public_access_block` (full public access block)
  - `aws_s3_bucket_server_side_encryption_configuration` (SSE-S3, `AES256`)
  - `aws_dynamodb_table` for locking
- `modules/vpc`
  - `aws_vpc`
  - public/private subnets in 3 AZs
  - `aws_internet_gateway`
  - `aws_eip` + `aws_nat_gateway`
  - route tables and associations
- `modules/ecr`
  - `aws_ecr_repository`
  - `aws_ecr_repository_policy`
- `modules/eks`
  - `aws_eks_cluster`
  - `aws_eks_node_group`
  - IAM roles and policy attachments for control plane and worker nodes
- `modules/jenkins`
   - Jenkins Helm release
   - JCasC seed job
- `modules/argo_cd`
   - Argo CD Helm release
   - Argo CD applications Helm release
- `modules/rds`
   - `use_aurora = true` → Aurora cluster + writer (+ optional readers)
   - `use_aurora = false` → single `aws_db_instance`
   - shared `aws_db_subnet_group`, `aws_security_group`, parameter groups

## Requirements

- Terraform `>= 1.6.0, < 2.0.0`
- AWS CLI configured (`aws configure`)
- Permissions to create S3, DynamoDB, VPC, ECR, EKS, and IAM resources

## Current parameters

- Region: `us-west-2`
- S3 backend bucket: `terraform-state-bucket-viktor-001001`
- DynamoDB table: `terraform-locks`
- VPC CIDR: `10.0.0.0/16`
- Public subnets: `10.0.1.0/24`, `10.0.2.0/24`, `10.0.3.0/24`
- Private subnets: `10.0.4.0/24`, `10.0.5.0/24`, `10.0.6.0/24`
- ECR: `lesson-5-ecr`
- EKS cluster: `eks-cluster-demo`
- Node instance type: `m7i-flex.large`
- Node disk size: `30 GiB`
- Node scaling: `min=1`, `desired=2`, `max=2`
- DB mode: `use_aurora = true`
- DB instance class: `db.t3.medium`

## Helm chart (Django)

The repository includes [charts/django-app](charts/django-app):

- `Deployment` (ECR image + `envFrom` with `ConfigMap`)
- `Service` of type `LoadBalancer`
- `HPA` (min `2`, max `6`, CPU `70%`)
- `ConfigMap` for non-sensitive environment variables
- `Secret` for sensitive values

Basic commands:

1. `helm lint ./charts/django-app`
2. `helm upgrade --install django-app ./charts/django-app`

Pass secrets during deploy (recommended via `--set-string`):

- `helm upgrade --install my-django ./charts/django-app --set-string secrets.POSTGRES_PASSWORD="your_password" --set-string secrets.DJANGO_SECRET_KEY="your_secret_key"`

> Values are injected into `Secret` via `secrets.POSTGRES_PASSWORD` and `secrets.DJANGO_SECRET_KEY` in [charts/django-app/values.yaml](charts/django-app/values.yaml).

## Push Docker image to ECR

1. Get the ECR repository URL:
   - `terraform output -raw aws_ecr_repository_url`

2. Log in to ECR with AWS CLI:
   - `aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin <ACCOUNT_ID>.dkr.ecr.us-west-2.amazonaws.com`

3. Tag and push the image:
   - `docker tag django-app:latest <ECR_REPOSITORY_URL>:v1`
   - `docker push <ECR_REPOSITORY_URL>:v1`

4. Set Helm values in [charts/django-app/values.yaml](charts/django-app/values.yaml):
   - `image.repository`: `<ECR_REPOSITORY_URL>` (without `:tag`)
   - `image.tag`: fixed version tag, e.g. `v1`

Example:

- `image.repository: 099731417120.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr`
- `image.tag: v1`

## Verify the result

1. Connect `kubectl` to EKS:
   - `aws eks update-kubeconfig --region us-west-2 --name eks-cluster-demo`

2. Check resources (as requested):
   - `kubectl get svc,hpa,pods`

3. Get the `LoadBalancer` address:
   - check `EXTERNAL-IP` in `kubectl get svc`
   - or run: `kubectl get svc django-app-django -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'`

> `LoadBalancer` address provisioning is not instant and may take a few minutes.

## Important backend note (bootstrap)

The remote backend is already configured in [backend.tf](backend.tf), but the S3 bucket and DynamoDB table are created by this same project. This requires a bootstrap flow.

Recommended sequence:

1. Temporarily comment out `terraform { backend "s3" ... }` in [backend.tf](backend.tf), or run `terraform init -backend=false`.
2. Create backend resources:
   - `terraform apply -target=module.s3_backend`
3. Restore backend config in [backend.tf](backend.tf).
4. Migrate state:
   - `terraform init -migrate-state`
5. Continue as usual:
   - `terraform plan`
   - `terraform apply`

## Quick start

1. Initialize:
   - `terraform init`
2. Format and validate:
   - `terraform fmt -recursive`
   - `terraform validate`
3. Plan:
   - `terraform plan -out tfplan`
4. Apply:
   - `terraform apply tfplan`

## Hide DB password

Do not hardcode DB password in [main.tf](main.tf).

The RDS module now uses AWS-managed password rotation/storage:

- `manage_master_user_password = true`
- password is stored in AWS Secrets Manager
- Terraform outputs only the secret ARN (sensitive), not plaintext

Use one of these safe options:

1. Recommended: keep managed password mode enabled (no password variable needed).
2. Optional fallback (manual password mode):
   - set `manage_master_user_password = false`
   - pass `TF_VAR_db_password` or local `terraform.tfvars`

Get Secrets Manager ARN after apply:

- `terraform output -raw db_master_secret_arn`

## How to apply Terraform

Use this flow when deploying from scratch:

1. Initialize providers/modules:
   - `terraform init`
2. Validate configuration:
   - `terraform validate`
3. Plan:
   - `terraform plan`
4. Apply:
   - `terraform apply`

If this is the first run and EKS data sources fail because the cluster does not exist yet, apply EKS first and then run full apply:

1. `terraform apply -target=module.eks`
2. `terraform apply`

## How to verify Jenkins job

1. Get Jenkins endpoint:
   - `kubectl get svc -n jenkins`
   - `kubectl get svc jenkins -n jenkins`
   - `kubectl get svc jenkins -n jenkins -o wide`
   - open the `EXTERNAL-IP`/hostname in a browser.
2. Log in to Jenkins (credentials from your Jenkins values/secrets setup).
3. Open the pipeline job (for example `goit-django-docker`).
4. Run **Build Now**.
5. Verify build stages:
   - checkout source
   - build image from `Dockerfile`
   - push image to ECR
   - update tag in GitOps `values.yaml`
   - push commit to `lesson-8-9`
6. Confirm results:
   - new image tag in ECR
   - new commit in Git repository

## How to see result in Argo CD

1. Ensure Argo CD `Application` resources exist:
   - `kubectl get applications.argoproj.io -n argocd`
2. Install/update Argo CD Applications chart:
   - `helm upgrade --install argo-cd-apps modules/argo_cd/charts -n argocd -f modules/argo_cd/values.yaml`
   - make sure `targetRevision` in `modules/argo_cd/values.yaml` is set to `lesson-8-9`
3. Get Argo CD endpoint (in terminal) for browser access:
    - Find the real Argo CD server service name:
       - `kubectl get svc -n argocd`
       - in many installs it is `argo-cd-argocd-server` (not `argocd-server`)
    - If Argo CD server service is `LoadBalancer`:
       - `kubectl get svc <argocd-server-service-name> -n argocd`
       - `kubectl get svc <argocd-server-service-name> -n argocd -o wide`
     - open `EXTERNAL-IP` (or hostname) in browser.
   - If service is `ClusterIP`:
       - `kubectl port-forward svc/<argocd-server-service-name> -n argocd 8080:443`
     - open `https://localhost:8080`
4. Get Argo CD admin password:
   - `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 --decode`
   - username: `admin`
5. Open Argo CD UI.
6. Open your application and check:
   - **Sync Status** = `Synced`
   - **Health** = `Healthy`
7. If needed, run manual sync from UI or CLI:
   - `argocd app sync example-app`
8. Verify deployed objects in cluster:
   - `kubectl get deploy,svc,pods -n <app-namespace>`

## Outputs

- `s3_bucket_name`
- `dynamodb_table_name`
- `aws_ecr_repository_name`
- `aws_ecr_repository_url`
- `eks_cluster_endpoint`
- `eks_cluster_name`
- `eks_node_role_arn`
- `jenkins_release_name`
- `jenkins_namespace`

## Free Tier note

This setup is **not Free Tier friendly**:

- EKS control plane is billed hourly.
- NAT Gateway is billed hourly + data processing.
- On small Free Tier instances (`t2.micro`/`t3.micro`), after system pods (`kube-system`) are scheduled, there is usually not enough capacity to run `2` Django replicas reliably.
- Even if worker nodes may qualify for Free Tier in some cases, the full stack (EKS + NAT + LB) is not free.

## Project structure

- [main.tf](main.tf) — provider and module calls
- [backend.tf](backend.tf) — S3 remote backend
- [outputs.tf](outputs.tf) — root outputs
- [modules/s3-backend](modules/s3-backend) — backend resources
- [modules/vpc](modules/vpc) — networking
- [modules/ecr](modules/ecr) — ECR
- [modules/eks](modules/eks) — EKS
- [modules/jenkins](modules/jenkins) — Jenkins via Helm
- [modules/argo_cd](modules/argo_cd) — Argo CD + Argo CD applications chart
- [modules/rds](modules/rds) — Aurora/RDS switchable database module
- [charts/django-app](charts/django-app) — Django Helm chart

## Destroy infrastructure

- `terraform destroy`

Before destroy, make sure ECR has no images and the S3 bucket has no objects/versions; otherwise deletion may fail.

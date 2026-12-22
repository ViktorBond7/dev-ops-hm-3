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
- `module.monitoring` — Prometheus + Grafana stack via Helm
- `module.rds` — database module with Aurora/RDS switch

## Architecture scheme

```mermaid
flowchart TB
   DEV[Developer]
   GIT[(GitHub Repository)]
   TF[Terraform Root Module]

   subgraph AWS[Amazon Web Services]
      subgraph NET[VPC]
         PUB[Public Subnets]
         PRIV[Private Subnets]
      end

      ECR[(ECR)]
      RDS[(RDS/Aurora)]

      subgraph EKS[EKS Cluster]
         JENKINS[Jenkins]
         ARGO[Argo CD]
         APP[Django App]
         MON[Prometheus + Grafana + metrics-server]
      end
   end

   DEV --> GIT
   DEV --> TF
   TF --> NET
   TF --> EKS
   TF --> ECR
   TF --> RDS

   GIT --> JENKINS
   JENKINS --> ECR
   JENKINS --> GIT
   ARGO --> GIT
   ARGO --> APP
   APP --> RDS
   MON --> EKS
```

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
- `modules/monitoring`
   - kube-prometheus-stack Helm release (Prometheus, Grafana, Alertmanager)
- `modules/rds`
   - `use_aurora = true` → Aurora cluster + writer (+ optional readers)
   - `use_aurora = false` → single `aws_db_instance`
   - shared `aws_db_subnet_group`, `aws_security_group`, parameter groups

## Requirements

- Terraform `>= 1.6`
- AWS CLI configured (`aws configure`)
- Permissions to create S3, DynamoDB, VPC, ECR, EKS, and IAM resources

## Required Terraform variables
Before running terraform plan or terraform apply without interactive prompts, provide the required credentials (via TF_VAR_* environment variables, a local terraform.tfvars file, or -var flags):

- jenkins_admin_user — Jenkins admin username
- jenkins_admin_password — Jenkins admin password (sensitive)
- github_username — GitHub username used by Jenkins/GitOps automation
- github_token — GitHub personal access token with repo access (sensitive)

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
- DB mode: `use_aurora = false` (standard RDS myapp-db)
- DB instance class: `db.t3.micro`
- GitOps branch: final-project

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

Secrets setup (two modes):

1. Existing Secret mode (`secrets.create: false`)
    - create secret before Helm deploy:
       - `kubectl create secret generic django-app-secret --namespace default --from-literal=POSTGRES_PASSWORD='<your_password>' --from-literal=DJANGO_SECRET_KEY='<your_secret_key>'`
    - keep `secrets.existingSecret: "django-app-secret"` in [charts/django-app/values.yaml](charts/django-app/values.yaml).

2. Chart-managed Secret mode (`secrets.create: true`)
    - pass values on deploy:
       - `helm upgrade --install my-django ./charts/django-app --set-string secrets.create=true --set-string secrets.POSTGRES_PASSWORD="your_password" --set-string secrets.DJANGO_SECRET_KEY="your_secret_key"`

If you use another secret name (for example `example-app-django-secrets`), set the same value in `secrets.existingSecret`.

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

## Service exposure mode (LoadBalancer vs ClusterIP)

For cost and security reasons, some services were switched from `LoadBalancer` (AWS ELB) to `ClusterIP`.

What this changes:

- `LoadBalancer` service: has external endpoint (`EXTERNAL-IP`/hostname).
- `ClusterIP` service: internal-only; access via `kubectl port-forward` or ingress.

Quick checks:

- `kubectl get svc -A`
- if `EXTERNAL-IP` is empty and type is `ClusterIP`, this is expected behavior.

Examples for browser access with `ClusterIP`:

- Jenkins: `kubectl port-forward svc/jenkins -n jenkins 8080:8080`
- Argo CD: `kubectl port-forward svc/<argocd-server-service-name> -n argocd 8080:443`
- Django app (if switched to ClusterIP): `kubectl port-forward svc/example-app-django -n default 8000:80`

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

0. Initialize providers/modules:
   - `terraform init`
1. Validate configuration:
   - `terraform validate`
2. Plan:
   - `terraform plan`
3. Apply:
   - `terraform apply`

If this is the first run and EKS data sources fail because the cluster does not exist yet, apply EKS first and then run full apply:

1. `terraform apply -target=module.eks`
2. `terraform apply`

## How to verify Jenkins job

1. Get Jenkins endpoint:
   - `kubectl get svc -n jenkins`
   - `kubectl get svc jenkins -n jenkins`
   - `kubectl get svc jenkins -n jenkins -o wide`
   - open access via port-forward: 
   `kubectl port-forward svc/jenkins -n jenkins 8080:8080` and open http://localhost:8080 in a browser.
2. Log in to Jenkins (credentials from your Jenkins values/secrets setup).
3. Open the pipeline job (for example `goit-django-docker`).
4. Run **Build Now**.
5. Verify build stages:
   - checkout source
   - build image from `Dockerfile`
   - push image to ECR
   - update tag in GitOps `values.yaml`
   - push commit to `final-project`
6. Confirm results:
   - new image tag in ECR
   - new commit in Git repository

## Monitoring: Prometheus and Grafana

This project can be monitored with `kube-prometheus-stack` (Prometheus Operator, Prometheus, Alertmanager, Grafana).
`metrics-server` is also deployed via Terraform so HPA can read CPU/memory metrics.

What it gives:

- Prometheus collects Kubernetes metrics (nodes, pods, workloads, API server).
- Grafana provides ready dashboards for cluster health, CPU/memory, and workload behavior.
- Alertmanager is included for alert routing (optional if you do not configure receivers).

Install (Terraform-managed):

1. Apply Terraform (creates/updates monitoring release):
   - `terraform apply`
2. Verify release:
   - `helm list -n monitoring`

Verify:

- `kubectl get pods -n monitoring`
- `helm list -n monitoring`
- `kubectl get apiservice v1beta1.metrics.k8s.io`
- `kubectl top nodes`

Open Grafana in browser:

1. Port-forward:
   - `kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80`
2. Open `http://localhost:3000`
3. Login:
   - username: `admin`
   - password: `kubectl get secret --namespace monitoring monitoring-grafana -o jsonpath="{.data.admin-password}" | base64 --decode`

Open Prometheus in browser:

1. Port-forward:
   - `kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-prometheus 9090:9090`
2. Open `http://localhost:9090`

Service names note:

- Monitoring is created by Terraform module `module.monitoring` with Helm release name `monitoring`.
- Because of that, service names are prefixed with release name (for example `monitoring-grafana`, `monitoring-kube-prometheus-prometheus`).
- If `release_name` changes in [main.tf](main.tf), update `port-forward` service names accordingly.

## CI/CD scheme

```mermaid
flowchart LR
   DEV[Developer]
   GIT[(Git repository\napp source + Helm values)]
   JENKINS[Jenkins Pipeline]
   KANIKO[Kaniko build pod]
   ECR[(Amazon ECR)]
   GITOPS[GitOps commit\n(update image tag in values.yaml)]
   ARGO[Argo CD]
   EKS[(EKS cluster)]
   APP[Django Deployment/Service]

   DEV -->|push code| GIT
   GIT -->|webhook/poll| JENKINS
   JENKINS -->|run build stage| KANIKO
   KANIKO -->|build + push image| ECR
   JENKINS -->|commit new tag| GITOPS
   GITOPS -->|push to branch| GIT
   GIT -->|watch targetRevision| ARGO
   ARGO -->|sync manifests| EKS
   EKS --> APP
   APP -->|pull image| ECR
```

Pipeline flow summary:

1. Developer pushes code to Git.
2. Jenkins runs pipeline and starts Kaniko build.
3. Kaniko builds image and pushes to ECR.
4. Jenkins updates image tag in GitOps `values.yaml` and pushes commit.
5. Argo CD detects Git change and syncs application to EKS.
6. Kubernetes pulls the new image from ECR and rolls out pods.

## How to see result in Argo CD

1. Ensure Argo CD `Application` resources exist:
   - `kubectl get applications.argoproj.io -n argocd`
2. Install/update Argo CD Applications chart:
   - `helm upgrade --install argo-cd-apps modules/argo_cd/charts -n argocd -f modules/argo_cd/values.yaml`
   - make sure `targetRevision` in `modules/argo_cd/charts/values.yaml` is set to `final-project`
3. Get Argo CD endpoint (in terminal) for browser access:
    - Find the real Argo CD server service name:
       - `kubectl get svc -n argocd`
       - for the argocd release it is `argocd-server`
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

## RDS module: structure and usage

RDS module files in [modules/rds](modules/rds):

- [modules/rds/shared.tf](modules/rds/shared.tf) — shared resources (`aws_db_subnet_group`, `aws_security_group`)
- [modules/rds/rds.tf](modules/rds/rds.tf) — standard RDS (`aws_db_instance`) and `aws_db_parameter_group`
- [modules/rds/aurora.tf](modules/rds/aurora.tf) — Aurora cluster, writer, readers, cluster parameter group
- [modules/rds/variables.tf](modules/rds/variables.tf) — module input variables
- [modules/rds/outputs.tf](modules/rds/outputs.tf) — module outputs

Example module usage:

```hcl
module "rds" {
  source = "./modules/rds"

  name                  = "myapp-db"
  use_aurora            = false
  instance_class        = "db.t3.micro"
  engine                = "postgres"
  engine_version        = "17.7"
  multi_az              = false

  db_name               = "myapp"
  username              = "postgres"
  manage_master_user_password = true

  subnet_private_ids    = module.vpc.private_subnets
  subnet_public_ids     = module.vpc.public_subnets
  publicly_accessible   = true
  vpc_id                = module.vpc.vpc_id

  parameters = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }
}
```

### RDS module variables

- `name` — DB resource base name.
- `use_aurora` — switch mode:
  - `true` → Aurora cluster.
  - `false` → single `aws_db_instance`.
- `engine` — engine for standard RDS (for example `postgres`).
- `engine_version` — engine version for standard RDS.
- `engine_cluster` — engine for Aurora cluster (for example `aurora-postgresql`).
- `engine_version_cluster` — engine version for Aurora cluster.
- `instance_class` — instance class for DB compute (for example `db.t3.micro`).
- `allocated_storage` — storage size (GiB), for standard RDS.
- `aurora_instance_count` — total Aurora instances count (writer + readers), minimum 1.
- `db_name` — database name.
- `username` — master username.
- `password` — optional manual password (used only when `manage_master_user_password = false`).
- `manage_master_user_password` — when `true`, AWS stores password in Secrets Manager.
- `subnet_private_ids` — private subnet IDs list.
- `subnet_public_ids` — public subnet IDs list.
- `publicly_accessible` — choose subnet group source and public exposure.
- `vpc_id` — VPC ID for security group.
- `multi_az` — Multi-AZ for standard RDS mode.
- `backup_retention_period` — backup retention days.
- `parameters` — DB parameter map (for parameter groups).
- `parameter_group_family_rds` — family for `aws_db_parameter_group`.
- `parameter_group_family_aurora` — family for `aws_rds_cluster_parameter_group`.
- `tags` — common tags map.

### How to change DB type, engine, instance class

Edit `module "rds"` in [main.tf](main.tf#L90-L131):

1. Change DB type:
   - set `use_aurora = true` for Aurora
   - set `use_aurora = false` for standard RDS
2. Change engine/version:
   - standard RDS: update `engine` + `engine_version`
   - Aurora: update `engine_cluster` + `engine_version_cluster`
3. Change instance size:
   - set `instance_class` (for example `db.t3.micro` → `db.t3.small`)
4. Change HA mode (standard RDS):
   - set `multi_az = true/false`
5. Apply changes:
   - `terraform plan`
   - `terraform apply`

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
- `monitoring_release_name`
- `monitoring_namespace`
- `db_endpoint`
- `db_master_secret_arn` (sensitive)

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
- [modules/monitoring](modules/monitoring) — Prometheus + Grafana via kube-prometheus-stack
- [modules/rds](modules/rds) — Aurora/RDS switchable database module
- [charts/django-app](charts/django-app) — Django Helm chart

## Destroy infrastructure

Recommended destroy flow:

1. Preview:
   - `terraform plan -destroy`
2. Destroy:
   - `terraform destroy`

Important notes before destroy:

- Empty ECR repositories (images/tags), otherwise repository deletion can fail.
- Ensure S3 backend bucket has no objects/versions if Terraform tries to remove it.
- If RDS/Aurora has final snapshot enabled, destroy can take longer and may request snapshot-related confirmations.
- After destroy, verify resources are removed:
  - `aws eks list-clusters --region us-west-2`
  - `aws ecr describe-repositories --region us-west-2`


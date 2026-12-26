# Terraform AWS Infrastructure

This project provisions baseline AWS infrastructure with Terraform:

- Terraform remote state backend (S3 + DynamoDB lock)
- Network stack (VPC, public/private subnets, IGW, NAT, route tables)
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
- **`module.external_secrets`** — External Secrets Operator, IAM/IRSA, AWS Secrets Manager integration, `ClusterSecretStore` and `ExternalSecret`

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
  SM[(AWS Secrets Manager)]
  subgraph EKS[EKS Cluster]
   JENKINS[Jenkins]
   ARGO[Argo CD]
   APP[Django App]
   MON[Prometheus + Grafana + metrics-server]
   ESO[External Secrets Operator]
   KS[(Kubernetes Secret)]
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
 SM --> ESO
 ESO --> KS
 KS --> APP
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
- **`modules/external_secrets`**
  - ESO Helm release and CRDs
  - IAM policy and IRSA role for AWS Secrets Manager access
  - `ClusterSecretStore/aws-secrets-manager`
  - `ExternalSecret/django-app-secret` in namespace `default`

## Requirements

- Terraform `>= 1.6`
- AWS CLI configured (`aws configure`)
- `kubectl` and Helm
- Permissions to create S3, DynamoDB, VPC, ECR, EKS, IAM, RDS and Secrets Manager resources

## Required Terraform variables

Before running `terraform plan` or `terraform apply` without interactive prompts, provide the required credentials via `TF_VAR_*`, a local untracked `terraform.tfvars`, or `-var` flags:

- `jenkins_admin_user` — Jenkins admin username
- `jenkins_admin_password` — Jenkins admin password (sensitive)
- `github_username` — GitHub username used by Jenkins/GitOps automation
- `github_token` — GitHub personal access token with repo access (sensitive)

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
- DB mode: `use_aurora = false` (standard RDS `myapp-db`)
- DB instance class: `db.t3.micro`
- GitOps branch: `final-project`

## Helm chart (Django)

The repository includes `charts/django-app`:

- `Deployment` (ECR image + `envFrom` with `ConfigMap`)
- `Service` of type `LoadBalancer`
- `HPA` (min `2`, max `6`, CPU `70%`)
- `ConfigMap` for non-sensitive environment variables
- `Secret` for sensitive values (normally synchronized from AWS by ESO)

Basic commands:

1. `helm lint ./charts/django-app`
2. `helm upgrade --install django-app ./charts/django-app`

### Secrets setup (recommended AWS mode + two alternatives)

**The current deployment uses `module.external_secrets` with AWS Secrets Manager.** It reads the AWS-managed RDS master password and the Django secret key, then synchronizes `POSTGRES_PASSWORD` and `DJANGO_SECRET_KEY` into the Kubernetes Secret `django-app-secret`. ESO uses IAM Roles for Service Accounts (IRSA), avoiding static AWS credentials in pods.

**Recommended mode: AWS Secrets Manager + External Secrets Operator**

Create the Django key in AWS Secrets Manager using Git Bash:

```bash
export AWS_REGION="us-west-2"
export DJANGO_SECRET_NAME="myapp/django-secret-key"
DJANGO_KEY=$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')

aws secretsmanager create-secret \
  --name "$DJANGO_SECRET_NAME" \
  --region "$AWS_REGION" \
  --secret-string "{\"DJANGO_SECRET_KEY\":\"${DJANGO_KEY}\"}" \
  --no-cli-pager
unset DJANGO_KEY
```

If `myapp/django-secret-key` already exists, **do not run `create-secret` again**. Instead, edit its value in AWS Console → Secrets Manager → `myapp/django-secret-key` → Retrieve secret value → Edit, or run `aws secretsmanager put-secret-value` with the same JSON structure and a newly generated key. Never publish or commit the key. The `DJANGO_SECRET_KEY` JSON field must not be empty.

The RDS password is managed by AWS when `manage_master_user_password = true`. Its secret ARN is available with:

```bash
terraform output -raw db_master_secret_arn
```

The ESO Terraform module maps the RDS JSON property `password` to `POSTGRES_PASSWORD`, and the Django JSON property `DJANGO_SECRET_KEY` to `DJANGO_SECRET_KEY`. Both secrets must exist before the full Terraform apply.

Keep these values in `charts/django-app/values.yaml`:

```yaml
secrets:
  create: false
  existingSecret: "django-app-secret"
```

This tells Helm to use the existing Kubernetes Secret created by ESO instead of creating another Secret. Verify:

```bash
kubectl get pods -n external-secrets
kubectl get clustersecretstore
kubectl get externalsecret -A
kubectl describe secret django-app-secret -n default
```

`ClusterSecretStore` should be Ready; `ExternalSecret` should report `SecretSynced`/Ready; both Secret fields should have nonzero byte counts. ESO refreshes the values according to its configured `refreshInterval` (`1h`). To force an earlier refresh:

```bash
kubectl annotate externalsecret django-app-secret -n default \
  force-sync="$(date +%s)" --overwrite
```

If the Deployment consumes secrets through environment variables, restart it after a changed value has synchronized:

```bash
kubectl rollout restart deployment/example-app-django -n default
```

**Alternative 1: Existing Secret mode (`secrets.create: false`)**

If not using ESO, create the Kubernetes Secret manually before Helm deployment:

```bash
kubectl create secret generic django-app-secret --namespace default \
  --from-literal=POSTGRES_PASSWORD='<your_password>' \
  --from-literal=DJANGO_SECRET_KEY='<your_secret_key>'
```

Keep `secrets.existingSecret: "django-app-secret"` in `charts/django-app/values.yaml`.

**Alternative 2: Chart-managed Secret mode (`secrets.create: true`)**

If not using ESO, the chart can create a Secret:

```bash
helm upgrade --install my-django ./charts/django-app \
  --set-string secrets.create=true \
  --set-string secrets.POSTGRES_PASSWORD='<your_password>' \
  --set-string secrets.DJANGO_SECRET_KEY='<your_secret_key>'
```

If you use another Secret name (for example `example-app-django-secrets`), set the same value in `secrets.existingSecret` and any Deployment references.

**Do not use multiple methods to manage the same Secret at once.** Manual and Helm CLI secrets may be exposed through shell history or Helm release metadata; prefer AWS Secrets Manager for this project.

## Push Docker image to ECR

1. Get the ECR repository URL:
   - `terraform output -raw aws_ecr_repository_url`
2. Log in to ECR with AWS CLI:
   - `aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin <ACCOUNT_ID>.dkr.ecr.us-west-2.amazonaws.com`
3. Tag and push the image:
   - `docker tag django-app:latest <ECR_REPOSITORY_URL>:v1`
   - `docker push <ECR_REPOSITORY_URL>:v1`
4. Set Helm values in `charts/django-app/values.yaml`:
   - `image.repository`: `<ECR_REPOSITORY_URL>` (without `:tag`)
   - `image.tag`: fixed version tag, e.g. `v1`

Example:

- `image.repository: 099731417120.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr`
- `image.tag: v1`

## Verify the result

1. Connect `kubectl` to EKS:
   - `aws eks update-kubeconfig --region us-west-2 --name eks-cluster-demo`
2. Check resources:
   - `kubectl get svc,hpa,pods`
3. Get the LoadBalancer address:
   - check `EXTERNAL-IP` in `kubectl get svc`
   - or `kubectl get svc django-app-django -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'`

> LoadBalancer provisioning may take a few minutes. Add the actual hostname to `DJANGO_ALLOWED_HOSTS` without `http://` or `https://`.

## Service exposure mode (LoadBalancer vs ClusterIP)

For cost and security reasons, some services were switched from `LoadBalancer` (AWS ELB) to `ClusterIP`.

- `LoadBalancer`: external endpoint (`EXTERNAL-IP`/hostname).
- `ClusterIP`: internal only; use `kubectl port-forward` or ingress.

Quick checks:

- `kubectl get svc -A`
- If `EXTERNAL-IP` is empty and type is `ClusterIP`, this is expected.

Examples:

- Jenkins: `kubectl port-forward svc/jenkins -n jenkins 8080:8080`
- kubectl `port-forward svc/argocd-server 8081:443 -n argocd`
- Django: `kubectl port-forward svc/example-app-django -n default 8000:80`

## Important backend note (bootstrap)
The remote backend is configured in `backend.tf`, while the S3 bucket and DynamoDB lock table are created by this same project. For a new environment:

1. Temporarily comment out `terraform { backend "s3" ... }` in `backend.tf` (or run `terraform init -reconfigure` after removing stale `.terraform` state if switching backends).
2. Temporarily comment out `eso_role_arn`, `django_external_secret_name`, and `django_secret_arn` in `outputs.tf` if `module.external_secrets` is not created yet.
3. Create backend resources: `terraform apply -target=module.s3_backend`.
4. Restore the `backend "s3"` block in `backend.tf` and migrate state: `terraform init -migrate-state`.
5. Uncomment the `external_secrets` outputs in `outputs.tf` once `module.external_secrets` is enabled and applied.
6. Continue with the staged deployment below.

## Quick start

1. Initialize: `terraform init`
2. Format and validate: `terraform fmt -recursive`, `terraform validate`
3. Follow **How to apply Terraform** below for the correct order.

## Hide DB password

Do not hardcode the DB password in `main.tf`.

The RDS module uses AWS-managed password storage:

- `manage_master_user_password = true`
- Password is stored in AWS Secrets Manager
- Terraform outputs the secret ARN (sensitive), not plaintext

Options:

1. Recommended: keep AWS-managed password mode enabled.
2. Optional fallback: set `manage_master_user_password = false`, then pass `TF_VAR_db_password` or an untracked local `terraform.tfvars` (the password may appear in Terraform state).

Get the ARN after apply: `terraform output -raw db_master_secret_arn`.

## How to apply Terraform

For a first deployment, the infrastructure must exist before ESO custom resources can be created.

1. Initialize and validate:

```bash
terraform init
terraform validate
```

2. Create the VPC, ECR, EKS and RDS first:

```bash
terraform apply \
  -target=module.vpc \
  -target=module.ecr \
  -target=module.eks \
  -target=module.rds
```

3. Connect to EKS and create the Django key in AWS Secrets Manager (see the recommended secrets setup above):

```bash
aws eks update-kubeconfig --region us-west-2 --name eks-cluster-demo
```

4. Install the ESO Helm release and CRDs:

```bash
terraform apply -target='module.external_secrets.helm_release.external_secrets'
```

5. Check the CRDs:

```bash
kubectl get crd clustersecretstores.external-secrets.io
kubectl get crd externalsecrets.external-secrets.io
kubectl get crd clustersecretstores.external-secrets.io -o jsonpath='{.spec.versions[*].name}'
```

6. Apply the rest of the configuration:

```bash
terraform plan
terraform apply
```

7. Verify synchronization:

```bash
kubectl get clustersecretstore
kubectl get externalsecret -A
kubectl describe secret django-app-secret -n default
```

> `-target` is used only to bootstrap dependencies. The final unrestricted `terraform apply` is required. If `kubernetes_manifest` cannot discover a CRD even though `kubectl` sees it, verify the Terraform Kubernetes provider is connected to the correct cluster.

## How to verify Jenkins job

1. Get Jenkins endpoint:
   - `kubectl get svc -n jenkins`
   - `kubectl get svc jenkins -n jenkins`
   - `kubectl get svc jenkins -n jenkins -o wide`
   - `kubectl port-forward svc/jenkins -n jenkins 8080:8080`, then open `http://localhost:8080`.
2. Log in to Jenkins (credentials from Jenkins values/secrets setup).
3. Open the pipeline job (for example `goit-django-docker`).
4. Run **Build Now**.
5. Verify checkout, Kaniko build, ECR push, image-tag update in GitOps `values.yaml`, and commit to `final-project`.
6. Confirm the new image tag in ECR and the Git commit.

## Monitoring: Prometheus and Grafana

This project uses `kube-prometheus-stack` (Prometheus Operator, Prometheus, Alertmanager, Grafana). `metrics-server` supplies HPA metrics.

- Prometheus collects Kubernetes metrics.
- Grafana provides dashboards.
- Alertmanager handles alert routing when configured.

Install/verify:

```bash
terraform apply
helm list -n monitoring
kubectl get pods -n monitoring
kubectl get apiservice v1beta1.metrics.k8s.io
kubectl top nodes
```

Grafana:

```bash
kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80
```

Open `http://localhost:3000`, username `admin`. Retrieve the password locally:

```bash
kubectl get secret --namespace monitoring monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 --decode
```

Prometheus:

```bash
kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-prometheus 9090:9090
```

Open `http://localhost:9090`. Service names are prefixed by the Terraform-managed Helm release name `monitoring`.

## CI/CD scheme

```mermaid
flowchart LR
 DEV[Developer]
 GIT[(Git repository: app source + Helm values)]
 JENKINS[Jenkins Pipeline]
 KANIKO[Kaniko build pod]
 ECR[(Amazon ECR)]
 GITOPS[GitOps commit: image tag]
 ARGO[Argo CD]
 EKS[(EKS cluster)]
 APP[Django Deployment/Service]
 DEV -->|push code| GIT
 GIT -->|webhook/poll| JENKINS
 JENKINS -->|run build| KANIKO
 KANIKO -->|push image| ECR
 JENKINS -->|update tag| GITOPS
 GITOPS -->|push| GIT
 GIT -->|watch targetRevision| ARGO
 ARGO -->|sync| EKS
 EKS --> APP
 APP -->|pull image| ECR
```

Pipeline flow:

1. Developer pushes code to Git.
2. Jenkins starts Kaniko build.
3. Kaniko builds and pushes image to ECR.
4. Jenkins updates the image tag in GitOps `values.yaml` and commits to `final-project`.
5. Argo CD detects the Git change and syncs the application to EKS.
6. Kubernetes pulls the new image and rolls out pods.

## How to see result in Argo CD

1. `kubectl get applications.argoproj.io -n argocd`
2. Install/update Argo CD Applications chart if needed:
   - `helm upgrade --install argo-cd-apps modules/argo_cd/charts -n argocd -f modules/argo_cd/values.yaml`
   - Ensure `targetRevision` in `modules/argo_cd/charts/values.yaml` is `final-project`.
3. Find Argo CD service: `kubectl get svc -n argocd`.
   - If LoadBalancer, open its external hostname.
   - If ClusterIP, use `kubectl port-forward svc/argocd-server 8081:443 -n argocd`, then open `https://localhost:8081`.
4. Get admin password locally:
   - `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 --decode`
   - Username: `admin`.
5. Check **Sync Status = Synced** and **Health = Healthy**.
6. If needed: `argocd app sync example-app`.
7. Verify: `kubectl get deploy,svc,pods -n <app-namespace>`.

## RDS module: structure and usage

Files:

- `modules/rds/shared.tf` — subnet group and security group
- `modules/rds/rds.tf` — standard RDS and parameter group
- `modules/rds/aurora.tf` — Aurora cluster, writer, readers, parameter group
- `modules/rds/variables.tf` — inputs
- `modules/rds/outputs.tf` — outputs

Example:

```hcl
module "rds" {
  source = "./modules/rds"

  name = "myapp-db"
  use_aurora = false
  instance_class = "db.t3.micro"
  engine = "postgres"
  engine_version = "17.7"
  multi_az = false

  db_name = "myapp"
  username = "postgres"
  manage_master_user_password = true

  subnet_private_ids = module.vpc.private_subnets
  subnet_public_ids = module.vpc.public_subnets
  publicly_accessible = true
  vpc_id = module.vpc.vpc_id

  parameters = {
    max_connections = "200"
    log_statement = "ddl"
    work_mem = "4096"
  }
}
```

### RDS module variables

- `name` — DB resource base name.
- `use_aurora` — `true` for Aurora, `false` for standard RDS.
- `engine`, `engine_version` — standard RDS engine and version.
- `engine_cluster`, `engine_version_cluster` — Aurora engine and version.
- `instance_class` — compute size.
- `allocated_storage` — standard RDS storage (GiB).
- `aurora_instance_count` — writer + readers, minimum 1.
- `db_name`, `username` — database name and master username.
- `password` — optional manual password.
- `manage_master_user_password` — AWS-managed password toggle.
- `subnet_private_ids`, `subnet_public_ids` — subnet lists.
- `publicly_accessible` — subnet group/public exposure.
- `vpc_id` — VPC for security group.
- `multi_az` — standard RDS Multi-AZ.
- `backup_retention_period` — backup days.
- `parameters` — parameter map.
- `parameter_group_family_rds`, `parameter_group_family_aurora` — parameter families.
- `tags` — common tags.

### How to change DB type, engine, instance class

Edit `module "rds"` in `main.tf`:

1. Change `use_aurora` to select Aurora or standard RDS.
2. Update `engine`/`engine_version` or `engine_cluster`/`engine_version_cluster`.
3. Update `instance_class` (e.g. `db.t3.micro` → `db.t3.small`).
4. Set `multi_az = true/false` for standard RDS.
5. Review `terraform plan`, then run `terraform apply`.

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
- `db_port`
- `db_name`
- `eso_role_arn` (sensitive)
- `django_external_secret_name`
- `django_secret_arn` (sensitive)

## Free Tier note

This setup is **not Free Tier friendly**:

- EKS control plane is billed hourly.
- NAT Gateway is billed hourly + data processing.
- Small `t2.micro`/`t3.micro` nodes may not support two Django replicas after system pods are scheduled.
- The full stack (EKS + NAT + LoadBalancer) is not free.

## Project structure

- `main.tf` — provider and module calls
- `backend.tf` — S3 remote backend
- `outputs.tf` — root outputs
- `modules/s3-backend` — backend resources
- `modules/vpc` — networking
- `modules/ecr` — ECR
- `modules/eks` — EKS
- `modules/jenkins` — Jenkins via Helm
- `modules/argo_cd` — Argo CD and applications chart
- `modules/monitoring` — Prometheus and Grafana
- `modules/rds` — Aurora/RDS database module
- `modules/external_secrets` — External Secrets Operator + AWS Secrets Manager integration
- `charts/django-app` — Django Helm chart

## Destroy infrastructure

**Order matters.** Keep the S3 backend available while Terraform uses its state. Keep ESO and its CRDs available until its custom resources have been removed.

1. If state is already in S3 and the bucket still exists, **leave `backend "s3"` enabled in `backend.tf`** and reconnect:

```bash
terraform init -reconfigure
```

2. Review planned deletion and back up any needed database data:

```bash
terraform plan -destroy
helm list -A
kubectl get svc -A
```

3. Remove Terraform-managed **Helm releases other than External Secrets Operator** first: Jenkins, Argo CD applications/core, and monitoring. Prefer removing/disabling the corresponding module configuration and running `terraform apply` so Terraform state stays consistent. Remove Argo CD applications before the Argo CD controller. **Do not uninstall `module.external_secrets.helm_release.external_secrets` yet.**
  ```bash
  terraform destroy \
    -target=module.jenkins.helm_release.jenkins \
    -target=module.argo_cd.helm_release.argo_apps \
    -target=module.argo_cd.helm_release.argo_cd \
    -target=module.monitoring
```
4. Remove the Django application and its **LoadBalancer Service** through the Helm/Argo CD owner. Confirm that Kubernetes Services and the AWS load balancer have been deleted before removing EKS or the VPC:

```bash
kubectl get svc -A
```

5. Remove `ExternalSecret` and `ClusterSecretStore` **while ESO and the CRDs still exist**, preferably via Terraform configuration changes followed by `terraform apply`. Then remove the ESO module/Helm release through Terraform. Inspect the plan to avoid deleting CRDs before the custom resources.

6. Destroy remaining resources:

```bash
terraform plan -destroy
terraform destroy
```+

> **Important:** If `module.s3_backend` is in the same state, do not delete the S3 bucket holding the active state during this destroy. Preserve or separately manage the backend until all other resources and state have been safely handled. Do not disable the S3 backend merely to destroy infrastructure.

Additional notes:

- Empty ECR repositories if images prevent deletion.
- RDS/Aurora final snapshots may take longer.
- Verify remaining resources:

```bash
aws eks list-clusters --region us-west-2
aws ecr describe-repositories --region us-west-2
```


provider "aws" {
  region = "us-west-2"
}



# Підключаємо модуль для S3 та DynamoDB
module "s3_backend" {
  source      = "./modules/s3-backend"                 # Шлях до модуля
  bucket_name = "terraform-state-bucket-viktor-001001" # Ім'я S3-бакета
  table_name  = "terraform-locks"                      # Ім'я DynamoDB
}

# Підключаємо модуль для VPC
module "vpc" {
  source             = "./modules/vpc"                               # Шлях до модуля VPC
  vpc_cidr_block     = "10.0.0.0/16"                                 # CIDR блок для VPC
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"] # Публічні підмережі
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"] # Приватні підмережі
  availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]    # Зони доступності
  vpc_name           = "vpc"                                         # Ім'я VPC
}

# Підключаємо модуль ECR
module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "lesson-5-ecr"
  scan_on_push = true
}

module "eks" {
  source        = "./modules/eks"            # Шлях до модуля EKS
  cluster_name  = "eks-cluster-demo"         # Назва кластера
  subnet_ids    = module.vpc.private_subnets # ID приватних підмереж
  instance_type = ["m7i-flex.large"]         # Тип інстансів
  disk_size     = 30                         # Розмір диска нодів у GiB (замість 20)
  desired_size  = 2                          # Бажана кількість нодів
  max_size      = 2                          # Максимальна кількість нодів
  min_size      = 1                          # Мінімальна кількість нодів
}

data "aws_eks_cluster" "eks" {
  name = module.eks.eks_cluster_name
}

data "aws_eks_cluster_auth" "eks" {
  name = module.eks.eks_cluster_name
}

provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.eks.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.eks.certificate_authority[0].data)
    token                  = data.aws_eks_cluster_auth.eks.token
  }
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.eks.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.eks.certificate_authority[0].data)
  token                  = data.aws_eks_cluster_auth.eks.token
}



module "jenkins" {
  source                 = "./modules/jenkins"
  cluster_name           = module.eks.eks_cluster_name
  oidc_provider_arn      = module.eks.oidc_provider_arn
  oidc_provider_url      = module.eks.oidc_provider_url
  jenkins_admin_user     = var.jenkins_admin_user
  jenkins_admin_password = var.jenkins_admin_password
  github_username        = var.github_username
  github_token           = var.github_token
  ecr_registry           = split("/", module.ecr.repository_url)[0]

  providers = {
    helm       = helm,
    kubernetes = kubernetes,
  }

  depends_on = [module.eks]
}

module "argo_cd" {
  source        = "./modules/argo_cd"
  namespace     = "argocd"
  chart_version = "5.46.4"

  depends_on = [module.eks]
}

module "monitoring" {
  source = "./modules/monitoring"

  release_name  = "monitoring"
  namespace     = "monitoring"
  chart_version = "67.8.0"

  depends_on = [module.eks]
}

module "rds" {
  source = "./modules/rds"

  name                  = "myapp-db"
  use_aurora            = false
  aurora_instance_count = 2

  # --- Aurora-only ---
  engine_cluster                = "aurora-postgresql"
  engine_version_cluster        = "15.3"
  parameter_group_family_aurora = "aurora-postgresql15"


  # --- RDS-only ---
  engine                     = "postgres"
  engine_version             = "17.7"
  parameter_group_family_rds = "postgres17"

  # Common
  instance_class              = "db.t3.micro"
  allocated_storage           = 20
  db_name                     = "myapp"
  username                    = "postgres"
  manage_master_user_password = true
  password                    = var.db_password
  subnet_private_ids          = module.vpc.private_subnets
  subnet_public_ids           = module.vpc.public_subnets
  publicly_accessible         = false
  vpc_id                      = module.vpc.vpc_id
  vpc_cidr_block              = "10.0.0.0/16"
  multi_az                    = false
  backup_retention_period     = 1
  parameters = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }

  tags = {
    Environment = "dev"
    Project     = "myapp"
  }
}

module "external_secrets" {
  source = "./modules/external_secrets"

  cluster_name         = module.eks.eks_cluster_name
  aws_region           = var.aws_region # або "us-west-2"
  oidc_provider_arn    = module.eks.oidc_provider_arn
  db_master_secret_arn = module.rds.db_master_secret_arn
  django_secret_name   = "myapp/django-secret-key"
  secret_name          = "django-app-secret"
  target_namespace     = "default"

  depends_on = [
    module.eks,
    module.rds,
  ]
}
# lesson-5 — Terraform AWS Infrastructure

Проект поднимает базовую инфраструктуру в AWS с помощью Terraform:

- backend для состояния Terraform (S3 + DynamoDB lock);
- сеть (VPC, public/private subnets, IGW, NAT, route tables);
- ECR репозиторий для Docker-образов.
- EKS кластер + node group для запуска застосунку.

## Что создается

### Корневой модуль

- `module.s3_backend` — S3 бакет для tfstate и DynamoDB таблица для блокировок.
- `module.vpc` — VPC и сетевые ресурсы.
- `module.ecr` — ECR репозиторий + policy для push/pull в текущем AWS аккаунте.
- `module.eks` — EKS кластер, IAM роли и managed node group.

### Модули

- `modules/s3-backend`
  - `aws_s3_bucket` + versioning + ownership controls
  - `aws_s3_bucket_public_access_block` (повне блокування публічного доступу)
  - `aws_s3_bucket_server_side_encryption_configuration` (SSE-S3, `AES256`)
  - `aws_dynamodb_table` для lock
- `modules/vpc`
  - `aws_vpc`
  - public/private subnets в 3 AZ
  - `aws_internet_gateway`
  - `aws_eip` + `aws_nat_gateway`
  - route tables и associations
- `modules/ecr`
  - `aws_ecr_repository`
  - `aws_ecr_repository_policy`
- `modules/eks`
  - `aws_eks_cluster`
  - `aws_eks_node_group`
  - IAM роли и policy attachments для control plane и worker nodes

## Требования

- Terraform >= 1.4 (рекомендуется актуальная версия)
- AWS CLI настроен (`aws configure`)
- Права на создание: S3, DynamoDB, VPC, ECR, IAM policy documents

## Текущие параметры

- Регион: `us-west-2`
- S3 backend bucket: `terraform-state-bucket-viktor-001001`
- DynamoDB table: `terraform-locks`
- VPC CIDR: `10.0.0.0/16`
- Public subnets: `10.0.1.0/24`, `10.0.2.0/24`, `10.0.3.0/24`
- Private subnets: `10.0.4.0/24`, `10.0.5.0/24`, `10.0.6.0/24`
- ECR: `lesson-5-ecr`
- EKS cluster: `eks-cluster-demo`
- Node instance type: `t3.micro`

## Helm chart (Django)

У репозиторії є чарт [charts/django-app](charts/django-app):

- `Deployment` (image з ECR + `envFrom` із `ConfigMap`)
- `Service` типу `LoadBalancer`
- `HPA` (min `2`, max `6`, CPU `70%`)
- `ConfigMap` для змінних середовища

Базові команди:

1. `helm lint ./charts/django-app`
2. `helm upgrade --install django-app ./charts/django-app`

## Важный момент по backend

В проекте backend S3 уже прописан в [backend.tf](backend.tf), но сам S3 бакет/таблица создаются этим же проектом. Это классическая ситуация bootstrap.

Рабочий порядок:

1. Временно закомментировать блок `terraform { backend "s3" ... }` в [backend.tf](backend.tf), либо запустить `terraform init -backend=false`.
2. Создать backend-ресурсы:
   - `terraform apply -target=module.s3_backend`
3. Вернуть backend-конфиг в [backend.tf](backend.tf).
4. Выполнить миграцию стейта:
   - `terraform init -migrate-state`
5. Дальше обычный цикл:
   - `terraform plan`
   - `terraform apply`

## Быстрый старт

1. Инициализация:
   - `terraform init`
2. Проверка форматирования и валидация:
   - `terraform fmt -recursive`
   - `terraform validate`
3. План:
   - `terraform plan -out tfplan`
4. Применение:
   - `terraform apply tfplan`

## Outputs

- `s3_bucket_name`
- `dynamodb_table_name`
- `aws_ecr_repository_name`
- `aws_ecr_repository_url`
- `eks_cluster_endpoint`
- `eks_cluster_name`
- `eks_node_role_arn`

## Важливо про Free Tier

Це рішення **не є Free Tier friendly**:

- EKS control plane оплачується погодинно (навіть без навантаження).
- NAT Gateway також оплачується погодинно + за трафік.
- На малих інстансах Free Tier (`t2.micro`/`t3.micro`) після запуску системних pod-ів кластера (`kube-system`) ресурсів зазвичай не вистачає, щоб стабільно розмістити `2` репліки Django (як у цьому chart).
- Worker nodes (`t3.micro`) формально можуть входити у free tier лише за окремих умов акаунта, але в сумі з EKS/NAT цей стенд не буде безкоштовним.

## Структура проекта

- [main.tf](main.tf) — провайдер и вызов модулей
- [backend.tf](backend.tf) — remote backend S3
- [outputs.tf](outputs.tf) — выходные значения корня
- [modules/s3-backend](modules/s3-backend) — backend ресурсы
- [modules/vpc](modules/vpc) — сеть
- [modules/ecr](modules/ecr) — ECR
- [modules/eks](modules/eks) — EKS
- [charts/django-app](charts/django-app) — Helm chart для Django

## Удаление инфраструктуры

- `terraform destroy`

Перед `destroy` убедитесь, что в ECR нет образов и S3 бакет не содержит объектов/версий, иначе удаление может завершиться ошибкой.

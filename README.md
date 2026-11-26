# lesson-5 — Terraform AWS Infrastructure

Проект поднимает базовую инфраструктуру в AWS с помощью Terraform:

- backend для состояния Terraform (S3 + DynamoDB lock);
- сеть (VPC, public/private subnets, IGW, NAT, route tables);
- ECR репозиторий для Docker-образов.

## Что создается

### Корневой модуль

- `module.s3_backend` — S3 бакет для tfstate и DynamoDB таблица для блокировок.
- `module.vpc` — VPC и сетевые ресурсы.
- `module.ecr` — ECR репозиторий + policy для push/pull в текущем AWS аккаунте.

### Модули

- `modules/s3-backend`
  - `aws_s3_bucket` + versioning + ownership controls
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

Сейчас в корневом [outputs.tf](outputs.tf) объявлены:

- `s3_bucket_name`
- `dynamodb_table_name`
- `aws_ecr_repository_name` (см. замечание ниже)

## Известные замечания

1. В [outputs.tf](outputs.tf) используется ссылка `module.ecr_repository.repository_name`, но в [main.tf](main.tf) модуль называется `ecr`, а в модуле [modules/ecr/outputs.tf](modules/ecr/outputs.tf) экспортируется `repository_url`.
   - Корректнее использовать `module.ecr.repository_url`.

2. Теги `Environment` в [modules/s3-backend/s3.tf](modules/s3-backend/s3.tf) и [modules/s3-backend/dynamodb.tf](modules/s3-backend/dynamodb.tf) стоят как `lesson-4`.

## Структура проекта

- [main.tf](main.tf) — провайдер и вызов модулей
- [backend.tf](backend.tf) — remote backend S3
- [outputs.tf](outputs.tf) — выходные значения корня
- [modules/s3-backend](modules/s3-backend) — backend ресурсы
- [modules/vpc](modules/vpc) — сеть
- [modules/ecr](modules/ecr) — ECR

## Удаление инфраструктуры

- `terraform destroy`

Перед `destroy` убедитесь, что в ECR нет образов и S3 бакет не содержит объектов/версий, иначе удаление может завершиться ошибкой.

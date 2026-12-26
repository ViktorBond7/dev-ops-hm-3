data "aws_secretsmanager_secret" "django_secret_key" {
  name = var.django_secret_name
}

data "aws_iam_policy_document" "eso_secrets_read" {
  statement {
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [
      var.db_master_secret_arn,
      data.aws_secretsmanager_secret.django_secret_key.arn,
    ]
  }
}

resource "aws_iam_policy" "eso_secrets_read" {
  name   = "${var.cluster_name}-eso-secrets-read"
  policy = data.aws_iam_policy_document.eso_secrets_read.json
}

module "eso_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "${var.cluster_name}-eso-role"

  oidc_providers = {
    main = {
      provider_arn               = var.oidc_provider_arn
      namespace_service_accounts = ["external-secrets:external-secrets"]
    }
  }

  role_policy_arns = {
    secrets_read = aws_iam_policy.eso_secrets_read.arn
  }
}

resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  namespace        = "external-secrets"
  create_namespace = true
  wait             = true

  values = [
    yamlencode({
      installCRDs = true
      serviceAccount = {
        annotations = {
          "eks.amazonaws.com/role-arn" = module.eso_irsa.iam_role_arn
        }
      }
    })
  ]
}

resource "kubernetes_manifest" "aws_secrets_manager_store" {
  depends_on = [helm_release.external_secrets]

  manifest = {
    apiVersion = "external-secrets.io/v1"
    kind       = "ClusterSecretStore"
    metadata = {
      name = "aws-secrets-manager"
    }
    spec = {
      provider = {
        aws = {
          service = "SecretsManager"
          region  = var.aws_region
          auth = {
            jwt = {
              serviceAccountRef = {
                name      = "external-secrets"
                namespace = "external-secrets"
              }
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_manifest" "django_app_external_secret" {
  depends_on = [kubernetes_manifest.aws_secrets_manager_store]

  manifest = {
    apiVersion = "external-secrets.io/v1"
    kind       = "ExternalSecret"
    metadata = {
      name      = var.secret_name
      namespace = var.target_namespace
    }
    spec = {
      refreshInterval = "1h"
      secretStoreRef = {
        name = "aws-secrets-manager"
        kind = "ClusterSecretStore"
      }
      target = {
        name           = var.secret_name
        creationPolicy = "Owner"
      }
      data = [
        {
          secretKey = "POSTGRES_PASSWORD"
          remoteRef = {
            key      = var.db_master_secret_arn
            property = "password"
          }
        },
        {
          secretKey = "DJANGO_SECRET_KEY"
          remoteRef = {
            key      = data.aws_secretsmanager_secret.django_secret_key.arn
            property = "DJANGO_SECRET_KEY"
          }
        },
      ]
    }
  }
}
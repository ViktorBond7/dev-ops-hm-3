resource "aws_ecr_repository" "my_ecr_repository" {
  name                 = var.ecr_name
  image_tag_mutability = "MUTABLE"
  force_delete = true

  image_scanning_configuration {
    scan_on_push = var.scan_on_push
  }
    tags = {
        Name        = var.ecr_name
        Environment = "lesson-5"
    }
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "ecr" {
  statement {
    sid    = "AllowPushPull"
    effect = "Allow"

    principals {
      type = "AWS"

      identifiers = [
        "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      ]
    }

    actions = [
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
      "ecr:BatchCheckLayerAvailability",
      "ecr:PutImage",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeRepositories",
      "ecr:ListImages"
    ]
  }
}

resource "aws_ecr_repository_policy" "ecr" {
  repository = aws_ecr_repository.my_ecr_repository.name
  policy     = data.aws_iam_policy_document.ecr.json
}



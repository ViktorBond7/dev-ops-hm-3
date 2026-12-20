pipeline {
  agent {
    kubernetes {
      yaml """
apiVersion: v1
kind: Pod
metadata:
  labels:
    some-label: jenkins-kaniko
spec:
  serviceAccountName: jenkins-sa
  containers:
    - name: kaniko
      image: gcr.io/kaniko-project/executor:v1.16.0-debug
      imagePullPolicy: Always
      command:
        - sleep
      args:
        - 99d
"""
    }
  }

  environment {
    ECR_REGISTRY = "099731417120.dkr.ecr.us-west-2.amazonaws.com"
    IMAGE_NAME = "lesson-5-ecr"
    IMAGE_TAG = "v${BUILD_NUMBER}"
  }

  stages {
    stage('Build & Push Docker Image') {
      steps {
        container('kaniko') {
          sh '''
            /kaniko/executor \\
              --context "$(pwd)/django-docker-app/app" \\
              --dockerfile "$(pwd)/django-docker-app/app/Dockerfile" \\
              --destination="${ECR_REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}" \\
              --cache=true \\
              --insecure \\
              --skip-tls-verify
          '''
        }
      }
    }

    stage('Update values.yaml in GitOps repo') {
      steps {
        container('jnlp') {
          withCredentials([usernamePassword(
            credentialsId: 'github-token',
            usernameVariable: 'GIT_USER',
            passwordVariable: 'GIT_PASS'
          )]) {
            withEnv([
              "NEW_TAG=${env.IMAGE_TAG}",
              "GITOPS_BRANCH=final-project",
              "VALUES_FILE=charts/django-app/values.yaml"
            ]) {
              sh '''
                set -e
                git config --global user.name "Jenkins CI"
                git config --global user.email "jenkins@example.com"

                rm -rf gitops-repo
                git clone -b "$GITOPS_BRANCH" "https://${GIT_USER}:${GIT_PASS}@github.com/ViktorBond7/dev-ops-hm-3.git" gitops-repo
                cd gitops-repo

                sed -i "s/tag: .*/tag: ${NEW_TAG}/" "$VALUES_FILE"

                echo "Updated values.yaml:"
                cat "$VALUES_FILE"

                git add "$VALUES_FILE"
                if ! git diff --staged --quiet; then
                  git commit -m "Update image tag to ${NEW_TAG}"
                  git push origin "$GITOPS_BRANCH"
                else
                  echo "Tag is already ${NEW_TAG}, nothing to push"
                fi
              '''
            }
          }
        }
      }
    }
  }
}

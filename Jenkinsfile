pipeline {
  agent any

  options {
    skipDefaultCheckout()
  }

  environment {
    AWS_REGION   = 'us-east-2'
    CLUSTER_NAME = 'tc2-eks'
    ECR_REPO     = '451782721842.dkr.ecr.us-east-2.amazonaws.com/hello-app'
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm
        script {
          env.IMAGE_TAG = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
        }
        echo "Building image tag ${env.IMAGE_TAG}"
      }
    }

    stage('Build Image') {
      steps {
        sh 'docker build -t $ECR_REPO:$IMAGE_TAG app/'
      }
    }

    stage('ECR Login') {
      steps {
        sh 'aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin ${ECR_REPO%/*}'
      }
    }

    stage('Push Image') {
      steps {
        sh 'docker push $ECR_REPO:$IMAGE_TAG'
      }
    }

    stage('Deploy to EKS') {
      steps {
        sh '''
          aws eks update-kubeconfig --region $AWS_REGION --name $CLUSTER_NAME
          helm upgrade --install hello helm/hello --set image.tag=$IMAGE_TAG --wait --timeout 5m
          kubectl rollout status deployment/hello --timeout=180s
        '''
      }
    }
  }
}

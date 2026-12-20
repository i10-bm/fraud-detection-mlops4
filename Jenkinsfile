pipeline {
    agent any

    environment {
        IMAGE_NAME = "fraud-detection-mlops"
        IMAGE_TAG  = "latest"
        PATH       = "C:/Program Files/Docker/Docker/resources/bin;${env.PATH}"
    }

    stages {
        stage('Checkout') {
            steps {
                echo 'Checking out source code...'
                checkout scm
            }
        }

        stage('Setup & Test') {
            steps {
                echo 'Running pytest unit tests...'
                powershell '''
                    if (-Not (Test-Path "venv")) {
                        python -m venv venv
                    }
                    ./venv/Scripts/Activate.ps1
                    pip install -r requirements.txt
                    python model/train.py
                    python -m pytest -v
                '''
            }
        }

        stage('Build Docker Image') {
            steps {
                echo 'Building Docker container...'
                powershell "docker build -t ${IMAGE_NAME}:${IMAGE_TAG} ."
            }
        }

        stage('Deploy to Kubernetes') {
            steps {
                echo 'Deploying to Kubernetes cluster...'
                powershell '''
                    kubectl apply -f k8s/deployment.yaml
                    kubectl apply -f k8s/service.yaml
                    kubectl get pods
                '''
            }
        }
    }

    post {
        success {
            echo 'Pipeline succeeded! Fraud Detection API is tested, built, and deployed.'
        }
        failure {
            echo 'Pipeline failed. Check the stage logs above.'
        }
    }
}
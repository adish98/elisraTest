// Job 2: take the default nginx image, modify it into a reverse proxy for the Flask container
// (proxy_pass + source-IP headers), validate the rendered config and push the image to Docker Hub.
pipeline {
    agent any
    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    environment {
        IMAGE      = "${env.DOCKERHUB_USERNAME}/elisra-nginx-proxy"
        BASE_IMAGE = 'nginx:stable-alpine'
    }
    stages {
        stage('Preflight') {
            steps {
                sh 'test -n "$DOCKERHUB_USERNAME" || { echo "DOCKERHUB_USERNAME is empty - check jenkins/.env"; exit 1; }'
            }
        }
        stage('Default config -> proxy config') {
            steps {
                // Show exactly what this job changes in the default nginx image.
                sh '''
                    docker pull "$BASE_IMAGE"
                    docker run --rm "$BASE_IMAGE" cat /etc/nginx/conf.d/default.conf > default.conf.orig
                    echo "===== default server block of $BASE_IMAGE  ->  nginx/templates/default.conf.template ====="
                    diff -u default.conf.orig nginx/templates/default.conf.template || true
                '''
            }
        }
        stage('Build image') {
            steps {
                sh 'docker build --build-arg BASE_IMAGE="$BASE_IMAGE" -t "$IMAGE:$BUILD_NUMBER" -t "$IMAGE:latest" nginx'
            }
        }
        stage('Validate config') {
            steps {
                // nginx resolves proxy_pass hosts at start-up, so map flask-app to loopback for this check only.
                sh '''
                    docker run --rm --add-host flask-app:127.0.0.1 "$IMAGE:$BUILD_NUMBER" nginx -T > rendered.txt 2>&1 || { cat rendered.txt; exit 1; }
                    grep -E 'proxy_pass|proxy_set_header|syntax is ok' rendered.txt
                    grep -q 'proxy_pass http://flask-app:5000;' rendered.txt
                    grep -qE 'X-Real-IP +[$]remote_addr;' rendered.txt
                    grep -qE 'X-Forwarded-For +[$]proxy_add_x_forwarded_for;' rendered.txt
                '''
            }
        }
        stage('Push to Docker Hub') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds',
                                                  usernameVariable: 'DOCKERHUB_LOGIN',
                                                  passwordVariable: 'DOCKERHUB_TOKEN')]) {
                    sh '''
                        echo "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_LOGIN" --password-stdin
                        docker push "$IMAGE:$BUILD_NUMBER"
                        docker push "$IMAGE:latest"
                    '''
                }
            }
        }
    }
    post {
        always {
            sh 'docker logout >/dev/null 2>&1 || true'
        }
        success {
            echo "Pushed ${env.IMAGE}:${env.BUILD_NUMBER} and ${env.IMAGE}:latest"
        }
    }
}

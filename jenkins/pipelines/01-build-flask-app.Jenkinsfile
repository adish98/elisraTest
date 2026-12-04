// Job 1: pull the code from GitHub, build the Flask image, smoke-test it and push it to Docker Hub.
pipeline {
    agent any
    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    environment {
        IMAGE = "${env.DOCKERHUB_USERNAME}/elisra-flask-app"
        SMOKE = "flask-smoke-${env.BUILD_NUMBER}"
    }
    stages {
        stage('Preflight') {
            steps {
                sh '''
                    test -n "$DOCKERHUB_USERNAME" || { echo "DOCKERHUB_USERNAME is empty - check jenkins/.env"; exit 1; }
                    docker version --format 'Docker engine {{.Server.Version}}'
                    git log -1 --oneline
                '''
            }
        }
        stage('Build image') {
            steps {
                sh 'docker build -t "$IMAGE:$BUILD_NUMBER" -t "$IMAGE:latest" app'
            }
        }
        stage('Smoke test') {
            steps {
                // The app must answer AND reach the Docker engine through the mounted socket.
                sh '''
                    docker rm -f "$SMOKE" >/dev/null 2>&1 || true
                    docker run -d --name "$SMOKE" -v /var/run/docker.sock:/var/run/docker.sock "$IMAGE:$BUILD_NUMBER"
                    ok=0
                    for i in $(seq 1 30); do
                        if docker exec "$SMOKE" python -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:5000/api/containers', timeout=3).read().decode())"; then
                            ok=1; break
                        fi
                        sleep 1
                    done
                    if [ "$ok" != 1 ]; then docker logs "$SMOKE"; exit 1; fi
                '''
            }
            post {
                always {
                    sh 'docker rm -f "$SMOKE" >/dev/null 2>&1 || true'
                }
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

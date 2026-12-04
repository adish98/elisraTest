pipeline {
    agent any
    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 20, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    environment {
        IMAGE = "${env.DOCKERHUB_USERNAME}/elisra-flask-app"
        COMPONENT = 'app'
    }
    stages {
        stage('Select revision') {
            steps {
                script {
                    if (params.SOURCE_REVISION) {
                        if (!(params.SOURCE_REVISION ==~ /[0-9a-f]{40}/)) { error('Invalid commit SHA') }
                        sh 'git checkout --detach "$SOURCE_REVISION"'
                    }
                    env.REVISION = sh(returnStdout: true, script: 'git rev-parse HEAD').trim()
                    env.IMAGE_TAG = env.REVISION.take(12)
                }
            }
        }
        stage('Lint and unit tests') {
            steps {
                sh 'hadolint app/Dockerfile jenkins/Dockerfile'
                sh 'sh jenkins/ci/test-python.sh'
            }
        }
        stage('Build with SBOM and provenance') {
            steps { sh 'sh jenkins/ci/build-image.sh' }
        }
        stage('Verify image') {
            steps { sh 'sh jenkins/ci/smoke.sh' }
        }
        stage('Scan for fixable High and Critical vulnerabilities') {
            steps { sh 'trivy image --scanners vuln --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed --input artifact' }
        }
        stage('Publish scanned artifact') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-creds',
                    usernameVariable: 'DOCKERHUB_LOGIN', passwordVariable: 'DOCKERHUB_TOKEN')]) {
                    sh 'sh jenkins/ci/publish.sh'
                }
            }
        }
    }
    post {
        always {
            script {
                if (env.IMAGE_TAG) { sh 'if docker image inspect "$IMAGE:$IMAGE_TAG" >/dev/null 2>&1; then docker image rm "$IMAGE:$IMAGE_TAG"; fi' }
            }
            deleteDir()
        }
    }
}

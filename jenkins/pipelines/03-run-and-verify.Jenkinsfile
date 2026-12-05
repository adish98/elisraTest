pipeline {
    agent any
    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 20, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    stages {
        stage('Validate release') {
            steps {
                script {
                    if (!(params.IMAGE_TAG ==~ /[0-9a-f]{40}/)) {
                        error('IMAGE_TAG must be a full 40-character commit SHA')
                    }
                    if (!(params.HOST_PORT ==~ /[0-9]{1,5}/) || params.HOST_PORT.toInteger() < 1 || params.HOST_PORT.toInteger() > 65535) {
                        error('Invalid HOST_PORT')
                    }
                }
                sh 'sh jenkins/ci/run-pair.sh'
            }
        }
        stage('Verify') {
            steps { sh 'sh jenkins/ci/verify.sh' }
        }
    }
    post {
        always {
            archiveArtifacts artifacts: 'response.json', allowEmptyArchive: true
            script { if (params.CLEANUP && fileExists('.pair-started')) { sh 'sh jenkins/ci/cleanup-pair.sh' } }
            deleteDir()
        }
    }
}

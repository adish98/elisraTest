pipeline {
    agent none
    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    stages {
        stage('Select commit') {
            agent any
            steps {
                script { env.REVISION = sh(returnStdout: true, script: 'git rev-parse HEAD').trim() }
                deleteDir()
            }
        }
        stage('Build both images') {
            parallel {
                stage('Flask') {
                    steps {
                        build job: '01-build-flask-app', parameters: [string(name: 'SOURCE_REVISION', value: env.REVISION)]
                    }
                }
                stage('nginx') {
                    steps {
                        build job: '02-build-nginx-proxy', parameters: [string(name: 'SOURCE_REVISION', value: env.REVISION)]
                    }
                }
            }
        }
        stage('Verify pair') {
            steps {
                build job: '03-run-and-verify', parameters: [
                    string(name: 'IMAGE_TAG', value: env.REVISION)
                ]
            }
        }
    }
}

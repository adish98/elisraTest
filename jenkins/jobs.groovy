// jenkins/jobs.groovy - Job DSL script, executed by "seed-job". Creates the assignment's pipeline jobs.
// GITHUB_REPO_URL and GITHUB_BRANCH come from the Jenkins global environment (jenkins/casc.yaml).

def repoUrl    = binding.variables.get('GITHUB_REPO_URL') ?: 'https://github.com/CHANGE_ME/CHANGE_ME.git'
def repoBranch = binding.variables.get('GITHUB_BRANCH') ?: 'main'

def pipelines = [
    [name: 'release', file: 'jenkins/pipelines/release.Jenkinsfile',
     desc: 'Build both images from one commit and verify the pair after both pass.'],
    [name: '01-build-flask-app',
     file: 'jenkins/pipelines/01-build-flask-app.Jenkinsfile',
     desc: 'Job 1: pulls the code from GitHub, builds the Flask "running containers" image and pushes it to Docker Hub.'],
    [name: '02-build-nginx-proxy',
     file: 'jenkins/pipelines/02-build-nginx-proxy.Jenkinsfile',
     desc: 'Job 2: takes the default nginx image, modifies it into a reverse proxy (proxy_pass to the Flask container + source-IP headers) and pushes it to Docker Hub.'],
    [name: '03-run-and-verify',
     file: 'jenkins/pipelines/03-run-and-verify.Jenkinsfile',
     desc: 'Job 3: runs both containers, publishes nginx on 127.0.0.1 only, sends a request through it and verifies the answer.'],
]

pipelines.each { p ->
    pipelineJob(p.name) {
        description(p.desc)
        if (p.name == '03-run-and-verify') {
            parameters {
                stringParam('IMAGE_TAG', '', 'Required 12-character commit tag shared by both images')
                stringParam('HOST_PORT', '8090', 'Port on 127.0.0.1 of the Jenkins/Docker machine that nginx is published on')
                booleanParam('CLEANUP', false, 'Remove the containers when the job ends (default: leave them running)')
            }
        }
        if (p.name.startsWith('01-') || p.name.startsWith('02-')) {
            parameters { stringParam('SOURCE_REVISION', '', 'Optional full commit SHA supplied by release') }
        }
        definition {
            cpsScm {
                scm {
                    git {
                        remote {
                            url(repoUrl)
                        }
                        branch("*/${repoBranch}")
                    }
                }
                scriptPath(p.file)
                lightweight(true)
            }
        }
    }
}

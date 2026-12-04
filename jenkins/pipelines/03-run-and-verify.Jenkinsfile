// Job 3: run both containers, publish nginx on 127.0.0.1 of this machine only,
// send a request through nginx and verify the answer.
pipeline {
    agent any
    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    // IMAGE_TAG, HOST_PORT and CLEANUP are job parameters defined in jenkins/jobs.groovy.
    environment {
        APP_IMAGE   = "${env.DOCKERHUB_USERNAME}/elisra-flask-app:${params.IMAGE_TAG}"
        PROXY_IMAGE = "${env.DOCKERHUB_USERNAME}/elisra-nginx-proxy:${params.IMAGE_TAG}"
        NET         = 'elisra-net'
        CURL_IMAGE  = 'curlimages/curl:8.11.1'
    }
    stages {
        stage('Pull images from Docker Hub') {
            steps {
                sh '''
                    test -n "$DOCKERHUB_USERNAME" || { echo "DOCKERHUB_USERNAME is empty - check jenkins/.env"; exit 1; }
                    docker pull "$APP_IMAGE"
                    docker pull "$PROXY_IMAGE"
                    docker pull "$CURL_IMAGE"
                '''
            }
        }
        stage('Run containers') {
            steps {
                sh '''
                    # remove what a previous run left behind
                    docker rm -f nginx-proxy flask-app >/dev/null 2>&1 || true
                    docker network rm "$NET" >/dev/null 2>&1 || true
                    docker network create "$NET"

                    # Flask app: no published port - reachable only through nginx on the private network
                    docker run -d --name flask-app --network "$NET" \
                        -v /var/run/docker.sock:/var/run/docker.sock "$APP_IMAGE"

                    # nginx: published on the loopback interface (127.0.0.1) of this machine ONLY
                    docker run -d --name nginx-proxy --network "$NET" \
                        -p "127.0.0.1:$HOST_PORT:80" "$PROXY_IMAGE"

                    docker ps --filter name=flask-app --filter name=nginx-proxy
                '''
            }
        }
        stage('Verify') {
            steps {
                sh '''
                    URL="http://127.0.0.1:$HOST_PORT/"
                    ok=0
                    for i in $(seq 1 30); do
                        # a) Jenkins runs directly on the Docker host
                        if curl -fsS --max-time 5 -o response.json "$URL" 2>/dev/null; then
                            echo "Request sent from the Jenkins process itself"; ok=1; break
                        fi
                        # b) Jenkins runs in a container that drives the host's Docker engine:
                        #    send the request from the Docker host's own network namespace
                        if docker run --rm --network host "$CURL_IMAGE" -fsS --max-time 5 "$URL" > response.json 2>/dev/null; then
                            echo "Request sent from the Docker host network namespace"; ok=1; break
                        fi
                        sleep 2
                    done
                    if [ "$ok" != 1 ]; then
                        echo "No answer from $URL"; docker logs nginx-proxy; docker logs flask-app; exit 1
                    fi
                    echo "----- response -----"
                    jq . response.json

                    # 1) nginx is published on 127.0.0.1 only
                    BINDINGS="$(docker port nginx-proxy 80/tcp)"
                    echo "nginx port bindings: $BINDINGS"
                    echo "$BINDINGS" | grep -q '^127[.]0[.]0[.]1:'
                    test -z "$(echo "$BINDINGS" | grep -v '^127[.]0[.]0[.]1:')"

                    # 2) nginx injected the source IP into the request headers
                    jq -e '.request.x_real_ip | length > 0' response.json
                    jq -e '.request.x_forwarded_for | length > 0' response.json

                    # 3) Flask reached the Docker engine and listed both running containers
                    jq -e 'any(.containers[]; .name == "flask-app") and any(.containers[]; .name == "nginx-proxy")' response.json

                    echo "VERIFIED: the request went through nginx (127.0.0.1:$HOST_PORT) to the Flask app"
                '''
            }
        }
    }
    post {
        always {
            archiveArtifacts artifacts: 'response.json', allowEmptyArchive: true
            script {
                if (params.CLEANUP) {
                    sh 'docker rm -f nginx-proxy flask-app >/dev/null 2>&1 || true; docker network rm "$NET" >/dev/null 2>&1 || true'
                }
            }
        }
    }
}

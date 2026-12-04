# DevOps Home Assignment: Jenkins, Docker and Kubernetes (KEDA)

The assignment needs a **Jenkins Groovy file that creates jobs**. Use the [Job DSL plugin](https://plugins.jenkins.io/job-dsl/) for it.

---

## 1. Pipeline job: Flask application image

The Jenkins Groovy (Job DSL) file creates a **pipeline job** that:

- Pulls the code from **your GitHub repository**.
- Builds a **Docker image** and **pushes it to Docker Hub**.

The image is a simple **Python Flask web application** that talks to the **local Docker engine** and returns the list of **running containers**.

## 2. Job: Nginx reverse-proxy image

A second job that:

- Takes the **default Nginx Dockerfile** and modifies it.
- Adds a **`proxy_pass` to the first container** (the Flask application).
- **Injects the source IP** into the request headers.
- Pushes the resulting image to **Docker Hub**.

## 3. Job: Run and verify

A third job that:

- **Runs the two containers.**
- Exposes the Nginx container's ports **only on the local Jenkins machine**.
- **Sends a request** to verify that the request went through OK.
- **Finishes successfully.**

## 4. Kubernetes cluster with KEDA

Build a **Kubernetes cluster** with the following containers:

- At least **one application**.
- Any **third-party queue application**.
- **KEDA**.

**Implement KEDA on both containers** so that it controls the pods' **scale-up and scale-down**.

---

## Deliverables checklist

- [ ] Job DSL Groovy file that creates the Jenkins jobs
- [ ] Job 1: pipeline that pulls from GitHub, builds the Flask image and pushes it to Docker Hub
- [ ] Job 2: modified Nginx image (`proxy_pass` to the Flask container and source-IP header) pushed to Docker Hub
- [ ] Job 3: runs both containers, exposes Nginx on the local Jenkins machine only, verifies the response and succeeds
- [ ] Kubernetes cluster with an application, a third-party queue and KEDA
- [ ] KEDA scaling (up and down) applied to both containers

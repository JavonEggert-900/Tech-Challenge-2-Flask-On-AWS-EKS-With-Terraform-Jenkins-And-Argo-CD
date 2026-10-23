# Tech Challenge 2: Flask on AWS EKS with Jenkins and Argo CD

A Flask "Hello, World!" app, containerized with Docker and deployed to AWS EKS. All infrastructure is built with Terraform. The app is delivered two ways: a Jenkins pipeline on the main branch and a GitHub Actions + Argo CD (GitOps) workflow on the gitops branch.

The page shows "Hello, World!" plus a version line with the image tag. A new version line after a deploy proves the pipeline replaced the pods.

## Live at submission

- App: http://<ALB_DNS>
- Jenkins: http://<JENKINS_IP>:8080 (login details are in the submission form)
- main branch: Jenkins pipeline
- gitops branch: GitHub Actions + Argo CD

These URLs are live while the project is being reviewed and torn down afterward (see Teardown).

## Architecture

<ADD DIAGRAM>

## Tools and environment

- AWS: EKS, ECR, Application Load Balancer, VPC, NAT gateway, IAM, EC2 (Jenkins)
- Terraform
- Docker, Python, Flask, gunicorn
- Kubernetes, Helm, metrics-server, AWS Load Balancer Controller, Cluster Autoscaler
- Jenkins, GitHub Actions with OIDC, Argo CD
- macOS for local work

## Repository layout

    app/                  Flask app, requirements.txt, Dockerfile
    terraform/            All infrastructure
    helm/hello/           Helm chart (Deployment, Service, Ingress, HPA)
    Jenkinsfile           Jenkins pipeline (main branch only)
    .github/workflows/    GitHub Actions workflow (gitops branch only)
    argocd/               Argo CD Application (gitops branch only)
    docs/                 Troubleshooting log
    images/               Screenshots used in this README

## Prerequisites

<ADD>

## Deployment guide

### 1. Repository setup

<STEPS>

![Private repository](images/01-private-repo.png)

### 2. Run the app locally in Docker

<STEPS>

![App running locally in Docker](images/02-docker-local.png)

### 3. Provision the infrastructure with Terraform

<STEPS>

![Terraform apply complete](images/03-terraform-apply.png)

![Node group: t3.small, min 1, max 4](images/04-nodegroup-config.png)

### 4. Connect kubectl to the cluster

<STEPS>

### 5. Install the cluster add-ons

<STEPS>

![Add-ons running](images/05-addons-running.png)

### 6. First deploy with Helm

<STEPS>

![HPA at 50 percent CPU and memory, 1 to 12 pods](images/06-hpa-config.png)

![App live at the load balancer address](images/07-app-live.png)

### 7. Jenkins pipeline (main branch)

<STEPS>

![Jenkins pipeline, all stages green](images/08-jenkins-pipeline-green.png)

![New version live after the Jenkins deploy](images/09-app-after-jenkins.png)

### 8. GitOps with GitHub Actions and Argo CD (gitops branch)

<STEPS>

![GitHub Actions run, all steps green](images/10-actions-run-green.png)

![Argo CD app synced and healthy](images/11-argocd-synced.png)

![New version live after the GitOps deploy](images/12-app-after-gitops.png)

### 9. Load test and scaling

<STEPS>

![HPA scaling pods under load](images/13-hpa-scaling.png)

![Cluster scaled to more than one node](images/14-nodes-scaled.png)

### 10. Teardown

<STEPS>

![Terraform destroy complete](images/15-teardown-complete.png)

## Terraform: what each file creates

<ADD>

## Jenkins pipeline explained

<ADD>

## GitOps flow explained

<ADD>

## Scaling and load testing

<ADD>

## Decisions that differ from the provided guide

<ADD>

## Known limitations

- Terraform state is local, not in a remote backend with locking.

## Key skills demonstrated

<ADD>

## Lessons learned

<ADD>

## Troubleshooting

See [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for every issue hit during the build, with cause and fix.

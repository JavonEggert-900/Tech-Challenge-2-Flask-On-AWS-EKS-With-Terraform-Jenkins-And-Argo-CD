# Tech Challenge 2: Flask On AWS EKS With Terraform, Jenkins And Argo CD

A Flask "Hello, World!" app, containerized with Docker and deployed to AWS EKS. All infrastructure is built with Terraform. The app is delivered two ways: a Jenkins pipeline on the `main` branch and a GitOps flow (GitHub Actions + Argo CD) on the `gitops` branch.

The page shows "Hello, World!" plus a version line with the image tag. Every image is tagged with the short commit SHA, so a new version line after a deploy proves the pipeline replaced the running pods.

## Status

Built as a 72-hour bootcamp tech challenge (Tech Challenge 2), reviewed and approved, then torn down so it stops billing. The URLs it ran on no longer resolve. The 15 screenshots in the deployment guide show each piece running, and `terraform apply` plus the steps below rebuild the whole thing.

- `main` branch: Jenkins pipeline
- `gitops` branch: GitHub Actions + Argo CD

## Architecture

```
Browser
  |
  v
Application Load Balancer (public subnets, created by the AWS Load Balancer Controller from an Ingress)
  |
  v
Service (ClusterIP, port 80) --> Pods (Flask + gunicorn, port 5000) on EKS worker nodes (private subnets)

Push to main   --> GitHub webhook --> Jenkins (EC2) --> build --> ECR --> helm upgrade on EKS
Push to gitops --> GitHub Actions (OIDC) --> build --> ECR --> commit new tag to values.yaml
                                                                     |
                                     Argo CD (inside EKS) watches Git, syncs the change
```

- Worker nodes and pods run in private subnets with no public IP. The load balancer is the only way in.
- One NAT gateway gives the private subnets outbound access to pull images from ECR.
- HPA scales pods on CPU and memory. Cluster Autoscaler scales the node group from 1 to 4 t3.small nodes.
- Jenkins and GitHub Actions authenticate to AWS with IAM roles. No AWS access keys are stored anywhere.

## Tools And Environment

- AWS: EKS 1.36, ECR, Application Load Balancer, VPC, NAT gateway, IAM (IRSA, OIDC), EC2
- Terraform 1.16 with the community VPC, EKS and IAM modules (AWS provider 5.x)
- Docker, Python 3.12, Flask, gunicorn
- Kubernetes add-ons: metrics-server, AWS Load Balancer Controller, Cluster Autoscaler
- Helm 3, Jenkins (on Amazon Linux 2023), GitHub Actions, Argo CD
- macOS for local work

## Repository Layout

```
app/                  Flask app, requirements.txt, Dockerfile
terraform/            VPC, EKS, IAM (IRSA), ECR, Jenkins server, outputs
helm/hello/           Helm chart: Deployment, Service, Ingress, HPA
Jenkinsfile           Jenkins pipeline (main branch only)
.github/workflows/    GitHub Actions workflow (gitops branch only)
argocd/               Argo CD Application (gitops branch only)
docs/                 Troubleshooting log
images/               Screenshots used in this README
```

## Prerequisites

- AWS CLI v2, Terraform, kubectl, Helm, Docker, Git
- An AWS account and an IAM user with admin access, configured with `aws configure`
- A GitHub account and a private repository
- kubectl within one minor version of the cluster (cluster is 1.36, kubectl was 1.36)

## Deployment Guide

Each step below matches the screenshot with the same number.

### 1. Repository Setup

Created a private repository, added the folder structure and a `.gitignore` that blocks Terraform state, plan files, keys and `.env` files before the first commit. A reviewer was added as a collaborator.

**Private Repository**

![Private repository](images/01-private-repo.png)

### 2. Run The App Locally In Docker

`app/app.py` serves `/` (Hello, World! plus the version from the `APP_VERSION` environment variable) and `/healthz` for health checks. The Dockerfile uses `python:3.12-slim` and runs the app with gunicorn on port 5000.

```bash
docker build -t hello-app:local app/
docker run -d --name hello -p 8080:5000 hello-app:local
curl http://localhost:8080
```

Port 8080 is used on the Mac because macOS AirPlay Receiver holds port 5000 (see troubleshooting #2).

**App Running Locally In Docker**

![App running locally in Docker](images/02-docker-local.png)

### 3. Provision The Infrastructure With Terraform

```bash
aws ec2 create-key-pair --key-name tc2-jenkins --region us-east-2 \
  --query 'KeyMaterial' --output text > ~/.ssh/tc2-jenkins.pem
chmod 400 ~/.ssh/tc2-jenkins.pem

cd terraform
terraform init
terraform validate
terraform plan -var "my_ip_cidr=$(curl -s https://checkip.amazonaws.com)/32" -out tfplan
terraform apply tfplan
```

The first apply created 74 resources. `my_ip_cidr` limits SSH on the Jenkins server to my own IP. Terraform state is local and ignored by Git.

**Terraform Apply Complete**

![Terraform apply complete](images/03-terraform-apply.png)

### 4. Verify The Node Group And Connect kubectl

Checked the node group in the EKS console, then pointed kubectl at the new cluster.

```bash
aws eks update-kubeconfig --region us-east-2 --name tc2-eks
kubectl config current-context
kubectl get nodes -o wide
```

**Node Group: t3.small, Min 1, Desired 1, Max 4**

![Node group: t3.small, min 1, desired 1, max 4](images/04-nodegroup-config.png)

### 5. Install The Cluster Add-Ons

```bash
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo add eks https://aws.github.io/eks-charts
helm repo add autoscaler https://kubernetes.github.io/autoscaler
helm repo update

helm install metrics-server metrics-server/metrics-server -n kube-system

helm install aws-load-balancer-controller eks/aws-load-balancer-controller -n kube-system \
  --set clusterName=tc2-eks --set region=us-east-2 \
  --set vpcId=$(terraform -chdir=terraform output -raw vpc_id) \
  --set replicaCount=1 \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=$(terraform -chdir=terraform output -raw alb_controller_role_arn)

helm install cluster-autoscaler autoscaler/cluster-autoscaler -n kube-system \
  --set fullnameOverride=cluster-autoscaler \
  --set autoDiscovery.clusterName=tc2-eks --set awsRegion=us-east-2 \
  --set image.tag=v1.36.0 \
  --set rbac.serviceAccount.name=cluster-autoscaler \
  --set rbac.serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=$(terraform -chdir=terraform output -raw cluster_autoscaler_role_arn)
```

- metrics-server gives the HPA its CPU and memory numbers.
- The AWS Load Balancer Controller turns the Ingress into an ALB.
- Cluster Autoscaler adds nodes when pods are Pending and removes them when they sit empty.
- Both controllers get AWS permissions through IRSA roles created in `terraform/iam.tf`.

**Metrics-Server, Load Balancer Controller And Cluster Autoscaler Running**

![Add-Ons running](images/05-addons-running.png)

### 6. Push The Image And Deploy With Helm

```bash
ECR_URL=$(terraform -chdir=terraform output -raw ecr_repository_url)
TAG=$(git rev-parse --short HEAD)
aws ecr get-login-password --region us-east-2 | docker login --username AWS --password-stdin ${ECR_URL%/*}
docker tag hello-app:local $ECR_URL:$TAG
docker push $ECR_URL:$TAG

helm lint helm/hello
helm upgrade --install hello helm/hello
kubectl get pods,svc,ingress,hpa
```

**HPA At 50 Percent CPU And Memory, 1 To 12 Pods**

![HPA config](images/06-hpa-config.png)

### 7. Confirm The App Is Live On The ALB

The Ingress got an ALB address. Once the load balancer state was `active`, the app answered at its public URL with the version from the ECR image.

```bash
aws elbv2 describe-load-balancers --region us-east-2 \
  --query "LoadBalancers[?contains(LoadBalancerName,'k8s-default-hello')].State.Code" --output text
curl http://<ALB_DNS>
```

**App Live At The Load Balancer Address (Version 1c66ce4)**

![App live](images/07-app-live.png)

### 8. Jenkins Pipeline (Main Branch)

Terraform builds the Jenkins server and a user data script installs Java 21, Jenkins, Docker, Git, kubectl and Helm on first boot. Setup after that:

1. Unlocked Jenkins with the initial admin password and installed the suggested plugins.
2. Added one credential: `github-pat`, a fine-grained GitHub token with read-only access to this repository. No AWS credentials are needed because the server uses its IAM role.
3. Created a Pipeline job `tc2-pipeline`: Pipeline script from SCM, branch `*/main`, script path `Jenkinsfile`, trigger "GitHub hook trigger for GITScm polling".
4. Added a GitHub webhook to `http://<JENKINS_IP>:8080/github-webhook/` for push events.

**Jenkins Pipeline, All 5 Stages Green**

![Jenkins pipeline green](images/08-jenkins-pipeline-green.png)

### 9. Confirm The Jenkins Deploy

After the pipeline ran, the page showed the new commit SHA. A push to `main` now builds, pushes and deploys on its own through the webhook.

**New Version Live After The Jenkins Deploy (Version b433cea)**

![App after Jenkins](images/09-app-after-jenkins.png)

### 10. GitHub Actions CI (GitOps Branch)

```bash
git checkout -b gitops
git rm Jenkinsfile
git commit -m "gitops branch: remove Jenkinsfile"
git push -u origin gitops
```

GitHub Actions authenticates to AWS with OIDC. The role `tc2-github-actions` only has ECR push access, and its trust policy only accepts tokens from this repository's `gitops` branch:

```json
"StringLike": { "token.actions.githubusercontent.com:sub": "repo:JavonEggert-900*/tech-challenge-2*:ref:refs/heads/gitops" }
```

The wildcard covers the numeric IDs GitHub includes in the `sub` claim, a lesson from Tech Challenge 1. The workflow builds the image, pushes it to ECR, and commits the new tag to `helm/hello/values.yaml`.

**GitHub Actions Run, All Steps Green**

![GitHub Actions run](images/10-actions-run-green.png)

### 11. Argo CD Sync (GitOps Branch)

Argo CD was installed with Helm, given read access to the repo with a Kubernetes secret, and pointed at the chart with `argocd/app.yaml`:

```bash
helm install argocd argo/argo-cd -n argocd --create-namespace \
  --set dex.enabled=false --set notifications.enabled=false
kubectl apply -f argocd/app.yaml
```

The Application watches `helm/hello` on the `gitops` branch and deploys into its own `gitops` namespace, with automated sync, prune and self heal. A separate namespace keeps the GitOps release from fighting the Jenkins release over the same pods.

To open the Argo CD UI:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
kubectl port-forward svc/argocd-server -n argocd 8443:443
# open https://localhost:8443, user admin
```

The "Last Sync" time matches the minute the bot committed the new tag, which shows Argo CD picked up the change with no manual sync.

**Argo CD App Synced And Healthy**

![Argo CD synced](images/11-argocd-synced.png)

### 12. Confirm The GitOps Deploy

**New Version Live On The GitOps ALB (Version 8c3076b)**

![App after GitOps](images/12-app-after-gitops.png)

### 13. Load Test: Pod Scaling

```bash
brew install hey
hey -z 6m -c 100 http://<ALB_DNS>/
kubectl get hpa hello -w      # second terminal
```

**HPA Scaling From 1 To 12 Pods Under Load**

![HPA scaling](images/13-hpa-scaling.png)

### 14. Load Test: Node Scaling

```bash
kubectl get nodes -w          # third terminal
```

See "Scaling and load testing" below for the full results.

**Cluster Scaled To 4 Nodes**

![Nodes scaled](images/14-nodes-scaled.png)

### 15. Teardown

Order matters. The AWS Load Balancer Controller created the ALBs, not Terraform, so they must be removed through Kubernetes first or `terraform destroy` hangs on the VPC.

```bash
# 1. remove the apps so the controller deletes both ALBs
kubectl delete application hello-gitops -n argocd
kubectl delete namespace gitops
helm uninstall hello
helm uninstall argocd -n argocd

# 2. confirm no k8s load balancers remain (should print nothing)
aws elbv2 describe-load-balancers --region us-east-2 \
  --query "LoadBalancers[?contains(LoadBalancerName,'k8s')].LoadBalancerName" --output text

# 3. destroy everything Terraform built (ECR has force_delete, so images go with it)
cd terraform
terraform destroy -var "my_ip_cidr=$(curl -s https://checkip.amazonaws.com)/32"

# 4. delete what was created by hand
aws iam detach-role-policy --role-name tc2-github-actions \
  --policy-arn arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPowerUser
aws iam delete-role --role-name tc2-github-actions
aws iam delete-open-id-connect-provider --open-id-connect-provider-arn \
  arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com
aws ec2 delete-key-pair --key-name tc2-jenkins --region us-east-2
kubectl config delete-context arn:aws:eks:us-east-2:<ACCOUNT_ID>:cluster/tc2-eks
```

Also delete the two GitHub fine-grained tokens used by Jenkins and Argo CD.

**Terraform Destroy Complete**

![Terraform destroy complete](images/15-teardown-complete.png)

## Terraform: What Each File Creates

| File | Creates |
|---|---|
| `providers.tf` | Terraform and AWS provider versions (AWS 5.x), region, default tags on every resource |
| `variables.tf` | Region, cluster name, Kubernetes version, node size and counts, Jenkins settings, `my_ip_cidr` |
| `vpc.tf` | VPC with 2 public and 2 private subnets across 2 AZs, one NAT gateway, subnet tags the ALB controller uses to find subnets |
| `eks.tf` | EKS 1.36 cluster, core add-ons (CoreDNS, kube-proxy, VPC CNI), managed node group (t3.small, min 1, desired 1, max 4), access entry for the Jenkins role |
| `iam.tf` | IRSA roles for the AWS Load Balancer Controller and Cluster Autoscaler, each locked to one service account |
| `ecr.tf` | ECR repository with scan on push, `force_delete`, and a lifecycle policy that keeps the last 10 images |
| `jenkins.tf` | Jenkins EC2 instance, IAM role and instance profile (ECR push, EKS describe), security group, Elastic IP, rule allowing Jenkins to reach the EKS API |
| `jenkins-userdata.sh` | First-boot script: Java 21, Jenkins, Docker, Git, kubectl, Helm |
| `outputs.tf` | Cluster name, kubeconfig command, ECR URL, IRSA role ARNs, VPC ID, Jenkins URL and SSH command |

The community modules replace the hand-written VPC, route tables and IAM from Tech Challenge 1 with tested building blocks.

## Helm Chart

| File | Purpose |
|---|---|
| `values.yaml` | Image repository and tag, resource requests and limits, HPA settings, spread settings |
| `deployment.yaml` | Runs the pods, passes the tag as `APP_VERSION`, readiness and liveness probes on `/healthz`, topology spread constraint |
| `service.yaml` | ClusterIP service, port 80 to container port 5000 |
| `ingress.yaml` | Internet-facing ALB, target type `ip`, health check on `/healthz` |
| `hpa.yaml` | `autoscaling/v2` HPA, 1 to 12 replicas, 50 percent CPU or 50 percent memory |

The Deployment has no `replicas` field on purpose, so `helm upgrade` never resets the count the HPA set.

**How the pod-per-node rules are enforced:** a topology spread constraint with `maxSkew: 1`, `minDomains: 4` and `whenUnsatisfiable: DoNotSchedule` across `kubernetes.io/hostname`. While fewer than 4 nodes exist, each node can hold one app pod, so extra pods go Pending and trigger Cluster Autoscaler. HPA `maxReplicas: 12` (4 nodes x 3 pods) caps the total.

**Resource requests matter for the HPA:** utilization is measured against the request. The memory request is 200Mi so gunicorn's idle memory (about 24 percent) stays under the 50 percent target. A request that is too small would make the HPA scale to the max at idle.

## Jenkins Pipeline Explained

| Stage | What it does |
|---|---|
| Checkout | Clones the repo and sets `IMAGE_TAG` to the short commit SHA |
| Build Image | `docker build` from `app/` |
| ECR Login | `aws ecr get-login-password` piped into `docker login`, using the server's IAM role |
| Push Image | Pushes `hello-app:<sha>` to ECR |
| Deploy to EKS | `aws eks update-kubeconfig`, then `helm upgrade --install hello helm/hello --set image.tag=<sha> --wait`, then `kubectl rollout status` |

`--wait` makes the stage fail if the new pods never become healthy, so a broken deploy shows red instead of a false green.

## GitOps Flow Explained

1. A push to `gitops` that changes `app/` or the workflow starts GitHub Actions.
2. Actions assumes the `tc2-github-actions` role through OIDC, builds the image, and pushes it to ECR tagged with the short SHA.
3. Actions updates `tag:` in `helm/hello/values.yaml` and commits it as `github-actions[bot]`.
4. Argo CD, running inside the cluster, sees the new commit and syncs the `gitops` namespace to match.

Actions never touches the cluster. Its role can only push to ECR. The bot's commit only changes `values.yaml`, which is outside the workflow's `paths` filter, so it does not trigger another run.

| | main branch | gitops branch |
|---|---|---|
| Build and push | Jenkins | GitHub Actions |
| Deploy | Jenkins pushes with `helm upgrade` | Argo CD pulls from Git |
| Who has cluster access | Jenkins IAM role | Only Argo CD, inside the cluster |
| Rollback | Rerun an older build | `git revert` the tag commit |

## Scaling And Load Testing

Ran `hey -z 6m -c 100` against the main app for 6 minutes.

**Load Results**

- 333,172 requests, about 921 requests per second
- Median response 25 ms, 95th percentile 200 ms
- 333,080 responses returned 200 (99.97 percent)
- 92 responses returned 504 during the first minutes, while one pod at its CPU limit absorbed the load before new pods were ready

**Pod Scaling**

- CPU went from 1 percent to 61 percent, then to about 300 percent (each pod at its 300m limit, which is 300 percent of the 100m request).
- The HPA scaled 1 to 2 to 4 to 6 to 12 replicas and stopped at `maxReplicas: 12`.

**Node Scaling**

- Cluster Autoscaler added nodes in both availability zones until the node group reached its max of 4.
- It then reported `max node group size reached` and did not go past the limit.

**Finding: 7 Of 12 Pods Ran**

One node also hosted Argo CD and the gitops app and reached the t3.small limit of 11 pods. The spread rule then held every other node to one pod more than that node, so 7 pods ran and 5 stayed Pending. No node ever ran more than 3 app pods, so the per-node ceiling held. Fixes are listed in troubleshooting #7.

After the load stopped, the HPA scales back down after its 5 minute stabilization window, and Cluster Autoscaler removes empty nodes after about 10 more minutes.

## Improvements Over Tech Challenge 1

Tech Challenge 1 deployed a Node.js app to ECS Fargate with Jenkins and GitHub Actions. This one fixes the gaps I listed there:

- Jenkins uses an EC2 IAM role instead of an IAM user with access keys. The only secret Jenkins holds is a read-only GitHub token.
- The Jenkins server is built and configured by Terraform and a user data script instead of by hand over SSH.
- SSH to Jenkins is limited to my IP instead of the whole internet, and unused ports 80 and 443 are closed.
- Images are tagged with the commit SHA instead of `latest`, so every deploy is traceable and can be rolled back.
- ECR has `force_delete`, so teardown no longer needs a manual step to empty the repository.
- The GitHub Actions role has ECR push only, and the OIDC trust uses a wildcard that matches GitHub's ID-based `sub` claim.

## Design Decisions

- EKS 1.36 instead of the default 1.37, to match the local kubectl exactly and stay one version behind newest for add-on compatibility.
- AWS provider pinned to 5.x because the EKS module version used (20.x) is built for it.
- Python Flask with gunicorn instead of Node.js, to work in a second language alongside my Node.js projects.
- Argo CD deploys into a separate `gitops` namespace with its own ALB, so both delivery paths run side by side.
- One NAT gateway instead of one per AZ, to keep cost down.
- The AWS Load Balancer Controller runs one replica instead of two, to save a pod slot on small nodes.

## Known Limitations

- Terraform state is local, not in a remote backend with locking.
- The app, Jenkins and the ALBs serve plain HTTP with no certificate.
- The GitHub webhook has no secret.
- One NAT gateway is a single point of failure for outbound traffic from the private subnets.
- The Load Balancer Controller has one replica, so there is no controller failover.
- Jenkins builds run on the built-in node, and the `jenkins` user is in the `docker` group, which effectively gives it control of the host.
- t3.small nodes hold at most 11 pods, which limited the load test to 7 running app pods (troubleshooting #7).
- The EKS console shows Kubernetes objects only for the IAM identity that created the cluster (troubleshooting #3).

## Key Skills Demonstrated

- Infrastructure as Code with Terraform modules: VPC, EKS, IAM, ECR, EC2
- Kubernetes on EKS: managed node groups, add-ons, IRSA, Ingress with the AWS Load Balancer Controller
- Autoscaling: HPA on CPU and memory, Cluster Autoscaler, topology spread constraints
- Helm chart authoring
- CI/CD with Jenkins: pipeline from SCM, webhook trigger, IAM role authentication
- GitOps with GitHub Actions (OIDC) and Argo CD (automated sync, self heal)
- Cloud security basics: least-privilege roles, no stored AWS keys, scoped tokens, security group to security group rules
- Load testing and reading scheduler and autoscaler events
- Troubleshooting and technical documentation

## Lessons Learned

- A private EKS endpoint changes how things inside the VPC reach the cluster. Jenkins resolved the private IP and needed its own security group rule on 443.
- Small instances have hidden limits. `/tmp` on a t3.small took the Jenkins node offline, and the 11-pod limit capped the load test.
- HPA percentages are measured against requests, not limits. Set requests from real usage first.
- Strict spread rules give predictable placement but reduce capacity when one node is crowded.
- The ALB built by the controller is not in Terraform state, so cleanup has to start in Kubernetes.

## Troubleshooting

See [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for the 7 issues hit during the build, each with the cause, the fix and the command used.

# Troubleshooting Log

Every issue hit during the build, in the order it happened.

## 1. Wrong README moved into the project
- **Issue:** `mv ~/Downloads/README.md` brought in the Tech Challenge 1 README instead of the new template.
- **Cause:** Downloads already held a file with the same name from Tech Challenge 1.
- **Fix:** Backed up the file, then wrote the new README directly with a heredoc.
- **Command:** `cat > README.md <<'EOF' ... EOF`
- **Lesson:** Watch for same-name files in Downloads. Writing files from the terminal avoids it.

## 2. Docker build failed: cannot connect to the Docker daemon
- **Issue:** `docker build` returned `Cannot connect to the Docker daemon at unix:///Users/.../docker.sock`.
- **Cause:** Docker Desktop was not running. The CLI was installed, but the engine that builds images was off.
- **Fix:** Opened Docker Desktop and waited for the engine to start.
- **Command:** `docker info --format '{{.ServerVersion}}'` to confirm the engine is up.

## 3. Port 5000 already in use
- **Issue:** `docker run -p 5000:5000` failed with `bind: address already in use`.
- **Cause:** macOS AirPlay Receiver listens on port 5000.
- **Fix:** Removed the failed container and mapped a different host port. The app still listens on 5000 inside the container.
- **Command:** `docker rm hello && docker run -d --name hello -p 8080:5000 hello-app:local`

## 4. Long heredoc paste cut off, terminal stuck at `heredoc>`
- **Issue:** Pasting a long `cat > file <<'EOF'` block stopped partway. The terminal showed `heredoc>` and waited.
- **Cause:** The paste was cut off before the closing `EOF`, so the shell kept waiting for it.
- **Fix:** Pressed Ctrl + C to cancel (nothing was written), then created the file in nano and pasted only the code.
- **Command:** `nano terraform/eks.tf`, then `tail -3 terraform/eks.tf` to confirm the end of the file saved.

## 5. EKS console banner: IAM principal has no access to Kubernetes objects
- **Issue:** The EKS console showed "Your current IAM principal doesn't have access to Kubernetes objects on this cluster."
- **Cause:** The console was signed in as a different IAM identity than the CLI user. Terraform gave cluster admin only to the CLI user that created the cluster.
- **Fix:** None needed. kubectl from the CLI works. To use the console, add an EKS access entry for the console identity.

## 6. ALB address resolved to nothing right after deploy
- **Issue:** `curl` to the Ingress address returned `Could not resolve host`.
- **Cause:** The ALB was still provisioning. Its DNS name is published a few minutes after the Ingress shows an address.
- **Fix:** Waited until the load balancer state was `active`, then retried.
- **Command:** `aws elbv2 describe-load-balancers --region us-east-2 --query "LoadBalancers[?contains(LoadBalancerName,'k8s-default-hello')].State.Code" --output text`

## 7. Jenkins build stuck at "Waiting for next available executor"
- **Issue:** Build #1 never started. The Built-In Node showed `[offline]`.
- **Cause:** Amazon Linux 2023 mounts `/tmp` as a small RAM-backed disk (954 MiB on a t3.small). Jenkins' default Free Temp Space threshold is 1 GiB, so it marked the node offline.
- **Fix:** Manage Jenkins > Nodes > Node Monitoring > Free Temp Space threshold set to 100 MiB, then brought the node back online.
- **Side issue:** The Free Disk Space threshold was mistyped as 100 GiB, which knocked the node offline again until it was corrected to 1 GiB. Check MiB vs GiB carefully.

## 8. Jenkins deploy stage timed out reaching the EKS API
- **Issue:** Checkout, build, ECR login, and push passed. `helm upgrade` failed with `dial tcp 10.0.11.119:443: i/o timeout`.
- **Cause:** Jenkins runs inside the VPC, so the cluster endpoint resolved to its private IP. The cluster security group only allowed the worker nodes on 443, not Jenkins.
- **Fix:** Added a security-group-to-security-group rule in Terraform allowing the Jenkins SG into the cluster SG on 443.
- **Command:** `aws_security_group_rule.jenkins_to_eks_api` in `terraform/jenkins.tf`, then `terraform apply`.

## 9. Load test: HPA reached 12 replicas but only 7 pods could run
- **Issue:** Under load the HPA scaled to its max of 12 and Cluster Autoscaler scaled to its max of 4 nodes, but 5 pods stayed Pending.
- **Cause:** One node also ran Argo CD and the gitops app and hit the t3.small limit of 11 pods (`Too many pods`). The spread rule (`maxSkew: 1`, `whenUnsatisfiable: DoNotSchedule`) then capped every other node at one pod more than that node. Cluster Autoscaler reported `max node group size reached`.
- **Result:** No node ever exceeded 3 app pods, so the per-node ceiling held. Total capacity was limited to 7 running pods.
- **Possible fixes:** Use `whenUnsatisfiable: ScheduleAnyway` for a soft spread, run Argo CD on its own node group, use a larger instance type, or enable VPC CNI prefix delegation for more pods per node.
- **Command:** `kubectl describe pod <pending-pod> | tail -5`

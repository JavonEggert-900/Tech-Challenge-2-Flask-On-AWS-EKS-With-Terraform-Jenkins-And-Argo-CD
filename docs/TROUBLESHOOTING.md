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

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

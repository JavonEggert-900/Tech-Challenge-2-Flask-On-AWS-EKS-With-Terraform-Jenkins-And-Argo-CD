# Tech Challenge 2: GitOps Branch (GitHub Actions + Argo CD)

This branch holds the GitOps delivery path: `.github/workflows/ci.yml` builds the image, pushes it to ECR and commits the new tag to `helm/hello/values.yaml`, and `argocd/app.yaml` points Argo CD at the Helm chart.

The full write-up, screenshots and results are in the [README on the main branch](../main/README.md).

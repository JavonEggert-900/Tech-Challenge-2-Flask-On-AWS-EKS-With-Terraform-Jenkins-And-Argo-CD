#!/bin/bash
exec > /var/log/jenkins-setup.log 2>&1

dnf update -y
dnf install -y java-21-amazon-corretto-headless docker git
systemctl enable --now docker

curl -fsSL -o /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key || true
rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2026.key || true
dnf install -y jenkins
usermod -aG docker jenkins

KUBECTL_VERSION=$(curl -fsSL https://dl.k8s.io/release/stable-1.36.txt)
curl -fsSL -o /usr/local/bin/kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
chmod +x /usr/local/bin/kubectl

curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

systemctl enable --now jenkins

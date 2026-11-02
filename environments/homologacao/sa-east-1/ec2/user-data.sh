#!/bin/bash
# Bootstrap da instancia ops-runner (Amazon Linux 2023).
set -euo pipefail

# Atualizacoes de seguranca do sistema operacional.
dnf -y update --security

# SSM Agent ja vem na AL2023; garante que esta ativo.
systemctl enable --now amazon-ssm-agent

# Hardening basico (reforco de seguranca do SO): sem login root por SSH e sem senha.
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
systemctl restart sshd

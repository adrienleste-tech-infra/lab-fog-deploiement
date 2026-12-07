#!/usr/bin/env bash
# Règles de pare-feu du serveur FOG (lab)
# ens33 = réseau d'administration ; ens36 = réseau de déploiement isolé
set -euo pipefail
ADMIN_IP="192.168.11.1"   # poste d'administration

ufw default deny incoming
ufw default allow outgoing
ufw allow in on ens33 from "$ADMIN_IP" to any port 22 proto tcp    # SSH admin
ufw allow in on ens33 from "$ADMIN_IP" to any port 443 proto tcp   # interface web FOG
ufw allow in on ens36                                              # DHCP, TFTP, HTTP, NFS, FTP, multicast pour les postes
ufw --force enable
ufw status verbose

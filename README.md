# Lab FOG Project — Déploiement de postes par PXE

Mise en place d'un serveur de déploiement **FOG Project** pour capturer et redéployer des images système sur un parc de mini-PC d'affichage dynamique (players), en remplacement d'un clonage manuel disque par disque.

> Projet réalisé dans le cadre du titre professionnel **TSSR** (RNCP 37682) — compétence *« Exploiter et maintenir les services de déploiement des postes »*.
> Lab personnel, données anonymisées : aucun nom de client, aucune adresse ni image de production.

---

## Sommaire

1. [Contexte et objectif](#1-contexte-et-objectif)
2. [Architecture du lab](#2-architecture-du-lab)
3. [Installation](#3-installation)
4. [Durcissement du serveur](#4-durcissement-du-serveur)
5. [Tests et résultats](#5-tests-et-résultats)
6. [Problèmes rencontrés et solutions](#6-problèmes-rencontrés-et-solutions)
7. [Suite du projet](#7-suite-du-projet)
8. [Ce que j'ai appris](#8-ce-que-jai-appris)

---

## 1. Contexte et objectif

**Situation de départ :** les postes sont clonés un par un, à partir d'une image maître stockée sur un disque dur externe (Clonezilla). Le processus est manuel, lent, et on ne sait pas toujours quelle version de l'image tourne sur quel poste.

**Objectif :** un serveur unique qui stocke des images **versionnées et vérifiées**, et qui les déploie par le réseau (PXE), sur un ou plusieurs postes à la fois.

**Le principe en une phrase :** le poste démarre sur sa carte réseau au lieu de son disque, demande son système au serveur, et reçoit l'image.

---

## 2. Architecture du lab

```
 PC portable (Windows 11) — VMware Workstation
 ┌──────────────────────────────────────────────┐
 │  VM FOG-SRV (Debian 12)                      │
 │   ens33 : réseau d'administration (NAT)      │
 │   ens36 : 10.10.10.1/24 — réseau de déploiement isolé
 │   /images : disque dédié (200 Go)            │
 └───────────────┬──────────────────────────────┘
                 │ VMnet2 (bridge vers la carte Ethernet dédiée)
          [ Switch Gigabit non administrable ]   ← relié à rien d'autre
            │            │            │
         player-lab-01  player-lab-02  player-lab-03
```

| Élément | Choix | Pourquoi |
|---|---|---|
| Hyperviseur | VMware Workstation (type 2) | PC portable sous Windows 11 |
| Système du serveur | Debian 12 | Stable, supporté jusqu'en 2028 |
| FOG Project | 1.6.0 (branche stable) | Gère Kea DHCP, l'UEFI et le Secure Boot (shim) |
| Réseau de déploiement | Isolé, `10.10.10.0/24` | FOG distribue des adresses (DHCP) : branché sur un réseau existant, il entrerait en conflit avec le DHCP en place |
| Stockage des images | Disque séparé monté sur `/images` | Séparer le système et les données ; agrandir sans toucher au système |

**Services installés par FOG :** Kea DHCP (options 66/67 et classes par architecture BIOS/UEFI), TFTP (`tftpd-hpa`), NFS (`/images` en lecture seule, `/images/dev` en lecture-écriture), FTP (`vsftpd`), Apache (HTTPS), MariaDB.

**Chaîne de démarrage PXE :** DHCP (adresse + serveur + fichier de démarrage) → TFTP (chargeur iPXE) → HTTP (menu FOG et noyau FOS) → NFS (lecture ou écriture de l'image).

---

## 3. Installation

Résumé — la procédure détaillée est dans [`docs/procedure-installation.md`](docs/procedure-installation.md).

1. VM Debian 12 sans interface graphique, deux cartes réseau, un second disque pour `/images` ;
2. Disque `/images` : partitionnement, ext4, montage par **UUID** dans `/etc/fstab` (avec `nofail`) ;
3. Carte du réseau de déploiement en adresse **fixe** (`10.10.10.1/24`) ;
4. Installation de FOG depuis la branche stable (`installfog.sh`) ;
5. Test PXE : un poste démarre sur le réseau, affiche le menu FOG, s'enregistre.

---

## 4. Durcissement du serveur

| Mesure | Détail | Fichier |
|---|---|---|
| Pare-feu | `ufw` : tout refusé en entrée ; SSH et HTTPS seulement depuis le poste d'administration ; réseau de déploiement autorisé | [`scripts/ufw-regles.sh`](scripts/ufw-regles.sh) |
| SSH | Pas de connexion root, authentification par clé, `MaxAuthTries 3`, utilisateurs autorisés listés | [`configs/sshd-99-durcissement.conf`](configs/sshd-99-durcissement.conf) |
| Exception FOG | Le compte de service FOG garde l'authentification par mot de passe, **uniquement depuis le réseau de déploiement** (nécessaire à la fin des captures) | idem |
| Noyau | Redirections ICMP désactivées, filtrage du chemin retour, protections mémoire | [`configs/sysctl-99-durcissement.conf`](configs/sysctl-99-durcissement.conf) |
| Apache | Version masquée (`ServerTokens Prod`), redirection vers l'interface FOG | [`configs/apache-redirect-fog.conf`](configs/apache-redirect-fog.conf) |
| Divers | `UMASK 027`, core dumps désactivés, bannière légale, mises à jour automatiques de sécurité | — |

**Mesure :** score Lynis passé de **62 à 71**.

---

## 5. Tests et résultats

| Test | Résultat |
|---|---|
| Capture d'un poste Debian 13 (≈ 15 Go de données) | Image de **7,1 Go** (zstd), capturée en **≈ 3 min** |
| Déploiement sur un autre matériel (NVMe → SATA) | ✅ Démarrage OK, partition **agrandie automatiquement** au disque cible (≈ 225 Go) |
| Capture d'une image maître Ubuntu 24.04 UEFI (≈ 86 Go de données) | Image de **62 Go**, capturée en **≈ 11 min** |
| Déploiement de cette image maître sur un autre poste | ✅ Démarrage OK |
| Intégrité des images | Empreinte **SHA-256** de chaque fichier, vérifiée après chaque déplacement ([`scripts/registre-sha256.sh`](scripts/registre-sha256.sh)) |
| Migration du stockage (60 Go → 200 Go) | Copie `rsync`, comparaison `diff`, bascule du `fstab`, intégrité vérifiée ✅ |

**Constat utile :** l'image maître se compresse mal (86 → 62 Go) car elle contient surtout des fichiers déjà compressés (paquets snap, médias). Il faut compter ≈ 60 Go de stockage par version d'image.

---

## 6. Problèmes rencontrés et solutions

| Problème | Cause | Solution |
|---|---|---|
| Le poste démarre sur son disque, pas en PXE | Pile réseau désactivée dans le BIOS | Activer *Network Stack* / *IPv4 PXE* |
| Vieux poste sans option PXE | *Launch PXE OpROM* désactivé (BIOS 2011) | Activer l'option |
| Capture interrompue : échec `e2fsck` | Système de fichiers source arrêté brutalement (journal ext4 non fermé) | **Toujours éteindre la source proprement** (`poweroff`) ; sinon tâche de débogage et `e2fsck -fy` |
| Capture terminée mais échec final « unable to connect to ssh » | Mon propre durcissement SSH bloquait le compte de service FOG | Exception `Match User … Address 10.10.10.0/24` |
| Image trop grosse pour `/images` | Disque de 60 Go insuffisant | Ajout d'un disque de 200 Go et migration (VMware ne peut pas agrandir un disque qui a des snapshots) |
| Carte Ethernet de l'hôte qui prenait une IP | Windows liait IPv4 à la carte dédiée au bridge | Désactivation de la liaison IPv4 sur cette carte (seul le pont VMware reste actif) |
| Mot de passe difficile à taper dans le menu PXE | Clavier en QWERTY dans iPXE / FOS | Connaître la correspondance des touches, ou compte technicien au mot de passe adapté |

---

## 7. Suite du projet

- [ ] **Multicast** : déployer plusieurs postes en une seule diffusion, et comparer les temps avec l'unicast ;
- [ ] **Enregistrement automatique** (nom, image et groupe d'office) pour que l'atelier n'ait rien à saisir ;
- [ ] **Fiche procédure** d'une page pour les techniciens ;
- [ ] **Généralisation** de l'image : identité propre à chaque poste (hostname, `machine-id`, clés SSH, identité des agents de supervision) ;
- [ ] **Sauvegarde 3-2-1** du serveur FOG et du registre des images.

---

## 8. Ce que j'ai appris

- La chaîne **DHCP → TFTP → HTTP → NFS** du démarrage PXE, et comment diagnostiquer chaque maillon (`tcpdump`, journaux) ;
- **BIOS vs UEFI** et **MBR vs GPT** : une image doit être déployée dans le mode de démarrage pour lequel elle a été créée ;
- Le durcissement a des effets de bord : **tester après chaque mesure** ;
- Une image n'est validée qu'après un **déploiement réussi**, comme une sauvegarde n'est validée qu'après une restauration.

---

*Auteur : Adrien Leste — alternant TSSR*

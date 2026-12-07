# Procédure d'installation — serveur FOG (lab)

> Environnement : VMware Workstation sur Windows 11, VM Debian 12 sans interface graphique.

## 1. Préparer la VM

| Ressource | Valeur |
|---|---|
| CPU / RAM | 2 vCPU / 4 Go |
| Disque système | 30 Go |
| Disque des images | disque séparé (60 Go au départ, puis 200 Go) |
| Carte 1 (`ens33`) | NAT — administration et accès internet |
| Carte 2 (`ens36`) | VMnet2 en bridge vers une carte Ethernet dédiée — réseau de déploiement isolé |

**Côté Windows :** sur la carte Ethernet dédiée au bridge, désactiver la liaison IPv4 de l'hôte (seul le pont VMware doit rester actif), et l'exclure du bridge automatique de VMnet0.

## 2. Disque des images

```bash
lsblk                                  # repérer le second disque (ex. sdb)
sudo apt install -y parted
sudo parted -s /dev/sdb mklabel gpt mkpart images ext4 0% 100%
sudo mkfs.ext4 -L images /dev/sdb1
sudo blkid /dev/sdb1                   # noter l'UUID
sudo cp /etc/fstab /etc/fstab.bak
echo 'UUID=<uuid> /images ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab
sudo mkdir -p /images && sudo systemctl daemon-reload && sudo mount -a
findmnt /images
```

## 3. Réseau de déploiement en adresse fixe

Ajouter à `/etc/network/interfaces` (voir `configs/interfaces-deploiement.example`), puis :

```bash
sudo systemctl restart networking
ip -br a show ens36          # attendu : UP 10.10.10.1/24
```

## 4. Installer FOG

```bash
sudo apt install -y git
git clone https://github.com/FOGProject/fogproject.git
cd fogproject && git checkout stable
cd bin && sudo ./installfog.sh
```

Réponses principales de l'installeur : installation **normale**, interface **ens36**, routeur et DNS du réseau de déploiement **non fournis**, **serveur DHCP fourni par FOG : oui**.

> ⚠️ Ne pas interrompre l'installeur (Ctrl+C). En cas d'interruption : `sudo dpkg --configure -a && sudo apt -f install`, puis relancer `installfog.sh`.

En fin d'installation, ouvrir l'interface web, mettre à jour le schéma de la base, puis **changer immédiatement le mot de passe par défaut**.

## 5. Premier test PXE

1. Poste branché sur le switch du réseau de déploiement uniquement ;
2. BIOS : pile réseau / PXE activés, mode de démarrage cohérent avec l'image (UEFI ou BIOS) ;
3. Démarrage réseau → menu FOG → *Quick Registration and Inventory* ;
4. Le poste apparaît dans **Hosts**.

**Diagnostic si le poste ne démarre pas en PXE :**
```bash
sudo tcpdump -ni ens36 port 67 or port 68    # le poste envoie-t-il une requête DHCP ? qui répond ?
```

## 6. Capture et déploiement

1. **Images → Create New Image** : type *Single Disk - Resizable*, partitions *Everything*, compression *Partclone Zstd* ;
2. Associer l'image au host (**General → Host Image**) ;
3. **Éteindre la source proprement** (`sudo poweroff`) ;
4. **Basic Tasks → Capture**, puis démarrer le poste en PXE ;
5. Vérifier : `/images/<image>/` rempli, `/images/dev/` vide ;
6. Empreinte : `scripts/registre-sha256.sh creer <image>` ;
7. Protéger l'image (*Image Protected*) ;
8. **Basic Tasks → Deploy** sur un autre poste, puis vérifier le démarrage et `lsblk -f`.

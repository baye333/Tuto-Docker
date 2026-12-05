# Tuto Docker : déployer une application Django sur AWS EC2

*Par Baye Lahad — SysAdmin & Junior DevSecOps | Cloud | Développeur Fullstack*

## Sommaire

1. [Introduction et objectifs](#1-introduction-et-objectifs)
2. [Comprendre Docker en 5 minutes](#2-comprendre-docker-en-5-minutes)
3. [Lancer une instance EC2](#3-lancer-une-instance-ec2)
4. [Se connecter à l'instance en SSH](#4-se-connecter-à-linstance-en-ssh)
5. [Installer Docker sur EC2](#5-installer-docker-sur-ec2)
6. [Préparer l'application Django](#6-préparer-lapplication-django)
7. [Dockeriser l'application](#7-dockeriser-lapplication)
8. [Transférer le projet sur EC2](#8-transférer-le-projet-sur-ec2)
9. [Construire l'image Docker](#9-construire-limage-docker)
10. [Lancer le conteneur et exposer le port](#10-lancer-le-conteneur-et-exposer-le-port)
11. [Dépannage](#11-dépannage--ça-ne-saffiche-pas-)
12. [Commandes Docker essentielles](#12-commandes-docker-essentielles)
13. [Mettre à jour l'application](#13-mettre-à-jour-lapplication-redéploiement)
14. [Aller plus loin](#14-aller-plus-loin)
15. [Nettoyer pour éviter une facture surprise](#15-nettoyer-pour-éviter-une-facture-surprise)
16. [Récapitulatif](#16-récapitulatif)
17. [Découpage en chapitres pour la vidéo YouTube](#17-idée-de-découpage-en-chapitres-pour-la-vidéo-youtube)

## 1. Introduction et objectifs

Dans ce tutoriel complet, on part de zéro et on termine avec une application Django qui tourne dans un conteneur Docker sur une instance AWS EC2, accessible depuis Internet.

**Ce qu'on va faire :**

1. Lancer une instance EC2 (Amazon Linux)
2. Se connecter en SSH
3. Installer Docker sur EC2
4. Créer une application Django
5. La dockeriser (Dockerfile)
6. Construire l'image Docker
7. Lancer le conteneur et exposer un port
8. Configurer les règles de sécurité (Security Group)
9. Aller plus loin : variables d'environnement, redémarrage automatique, Docker Compose, Docker Hub

**Technos :** Django, Docker & Dockerfile, AWS EC2, Linux / SSH, Git (facultatif).

**Prérequis :** un compte AWS, un terminal (Linux, macOS, ou Windows avec PowerShell/WSL), Python 3 installé en local (pour créer le projet) et des notions de base en ligne de commande.

> **Note importante sur Amazon Linux 2 :** Amazon Linux 2 (AL2) arrive en fin de support en 2026. Les commandes de ce tuto fonctionnent sur AL2, mais pour un vrai déploiement, privilégie **Amazon Linux 2023** (même procédure, avec `dnf` à la place de `yum`). Je donne les deux variantes à chaque fois que ça change. Vérifie la page officielle AWS sur le cycle de vie d'AL2 pour la date exacte.

## 2. Comprendre Docker en 5 minutes

**Le problème :** « Ça marche sur ma machine ». Les versions de Python, les dépendances et la configuration changent d'un environnement à l'autre.

**La solution :** Docker emballe l'application avec tout ce dont elle a besoin dans une unité portable : le **conteneur**.

Les concepts à connaître :

- **Image** : un modèle en lecture seule (la « recette figée » de ton application avec ses dépendances).
- **Conteneur** : une instance en cours d'exécution d'une image. Tu peux en lancer plusieurs à partir de la même image.
- **Dockerfile** : le fichier texte qui décrit comment construire l'image.
- **Registry** : un dépôt d'images (Docker Hub, Amazon ECR).
- **Port mapping** : le lien entre un port de la machine hôte et un port du conteneur (`-p 80:8000`).

**Conteneur vs machine virtuelle :** une VM embarque un système d'exploitation complet. Un conteneur partage le noyau de l'hôte, il est donc beaucoup plus léger et démarre en quelques secondes.

## 3. Lancer une instance EC2

### 3.1 Créer l'instance

1. Connecte-toi à la **console AWS** et choisis une région proche de tes utilisateurs.
2. Va dans **EC2 → Instances → Launch instances** (Lancer des instances).
3. **Name** : `django-docker-server`.
4. **AMI** : *Amazon Linux 2* (ou *Amazon Linux 2023*, recommandé).
5. **Instance type** : `t2.micro` ou `t3.micro` (éligible à l'offre gratuite selon ton compte, vérifie les conditions actuelles).
6. **Key pair (login)** : clique sur *Create new key pair*.
   - Nom : `django-key`
   - Type : RSA, format **.pem** (OpenSSH/Linux/macOS) ou .ppk (PuTTY)
   - Le fichier se télécharge **une seule fois** : garde-le précieusement.
7. **Network settings** : on configure le Security Group à l'étape suivante.
8. **Storage** : 8 Go suffisent pour ce tuto.
9. Clique sur **Launch instance**.

### 3.2 Configurer le Security Group (règles de sécurité)

Un **Security Group** est le pare-feu virtuel de ton instance. Il filtre le trafic **entrant** (inbound) et **sortant** (outbound).

Dans *Network settings → Edit*, crée un groupe `django-docker-sg` avec ces règles entrantes :

| Type | Protocole | Port | Source | Rôle |
|---|---|---|---|---|
| SSH | TCP | 22 | **My IP** | Se connecter à l'instance |
| HTTP | TCP | 80 | 0.0.0.0/0 | Accéder au site (recommandé) |
| Custom TCP | TCP | 8000 | 0.0.0.0/0 | Optionnel, pour tester directement sur le port Django |

**Bonnes pratiques de sécurité :**

- **Ne jamais ouvrir le port 22 à `0.0.0.0/0`** : des robots scannent Internet en permanence. Utilise *My IP*. Si ton IP change souvent, mets à jour la règle ou utilise AWS Systems Manager Session Manager.
- N'ouvre que les ports dont tu as besoin. Une règle ouverte « au cas où » est une surface d'attaque.
- Par défaut, tout le trafic sortant est autorisé : c'est utile pour télécharger les images Docker et les paquets.

> Tu peux modifier les règles après coup : **EC2 → Security Groups → ton groupe → Edit inbound rules**. Les changements sont appliqués immédiatement, sans redémarrer l'instance.

## 4. Se connecter à l'instance en SSH

Dans la console, copie l'**adresse IPv4 publique** de l'instance (par exemple `3.xx.xx.xx`).

### Linux / macOS

```bash
chmod 400 django-key.pem
ssh -i django-key.pem ec2-user@IP_PUBLIQUE
```

- `chmod 400` : SSH refuse les clés lisibles par d'autres utilisateurs (erreur « UNPROTECTED PRIVATE KEY FILE »).
- `ec2-user` est l'utilisateur par défaut sur Amazon Linux.

### Windows (PowerShell avec OpenSSH)

```powershell
ssh -i .\django-key.pem ec2-user@IP_PUBLIQUE
```

Si Windows se plaint des permissions du fichier .pem, restreins-les à ton utilisateur dans *Propriétés → Sécurité*, ou utilise WSL.

À la première connexion, tape `yes` pour accepter l'empreinte du serveur. Tu vois alors le prompt `[ec2-user@ip-172-31-x-x ~]$` : tu es dans ton serveur.

**Problèmes fréquents :**

- *Connection timed out* : le port 22 n'est pas ouvert dans le Security Group, ou ton IP a changé.
- *Permission denied (publickey)* : mauvais utilisateur ou mauvaise clé.

## 5. Installer Docker sur EC2

### 5.1 Mettre à jour le système

```bash
sudo yum update -y
```

(Sur Amazon Linux 2023 : `sudo dnf update -y`.)

### 5.2 Installer Docker

```bash
sudo yum install -y docker
```

Sur Amazon Linux 2, une alternative courante est `sudo amazon-linux-extras install docker -y`. Sur Amazon Linux 2023 : `sudo dnf install -y docker`.

### 5.3 Démarrer et activer Docker

```bash
sudo systemctl start docker
sudo systemctl enable docker
sudo systemctl status docker
```

- `start` : lance le service maintenant.
- `enable` : le relance automatiquement au redémarrage de l'instance.

### 5.4 Utiliser Docker sans `sudo`

```bash
sudo usermod -aG docker ec2-user
```

Déconnecte-toi puis reconnecte-toi (`exit`, puis nouvelle connexion SSH) pour que le groupe soit pris en compte.

> Appartenir au groupe `docker` donne des droits équivalents à root sur la machine. C'est acceptable pour un serveur de test ou personnel, mais à manier avec précaution en production.

### 5.5 Vérifier l'installation

```bash
docker --version
docker run hello-world
```

Si tu vois « Hello from Docker! », tout fonctionne : Docker a téléchargé l'image `hello-world`, créé un conteneur et exécuté le programme.

## 6. Préparer l'application Django

On crée le projet **sur ta machine locale** (ou directement sur EC2, au choix). Ensuite, on le transfère sur le serveur.

### 6.1 Créer le projet

```bash
mkdir django-docker && cd django-docker
python3 -m venv venv
source venv/bin/activate        # Windows : venv\Scripts\activate
pip install django gunicorn whitenoise
django-admin startproject config .
python manage.py startapp core
```

Structure obtenue :

```text
django-docker/
├── config/
│   ├── settings.py
│   ├── urls.py
│   └── wsgi.py
├── core/
│   ├── views.py
│   └── ...
├── manage.py
└── requirements.txt (à créer)
```

### 6.2 Une page d'accueil simple

Dans `core/views.py` :

```python
from django.http import HttpResponse

def home(request):
    return HttpResponse("<h1>Django tourne dans Docker sur AWS EC2 !</h1>")
```

Dans `config/urls.py` :

```python
from django.contrib import admin
from django.urls import path
from core.views import home

urlpatterns = [
    path("admin/", admin.site.urls),
    path("", home),
]
```

### 6.3 Adapter `settings.py` pour la production

On ne met jamais de secrets en dur dans le code. On lit la configuration depuis des **variables d'environnement**.

En haut de `config/settings.py`, ajoute `import os`, puis modifie ces lignes :

```python
import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent

SECRET_KEY = os.environ.get("SECRET_KEY", "cle-de-dev-a-changer")

DEBUG = os.environ.get("DEBUG", "False") == "True"

ALLOWED_HOSTS = os.environ.get("ALLOWED_HOSTS", "localhost,127.0.0.1").split(",")

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",   # sert les fichiers statiques
    # ... le reste des middlewares par défaut
]

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
```

Points clés :

- `DEBUG=False` par défaut : ne jamais laisser `DEBUG=True` sur un serveur public.
- `ALLOWED_HOSTS` : Django refuse les requêtes dont l'en-tête Host n'est pas listé (erreur *DisallowedHost*). On y mettra l'IP publique ou le nom de domaine de l'instance.
- **WhiteNoise** permet à Gunicorn de servir les fichiers statiques sans Nginx, ce qui simplifie ce tuto. En production à grande échelle, on met généralement Nginx devant.

### 6.4 Le fichier `requirements.txt`

```bash
pip freeze > requirements.txt
```

Ou écris-le à la main avec des versions épinglées :

```text
Django>=5.0,<6.0
gunicorn>=22.0
whitenoise>=6.6
```

### 6.5 Tester en local avant de dockeriser

En développement local, active `DEBUG` pour que `runserver` serve aussi les fichiers statiques de l'admin. Dans PowerShell :

```powershell
$env:DEBUG = "True"
$env:ALLOWED_HOSTS = "localhost,127.0.0.1"
python manage.py migrate
python manage.py createsuperuser
python manage.py runserver
```

Ouvre `http://127.0.0.1:8000/admin/` et connecte-toi avec le compte créé. Tu peux aussi vérifier la page d'accueil sur `http://127.0.0.1:8000`. En production, garde `DEBUG=False` et lance `python manage.py collectstatic --noinput` avant Gunicorn (le Dockerfile le fait à la construction de l'image).

Pour Linux/macOS, définis les variables avant de lancer les commandes :

```bash
export DEBUG=True
export ALLOWED_HOSTS=localhost,127.0.0.1
```

Règle d'or : **si ça ne marche pas en local, ça ne marchera pas dans Docker**.

## 7. Dockeriser l'application

### 7.1 Le Dockerfile

À la racine du projet, crée un fichier nommé exactement `Dockerfile` (sans extension) :

```dockerfile
# Les dépendances sont installées dans un environnement réutilisable.
FROM python:3.11-slim AS builder
ENV VIRTUAL_ENV=/opt/venv
RUN python -m venv "$VIRTUAL_ENV"
ENV PATH="$VIRTUAL_ENV/bin:$PATH"
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# L'image finale doit aussi recevoir l'environnement qui contient Django.
FROM python:3.11-slim AS runtime
ENV VIRTUAL_ENV=/opt/venv \
    PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY manage.py .
COPY config ./config
COPY core ./core

RUN python manage.py collectstatic --noinput \
    && addgroup --system app \
    && adduser --system --ingroup app app \
    && chown -R app:app /app
USER app
EXPOSE 8000
CMD ["gunicorn", "config.wsgi:application", "--bind", "0.0.0.0:8000", "--workers", "3", "--no-control-socket"]
```

**Explication ligne par ligne :**

- Les deux étapes utilisent `python:3.11-slim` : l'étape finale doit utiliser la même version Python que celle de l'environnement virtuel.
- L'environnement `/opt/venv` est copié du builder vers l'image finale. Sans cette copie, Django reste dans l'étape builder et `ModuleNotFoundError: No module named 'django'` apparaît au démarrage.
- `ENV PYTHONUNBUFFERED=1` : les logs s'affichent immédiatement dans `docker logs`.
- `COPY requirements.txt .` puis `RUN pip install` : Docker met en cache l'installation. Tant que `requirements.txt` ne change pas, les dépendances ne sont pas réinstallées lors d'un rebuild.
- Le code est copié fichier par fichier pour ne pas embarquer le virtualenv local ni la base SQLite locale.
- `collectstatic` : rassemble les fichiers CSS/JS dans `staticfiles/`.
- `USER app` : ne jamais exécuter l'application en root dans le conteneur.
- `EXPOSE 8000` : simple documentation. Cela **ne publie pas** le port : c'est le `-p` au lancement qui le fait.
- `0.0.0.0` : indispensable. Si Gunicorn écoutait sur `127.0.0.1`, il ne serait joignable que depuis l'intérieur du conteneur.
- **Gunicorn** remplace `runserver`, qui est réservé au développement.

### 7.2 Le fichier `.dockerignore`

Il évite de copier des fichiers inutiles ou sensibles dans l'image :

```text
venv/
__pycache__/
*.pyc
.git/
.env
db.sqlite3
staticfiles/
```

Résultat : image plus petite, build plus rapide, et aucun secret embarqué par erreur.

## 8. Transférer le projet sur EC2

Deux méthodes.

### Méthode A : Git (recommandée)

En local, pousse ton projet sur GitHub. Puis sur EC2 :

```bash
sudo yum install -y git
git clone https://github.com/TON_UTILISATEUR/django-docker.git
cd django-docker
```

Pour un dépôt privé, utilise un *Personal Access Token* ou une clé de déploiement.

### Méthode B : SCP (sans Git)

Depuis ta machine locale, hors de la session SSH :

```bash
scp -i django-key.pem -r django-docker ec2-user@IP_PUBLIQUE:~/
```

Puis, sur EC2 : `cd ~/django-docker`.

## 9. Construire l'image Docker

Sur EC2, dans le dossier contenant le `Dockerfile` :

```bash
docker build -t django-app:1.0 .
```

- `-t django-app:1.0` : nom et tag de l'image.
- `.` : le contexte de build (le dossier courant).

Tu vois chaque étape du Dockerfile s'exécuter. Vérifie le résultat :

```bash
docker images
```

Tu dois voir `django-app` avec le tag `1.0`, ainsi que sa taille.

## 10. Lancer le conteneur et exposer le port

### 10.1 Commande de lancement

```bash
docker run -d \
  --name django-container \
  -p 80:8000 \
  -e SECRET_KEY='remplace-par-une-longue-cle-aleatoire' \
  -e DEBUG=False \
  -e ALLOWED_HOSTS='IP_PUBLIQUE,localhost' \
  --restart unless-stopped \
  django-app:1.0
```

**Chaque option :**

- `-d` : mode détaché (en arrière-plan).
- `--name` : nom lisible du conteneur.
- `-p 80:8000` : **port hôte : port conteneur**. Le trafic arrivant sur le port 80 de l'EC2 est redirigé vers le port 8000 du conteneur. Pour tester sur 8000 directement, utilise `-p 8000:8000`.
- `-e` : variables d'environnement lues par `settings.py`.
- `--restart unless-stopped` : le conteneur redémarre après un crash ou un reboot de l'instance (Docker étant activé avec `systemctl enable`).

Pour générer une bonne `SECRET_KEY` :

```bash
python3 -c "import secrets; print(secrets.token_urlsafe(50))"
```

### 10.2 Vérifier que tout tourne

```bash
docker ps
docker logs django-container
docker logs -f django-container     # suivre les logs en direct
```

Test depuis le serveur lui-même :

```bash
curl http://localhost
```

### 10.3 Tester depuis ton navigateur

Ouvre `http://IP_PUBLIQUE` (port 80) ou `http://IP_PUBLIQUE:8000` si tu as mappé le port 8000 et ouvert la règle correspondante.

Tu dois voir : **« Django tourne dans Docker sur AWS EC2 ! »** 🎉

## 11. Dépannage : « ça ne s'affiche pas »

| Symptôme | Cause probable | Solution |
|---|---|---|
| Le navigateur tourne sans fin (timeout) | Port non ouvert dans le Security Group | Ajouter la règle inbound (80 ou 8000) |
| `curl localhost` marche sur EC2 mais pas depuis l'extérieur | Security Group | Idem, vérifier aussi que tu utilises `http://` et pas `https://` |
| Erreur **DisallowedHost** | IP absente de `ALLOWED_HOSTS` | Relancer avec `-e ALLOWED_HOSTS='IP,...'` |
| Connection refused | Conteneur arrêté ou mauvais mapping | `docker ps -a`, puis `docker logs` |
| Le conteneur s'arrête tout de suite | Erreur dans le code ou la config | `docker logs django-container` |
| `permission denied` sur le socket Docker | Utilisateur pas dans le groupe docker | Refaire `usermod` puis se reconnecter |
| Page sans CSS (admin moche) | Statiques non collectés ou WhiteNoise absent | Vérifier `collectstatic` et le middleware |
| *port is already allocated* | Port hôte déjà utilisé | Changer le port hôte ou arrêter l'autre conteneur |

Réflexe de debug en 3 étapes : **(1)** `docker ps` pour voir si le conteneur tourne, **(2)** `docker logs` pour lire l'erreur, **(3)** `curl localhost` pour séparer un problème d'application d'un problème réseau/Security Group.

## 12. Commandes Docker essentielles

```bash
docker ps                       # conteneurs en cours
docker ps -a                    # tous les conteneurs, y compris arrêtés
docker images                   # images locales
docker logs -f NOM              # logs en direct
docker exec -it NOM bash        # ouvrir un shell dans le conteneur
docker stop NOM                 # arrêter
docker start NOM                # redémarrer
docker restart NOM              # relancer
docker rm NOM                   # supprimer un conteneur arrêté
docker rm -f NOM                # forcer la suppression
docker rmi IMAGE                # supprimer une image
docker system prune             # nettoyer ressources inutilisées (attention)
docker stats                    # CPU / RAM en direct
```

Appliquer une migration ou créer un superuser dans le conteneur :

```bash
docker exec -it django-container python manage.py migrate
docker exec -it django-container python manage.py createsuperuser
```

## 13. Mettre à jour l'application (redéploiement)

Tu as modifié ton code. Sur EC2 :

```bash
cd django-docker
git pull
docker build -t django-app:1.1 .
docker stop django-container && docker rm django-container
docker run -d --name django-container -p 80:8000 \
  -e SECRET_KEY='...' -e ALLOWED_HOSTS='IP_PUBLIQUE,localhost' \
  --restart unless-stopped django-app:1.1
```

Grâce au cache des couches, le rebuild est rapide tant que `requirements.txt` n'a pas changé. Utiliser un nouveau tag (`1.1`) permet un retour arrière facile vers `1.0`.

## 14. Aller plus loin

### 14.1 Docker Compose

Plutôt que de retaper une longue commande `docker run`, décris ta configuration dans `docker-compose.yml` :

```yaml
services:
  web:
    build: .
    container_name: django-container
    ports:
      - "80:8000"
    environment:
      SECRET_KEY: ${SECRET_KEY}
      DEBUG: "False"
      ALLOWED_HOSTS: ${ALLOWED_HOSTS}
    restart: unless-stopped
```

Crée un fichier `.env` à côté (jamais commité dans Git) :

```text
SECRET_KEY=une-longue-cle-secrete
ALLOWED_HOSTS=IP_PUBLIQUE,localhost
```

Puis lance :

```bash
docker compose up -d --build
docker compose logs -f
docker compose down
```

Si la commande `docker compose` n'existe pas sur ton instance, installe le plugin Compose (la procédure dépend de la distribution) ou utilise l'ancienne commande `docker-compose` si elle est installée.

### 14.2 Base de données

Par défaut Django utilise SQLite, stockée **dans le conteneur** : si tu supprimes le conteneur, tu perds les données. Deux solutions :

- **Volume Docker** : `-v django-data:/app/data` pour persister un dossier.
- **Vraie base** : PostgreSQL dans un autre conteneur (via Compose) ou, mieux en production, **Amazon RDS**.

### 14.3 Publier l'image sur Docker Hub

```bash
docker login
docker tag django-app:1.0 TON_PSEUDO/django-app:1.0
docker push TON_PSEUDO/django-app:1.0
```

Sur n'importe quel serveur, tu peux ensuite faire `docker pull TON_PSEUDO/django-app:1.0` puis `docker run`. Pour rester dans l'écosystème AWS, tu peux utiliser **Amazon ECR**.

### 14.4 HTTPS et nom de domaine

- Associe une **Elastic IP** à l'instance pour qu'elle garde la même adresse après un arrêt/démarrage.
- Pointe ton domaine vers cette IP (enregistrement DNS A).
- Mets **Nginx** (ou un Application Load Balancer AWS) devant Django pour gérer HTTPS avec Let's Encrypt ou AWS Certificate Manager.
- Ouvre le port 443 dans le Security Group.

### 14.5 Sécurité : checklist

- SSH limité à ton IP, clé .pem protégée
- `DEBUG=False`, `SECRET_KEY` unique et jamais dans Git
- Conteneur non-root (déjà fait dans notre Dockerfile)
- Images à jour (`docker pull`, rebuild régulier)
- Mises à jour système régulières (`sudo yum update -y`)
- Pas de ports inutiles ouverts
- Sauvegardes des données (snapshots EBS, dumps de base)

## 15. Nettoyer pour éviter une facture surprise

À la fin de la démo :

1. Arrête et supprime le conteneur : `docker rm -f django-container`
2. Dans la console EC2 : **Instance state → Terminate instance** (une instance simplement *stoppée* ne coûte plus de calcul, mais ses volumes EBS restent facturés).
3. Libère les **Elastic IP** non utilisées (elles peuvent être facturées).
4. Supprime le Security Group et la key pair si tu n'en as plus besoin.

## 16. Récapitulatif

1. EC2 lancée avec une key pair et un Security Group (22 depuis ton IP, 80 ou 8000 ouverts)
2. Connexion `ssh -i cle.pem ec2-user@IP`
3. Docker installé, démarré et activé
4. Projet Django prêt pour la production (variables d'environnement, Gunicorn, WhiteNoise)
5. `Dockerfile` + `.dockerignore`
6. `docker build -t django-app:1.0 .`
7. `docker run -d -p 80:8000 ... django-app:1.0`
8. Test dans le navigateur sur `http://IP_PUBLIQUE`

## 17. Idée de découpage en chapitres pour la vidéo YouTube

```text
00:00 Introduction et ce qu'on va construire
01:00 Docker expliqué simplement (image, conteneur, Dockerfile)
04:00 Lancer l'instance EC2
07:00 Security Group : ouvrir les bons ports
10:00 Connexion SSH
12:00 Installer Docker sur EC2
16:00 Créer et préparer l'application Django
22:00 Écrire le Dockerfile et le .dockerignore
28:00 Transférer le projet (Git / SCP)
30:00 Docker build
33:00 Docker run et mapping des ports
36:00 Test dans le navigateur
38:00 Dépannage des erreurs courantes
42:00 Docker Compose et Docker Hub (bonus)
46:00 Nettoyage des ressources AWS
48:00 Conclusion
```


sudo docker rm -f django-container
sudo docker build -t django-app:latest .

SECRET_KEY=$(openssl rand -hex 32)
sudo docker run -d --name django-container --restart unless-stopped \
  -p 8000:8000 \
  -e SECRET_KEY="$SECRET_KEY" \
  -e ALLOWED_HOSTS='IP_PUBLIQUE,localhost,127.0.0.1' \
  -e DEBUG=False \
  django-app:latest
Les timecodes sont indicatifs : ajuste-les après montage.

Bon déploiement ! 🚀
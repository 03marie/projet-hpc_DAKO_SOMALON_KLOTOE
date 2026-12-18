# Projet HPC 2026-2027 — Programmation parallèle MPI & OpenMP

IMSP — Master 2 TIC — Calcul scientifique haute performance

**Étudiants :** DAKO Sèdjro · SOMALON Marie-Grégory · KLOTOE Michaël

## Contenu du rendu

| Livrable demandé | Où le trouver |
|---|---|
| Rapport (tests, tableaux, courbes, interprétation) | `rapport/rapport.pdf` |
| Codes sources C commentés | `src/partieA/`, `src/partieB/`, `src/partieC/` |
| Scripts de compilation et d'exécution | `Makefile`, `scripts/`, `slurm/` |
| Résultats expérimentaux bruts (série retenue) | `resultats/brut/` (CSV + journaux complets), `resultats/slurm/` |
| Tableaux et courbes | `resultats/tableaux/`, `resultats/courbes/` |
| Environnement de test | `resultats/env/environnement.txt`, `resultats/env/config_cluster/` |
| Preuves de validation | `resultats/validation/`, `resultats/env/verification_*.log` |
| Première série de mesures (comparaison, annexe A du rapport) | `resultats/serie1_avec_bureau/` |

Cluster utilisé : 3 VM Ubuntu 24.04.5 (master, node1, node2), 1 vCPU chacune, NFS `/cluster`, Open MPI 4.1.6, SLURM 23.11.4 (partition `debug` = master + node1 + node2). Détails et justification des choix : section 1 du rapport.

## Reproduire les résultats (résumé)

Sur le master, depuis `/cluster/projet-hpc` :

```bash
./scripts/00_verifier_env.sh --complet   # vérification complète du cluster
./scripts/01_compiler.sh                 # compilation -O2 de toutes les versions
./scripts/02_valider.sh                  # correction des programmes (17 cas)
./slurm/soumettre_tout.sh                # mesures via SLURM : validation -> A -> B -> C
python3 scripts/07_analyser.py           # tableaux et courbes
./scripts/06_collecter_env.sh            # relevé de l'environnement
```

Le reste de ce fichier est le guide détaillé d'installation et de lancement.

## Logiciels installés, par rôle

| Logiciel | master | node1, node2 | Rôle |
|---|:---:|:---:|---|
| `openssh-server` | ✔ | ✔ | lancement des processus MPI à distance |
| `build-essential` (gcc, make, libgomp) | ✔ | ✔ | compilation (master) ; runtime OpenMP (nœuds) |
| `nfs-kernel-server` | ✔ | | serveur du partage `/cluster` |
| `nfs-common` | | ✔ | montage de `/cluster` |
| `openmpi-bin`, `libopenmpi-dev` | ✔ | ✔ | MPI, même version partout |
| `munge`, `libmunge-dev` | ✔ | ✔ | authentification SLURM, même clé partout |
| `slurm-wlm` | ✔ | ✔ | service `slurmctld` sur le master ; `slurmd` sur les 3 machines (le master calcule aussi) |
| `python3-matplotlib` | ✔ | | courbes (`07_analyser.py`) |

Les versions effectivement installées sur chaque machine sont relevées par `scripts/06_collecter_env.sh` dans `resultats/env/environnement.txt`.

## Arborescence

```
projet-hpc/
├── README.md                  ← présentation du rendu + guide
├── config.sh                  ← PARAMÈTRES à adapter (nœuds, interface réseau, tailles, répétitions)
├── hosts                      ← hostfile OpenMPI (exécution directe hors SLURM)
├── Makefile                   ← compile toutes les versions avec le même -O2
├── src/
│   ├── commun.h               ← lecture des arguments + format des lignes RESULT
│   ├── hello_mpi.c            ← test du cluster (utilisé par la vérification)
│   ├── partieA/               ← produit scalaire
│   │   ├── ps_seq.c                  A.1 séquentiel
│   │   ├── ps_master_worker.c        A.2/A.3 Send/Recv, W workers quelconque, reste géré, 64 bits
│   │   └── ps_scatterv_reduce.c      A.5 Scatterv + Reduce (bloc vide pour le rang 0)
│   ├── partieB/               ← produit matriciel C = A × B
│   │   ├── matrice_commun.h          init déterministe, noyau i-k-j, vérification + tolérance justifiée
│   │   ├── matrice_seq.c             B.1
│   │   ├── matrice_omp.c             B.2 (parallel for sur les lignes)
│   │   ├── matrice_mpi_commun.h      Scatterv / Bcast / Gatherv + chrono max des rangs
│   │   ├── matrice_mpi.c             B.3
│   │   └── matrice_hybride.c         B.4 (MPI_Init_thread FUNNELED, niveau vérifié)
│   └── partieC/
│       ├── c1_carres.c               C.1 static / dynamic, threads réels affichés
│       └── c2_somme.c                C.2 nosync / private / firstprivate / critical / atomic / reduction
├── scripts/
│   ├── lib_commun.sh          ← fonctions partagées (mpirun, mesures, CSV)
│   ├── 00_verifier_env.sh     ← ★ VÉRIFICATION COMPLÈTE DE L'ENVIRONNEMENT
│   ├── 01_compiler.sh
│   ├── 02_valider.sh          ← correction de toutes les versions (avant toute mesure)
│   ├── 03_mesurer_partieA.sh
│   ├── 04_mesurer_partieB.sh
│   ├── 05_mesurer_partieC.sh
│   ├── 06_collecter_env.sh    ← CPU, cœurs, RAM, OS, versions (protocole point 1)
│   └── 07_analyser.py         ← médianes, S, E, tableaux et courbes
├── slurm/
│   ├── job_validation.sbatch
│   ├── job_partieA.sbatch
│   ├── job_partieB.sbatch
│   ├── job_partieC.sbatch
│   └── soumettre_tout.sh      ← validation → A → B → C enchaînés
├── resultats/
│   ├── env/          vérification, compilation, environnement.txt
│   ├── validation/   journaux de validation
│   ├── brut/         partieA.csv, partieB.csv, partieC.csv + logs complets (livrable « résultats bruts »)
│   ├── slurm/        sorties des jobs
│   ├── tableaux/     synthese.csv, tableau_resultats.md
│   ├── courbes/      *.png (temps, accélération, efficacité)
│   └── serie1_avec_bureau/   première série de mesures (comparaison)
└── rapport/
    └── rapport.pdf            ← rapport final
```

## Guide de lancement, étape par étape

Toutes les commandes se lancent **sur le master**, avec **votre compte utilisateur** (pas root), **depuis la racine du projet**.

### Étape 0 — Mettre le projet dans le partage NFS

Les nœuds doivent trouver les binaires au même chemin, donc le projet doit être sous `/cluster`.

```bash
cp -r projet-hpc /cluster/          # ou : scp -r projet-hpc <user>@master:/cluster/
cd /cluster/projet-hpc
chmod +x scripts/*.sh scripts/*.py slurm/*.sh
```

Si `/cluster` appartient à `nobody` (voir le TP), donnez-vous les droits : `sudo chown -R $USER: /cluster/projet-hpc`.

### Étape 1 — Adapter `config.sh` et `hosts`

- `MASTER`, `NOEUDS_CALCUL` : les noms de `/etc/hosts`.
- `hosts` : un `slots=` par machine, égal au nombre de cœurs réels.
- `MPI_IFACE` : à laisser vide pour l'instant. L'étape 2 vous indiquera la valeur à mettre (par exemple `enp0s8` sous VirtualBox).

### Étape 2 — Vérifier l'environnement ★

```bash
./scripts/00_verifier_env.sh            # vérification standard
./scripts/00_verifier_env.sh --complet  # + un vrai job sbatch MPI de test
./scripts/00_verifier_env.sh --rapide   # sans les tests d'exécution
```

Le script contrôle successivement :

1. le contexte : on est sur le master, pas en root, et le projet est dans `/cluster` ;
2. `/etc/hosts`, en particulier le piège `127.0.1.1 master` ;
3. gcc, OpenMP (test réel avec 2 threads), mpicc, python3 et matplotlib ;
4. le SSH sans mot de passe ;
5. la cohérence des nœuds : architecture, OS, version d'OpenMPI, libgomp, **même UID** et **horloges synchronisées** ;
6. NFS : un fichier écrit par le master doit être lu par chaque nœud ;
7. Munge : un jeton du master doit être décodé par chaque nœud (clé identique) ;
8. SLURM : services, états des nœuds (`down` et `drain` sont détectés), `slurm.conf` identique partout, CPUs déclarés ≤ CPUs réels, `MpiDefault` ;
9. l'interface réseau du cluster et le pare-feu ;
10. le hostfile ;
11. les tests d'exécution : MPI local, MPI sur **plusieurs machines distinctes**, `srun` et (avec `--complet`) `sbatch`.

Chaque `[ÉCHEC]` est suivi d'une ligne `→` qui donne la commande de correction. Corrigez, puis relancez jusqu'à obtenir **0 échec** (le code retour vaut alors 0). Le rapport est enregistré dans `resultats/env/`.

### Étape 3 — Compiler

```bash
./scripts/01_compiler.sh        # -O2 pour toutes les versions (exigence du protocole)
```

### Étape 4 — Valider la correction

```bash
./scripts/02_valider.sh
```

Ce script couvre :

- **Partie A** : N=100 avec 4 workers (25 éléments chacun) et N=10 avec 3 workers (gestion du reste).
- **Partie B** : affichage des matrices à N=4 et vérification complète à N=128.
- **Partie C** : démonstrations de la condition de concurrence et de private/firstprivate. Pour ces cas, un résultat **faux est attendu** : c'est le but.

Toute la sortie est à copier dans le rapport.

### Étape 5 — Mesurer

**Option A, via SLURM (recommandée).**

```bash
./slurm/soumettre_tout.sh
squeue -u $USER
tail -f resultats/slurm/*.out
```

Les jobs sont enchaînés un par un, pour que deux mesures ne se perturbent jamais.

**Option B, en direct depuis le master** (hostfile `hosts`, OpenMP sur le master) :

```bash
./scripts/03_mesurer_partieA.sh
./scripts/04_mesurer_partieB.sh
./scripts/05_mesurer_partieC.sh
```

Chaque configuration est mesurée `REPETITIONS` fois (5 par défaut). Les lignes sont ajoutées à `resultats/brut/*.csv`. Pour repartir de zéro, supprimez ces CSV.

### Étape 6 — Environnement de test et analyse

```bash
./scripts/06_collecter_env.sh   # → resultats/env/environnement.txt
python3 scripts/07_analyser.py  # → resultats/tableaux/ et resultats/courbes/
```

Le tableau `tableau_resultats.md` reprend le format du sujet (Version | N | MPI | Threads | Temps | S | E). Une configuration marquée ⚠ utilise plus de processus ou de threads que de cœurs : interprétez-la comme de la **surcharge**.

## Ce qu'il faut savoir sur les ressources (3 VM × 1 vCPU)

- Le PC hôte a 2 cœurs physiques / 4 threads : chaque VM a **1 vCPU**. Le cluster a donc **3 cœurs** en exécution directe (`hosts` : `slots=1` partout) et **3 CPU** sous SLURM (master inclus dans la partition, `CPUs=1`). Ces valeurs se règlent dans `config.sh` (`SLURM_NOEUDS`, `SLURM_TACHES`) et `hosts`.
- Les configurations imposées par le sujet qui dépassent ces cœurs sont quand même mesurées, avec `--oversubscribe`, et marquées ⚠ : Partie A avec 2 et 4 workers sous SLURM, hybrides 1×4 / 2×2 / 4×1, OpenMP à 2, 4, 8 threads. C'est un résultat à part entière : il montre la limite matérielle (question de synthèse de la partie C).
- Les 3 VM partagent 4 threads physiques avec le PC hôte : fermez les autres applications pendant les mesures, sinon le bruit est important.

## Dépannage rapide

| Symptôme | Cause probable | Correction |
|---|---|---|
| `mpirun` se bloque entre machines | OpenMPI utilise l'interface NAT | `MPI_IFACE="enp0s8"` (valeur donnée par l'étape 2) |
| `nœud ... down` ou `drain` | slurmd redémarré, ou CPUs mal déclarés | `sudo scontrol update nodename=node1 state=resume` |
| `unmunge: Invalid credential` | clé munge différente, ou horloge | recopier la clé, `chown munge:munge`, `chmod 400`, `timedatectl set-ntp true` |
| `slurmctld` ne démarre pas | `MpiDefault=mpi/openmpi` (plugin retiré) | `MpiDefault=none` dans slurm.conf, partout |
| sortie SLURM absente | dossier `resultats/slurm` manquant ou non partagé | lancer depuis `/cluster/projet-hpc` (le script le crée) |
| `No such file` sur un nœud | projet hors de `/cluster`, ou NFS non monté | étape 0 + `sudo mount master:/cluster /cluster` |

# =============================================================================
#  config.sh — Paramètres du projet HPC (à ADAPTER à votre cluster)
#  Ce fichier est « sourcé » par tous les scripts : ne pas l'exécuter.
# =============================================================================

# --- Topologie du cluster (cf. TP de création du cluster) --------------------
MASTER="master"                     # nom du nœud maître (/etc/hosts)
NOEUDS_CALCUL="node1 node2"         # nœuds de calcul (slurmd)
REPERTOIRE_PARTAGE="/cluster"       # export NFS monté sur tous les nœuds

# Fichier hostfile OpenMPI pour l'exécution DIRECTE (hors SLURM)
HOSTFILE="${RACINE}/hosts"

# Ressources SLURM utilisées par les jobs (doivent correspondre à slurm.conf :
# nœuds de la partition × CPUs déclarés). Ici : master + node1 + node2, 1 CPU chacun.
SLURM_NOEUDS=3
SLURM_TACHES=3

# --- Mode d'exécution ---------------------------------------------------------
#  auto   : SLURM si on est dans un job (SLURM_JOB_ID défini), sinon direct
#  direct : mpirun --hostfile $HOSTFILE depuis le master
#  slurm  : on suppose être dans une allocation SLURM (sbatch/salloc)
MODE_EXEC="auto"

# --- Options OpenMPI ----------------------------------------------------------
# Interface réseau du réseau du cluster (ex. enp0s8 en VirtualBox « réseau
# interne/host-only »). Laisser vide pour laisser OpenMPI choisir.
# !! Si mpirun se bloque entre plusieurs machines, c'est presque toujours ça :
#    00_verifier_env.sh vous indiquera l'interface qui porte l'IP du master.
MPI_IFACE=""

# Options passées à tous les mpirun :
#  --bind-to none            : sinon OpenMPI peut lier chaque processus à 1 cœur
#                              et tous les threads OpenMP s'y entassent ;
#  plm_rsh_no_tree_spawn 1   : le master lance lui-même tous les démons
#                              (pas de ssh nœud -> nœud, non configuré au TP).
MPI_OPTS_BASE="--bind-to none --mca plm_rsh_no_tree_spawn 1"

# Placement des processus : « --map-by node » répartit les rangs à tour de
# rôle sur les machines (rang 0 sur la 1re, rang 1 sur la 2e, ...).
# Mettre « --map-by slot » pour remplir chaque machine avant la suivante.
MPI_PLACEMENT="--map-by node"

# Mettre à 1 UNIQUEMENT si vous travaillez en root (déconseillé).
AUTORISER_ROOT=0

# --- Protocole de mesure -----------------------------------------------------
REPETITIONS=5                       # >= 5 mesures par configuration (médiane)
ECHAUFFEMENT=1                      # exécutions de chauffe NON enregistrées avant les mesures
                                    # (chargement du binaire via NFS, caches, fréquence CPU)

# Partie A
A_TAILLES="100 10000 100000 1000000"
A_WORKERS="1 2 4"                   # np = workers + 1 (master inclus) ; demandé par le sujet

# Partie B
B_TAILLES="128 256 512 1024"
B_THREADS_OMP="1 2 4"
B_PROCS_MPI="1 2 3 4"            # 4 > 3 cœurs : surcharge signalée
B_CONFIGS_HYBRIDES="1x4 2x2 4x1"    # « PxT » imposées par le sujet ; 2x4 ajouté auto si >= 8 cœurs
# Avec 1 cœur par machine, ces configurations sont en surcharge (⚠) : c'est attendu.

# Partie C
C1_TAILLES="1000000 10000000"
C1_CHUNKS_DYNAMIC="1 1000"          # chunk de schedule(dynamic, chunk)
C2_TAILLES="10000 100000 1000000"
C_THREADS="1 2 4 8"                 # au-delà des cœurs : signalé « surcharge »

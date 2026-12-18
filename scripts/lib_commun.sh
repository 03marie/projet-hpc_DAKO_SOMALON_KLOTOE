#!/usr/bin/env bash
# =============================================================================
#  lib_commun.sh — Fonctions communes à tous les scripts (à « sourcer »).
# =============================================================================

# Racine du projet = dossier parent de scripts/
RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export RACINE
# shellcheck source=../config.sh
source "${RACINE}/config.sh"

BIN="${RACINE}/bin"
RES="${RACINE}/resultats"
CSV_ENTETE="date,partie,version,N,np,threads,rep,temps,correct,surcharge,mode,hote"

# ---------- Affichage ----------
if [ -t 1 ]; then
    C_VERT=$'\e[32m'; C_ROUGE=$'\e[31m'; C_JAUNE=$'\e[33m'; C_BLEU=$'\e[34m'; C_GRAS=$'\e[1m'; C_RAZ=$'\e[0m'
else
    C_VERT=""; C_ROUGE=""; C_JAUNE=""; C_BLEU=""; C_GRAS=""; C_RAZ=""
fi
titre()  { echo; echo "${C_GRAS}${C_BLEU}=== $* ===${C_RAZ}"; }
info()   { echo "  ${C_BLEU}i${C_RAZ} $*"; }
succes() { echo "  ${C_VERT}✔${C_RAZ} $*"; }
alerte() { echo "  ${C_JAUNE}!${C_RAZ} $*"; }
erreur() { echo "  ${C_ROUGE}✘${C_RAZ} $*" >&2; }
mourir() { erreur "$*"; exit 1; }

# ---------- Mode d'exécution ----------
mode_execution() {
    case "${MODE_EXEC}" in
        slurm|direct) echo "${MODE_EXEC}" ;;
        *) if [ -n "${SLURM_JOB_ID:-}" ]; then echo slurm; else echo direct; fi ;;
    esac
}

# Nombre total de « slots » (cœurs) disponibles pour MPI
slots_disponibles() {
    if [ "$(mode_execution)" = slurm ]; then
        echo "${SLURM_NTASKS:-${SLURM_NPROCS:-1}}"
    else
        awk '!/^[[:space:]]*#/ && NF { s=1; for(i=2;i<=NF;i++) if ($i ~ /^slots=/) { split($i,a,"="); s=a[2] } t+=s } END { print t+0 }' "${HOSTFILE}"
    fi
}

# Nombre de cœurs du nœud courant (pour OpenMP)
coeurs_locaux() { nproc; }

# Construit la commande mpirun dans le tableau global MPIRUN (np en argument)
construire_mpirun() {
    local np="$1"
    MPIRUN=(mpirun -np "${np}")
    # shellcheck disable=SC2206
    MPIRUN+=(${MPI_OPTS_BASE} ${MPI_PLACEMENT})
    [ "$(mode_execution)" = direct ] && MPIRUN+=(--hostfile "${HOSTFILE}")
    if [ -n "${MPI_IFACE}" ]; then
        MPIRUN+=(--mca btl_tcp_if_include "${MPI_IFACE}" --mca oob_tcp_if_include "${MPI_IFACE}")
    fi
    [ "${np}" -gt "$(slots_disponibles)" ] && MPIRUN+=(--oversubscribe)
    { [ "${AUTORISER_ROOT}" = 1 ] || [ "$(id -u)" = 0 ]; } && MPIRUN+=(--allow-run-as-root)
    MPIRUN+=(-x OMP_NUM_THREADS)
}

# ---------- Mesures ----------
# mesurer <fichier_csv> <surcharge oui|non> <OMP_NUM_THREADS> <commande...>
#   Exécute la commande REPETITIONS fois, extrait les lignes RESULT et les
#   ajoute au CSV brut. La sortie complète va dans resultats/brut/logs/.
mesurer() {
    local csv="$1" surcharge="$2" nth="$3"; shift 3
    local log_dir="${RES}/brut/logs"; mkdir -p "${log_dir}"
    [ -f "${csv}" ] || echo "${CSV_ENTETE}" > "${csv}"
    local log="${log_dir}/$(basename "${csv}" .csv).log"
    local mode; mode="$(mode_execution)"
    local rep ligne e
    # Exécutions de chauffe, journalisées mais non enregistrées dans le CSV
    for e in $(seq 1 "${ECHAUFFEMENT:-0}"); do
        echo "### $(date '+%F %T') CHAUFFE ${e} OMP_NUM_THREADS=${nth} : $*" >> "${log}"
        OMP_NUM_THREADS="${nth}" timeout 900 "$@" >> "${log}" 2>&1
    done
    for rep in $(seq 1 "${REPETITIONS}"); do
        {
            echo "### $(date '+%F %T') rep=${rep} OMP_NUM_THREADS=${nth} : $*"
        } >> "${log}"
        local sortie
        if ! sortie="$(OMP_NUM_THREADS="${nth}" timeout 900 "$@" 2>&1)"; then
            echo "${sortie}" >> "${log}"
            erreur "échec (rep ${rep}) : $*  -> voir ${log}"
            continue
        fi
        echo "${sortie}" >> "${log}"
        while IFS= read -r ligne; do
            # RESULT partie=A version=x N=.. np=.. threads=.. temps=.. correct=..
            echo "${ligne}" | awk -v d="$(date '+%F %T')" -v r="${rep}" -v s="${surcharge}" \
                -v m="${mode}" -v h="$(hostname -s)" '{
                    for (i=2;i<=NF;i++){ split($i,kv,"="); v[kv[1]]=kv[2] }
                    printf "%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n", d, v["partie"], v["version"], v["N"],
                           v["np"], v["threads"], r, v["temps"], v["correct"], s, m, h }' >> "${csv}"
        done < <(echo "${sortie}" | grep '^RESULT ')
    done
}

# Vérifie que les binaires existent
exiger_binaires() {
    local b
    for b in "$@"; do
        [ -x "${BIN}/${b}" ] || mourir "binaire ${BIN}/${b} absent : lancez d'abord scripts/01_compiler.sh"
    done
}

horodatage() { date '+%Y%m%d_%H%M%S'; }

# Sur un master avec bureau graphique, OpenMPI (via hwloc) tente d'ouvrir l'écran
# (DISPLAY) et affiche « Authorization required, but no authorization protocol
# specified ». Sans effet sur les calculs : on coupe cette détection inutile.
unset DISPLAY
export HWLOC_COMPONENTS=-gl

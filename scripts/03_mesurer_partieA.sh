#!/usr/bin/env bash
# =============================================================================
#  03_mesurer_partieA.sh — Mesures de la Partie A (produit scalaire)
#   - séquentiel (référence T1) pour chaque N
#   - Master/Worker et Scatterv/Reduce avec 1, 2, 4 workers (np = W + 1)
#  REPETITIONS mesures par configuration (config.sh) -> resultats/brut/partieA.csv
#  Usage : ./scripts/03_mesurer_partieA.sh      (ou via slurm/job_partieA.sbatch)
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib_commun.sh"
exiger_binaires ps_seq ps_master_worker ps_scatterv_reduce
CSV="${RES}/brut/partieA.csv"
SLOTS="$(slots_disponibles)"
titre "Partie A — mode $(mode_execution), ${SLOTS} slot(s), ${REPETITIONS} répétitions"

for n in ${A_TAILLES}; do
    info "N=${n} : séquentiel"
    mesurer "${CSV}" non 1 "${BIN}/ps_seq" "${n}"
    for w in ${A_WORKERS}; do
        np=$((w + 1))
        surch=non; [ "${np}" -gt "${SLOTS}" ] && surch=oui
        construire_mpirun "${np}"
        for prog in ps_master_worker ps_scatterv_reduce; do
            info "N=${n} : ${prog}, ${w} worker(s) (np=${np}, surcharge=${surch})"
            mesurer "${CSV}" "${surch}" 1 "${MPIRUN[@]}" "${BIN}/${prog}" "${n}"
        done
    done
done
succes "Partie A terminée -> ${CSV}"

#!/usr/bin/env bash
# =============================================================================
#  04_mesurer_partieB.sh — Mesures de la Partie B (C = A x B)
#   séquentiel | OpenMP (B_THREADS_OMP) | MPI (B_PROCS_MPI) |
#   hybride (B_CONFIGS_HYBRIDES « PxT », + 2x4 si >= 8 cœurs disponibles)
#  -> resultats/brut/partieB.csv
#  Usage : ./scripts/04_mesurer_partieB.sh      (ou via slurm/job_partieB.sbatch)
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib_commun.sh"
exiger_binaires matrice_seq matrice_omp matrice_mpi matrice_hybride
CSV="${RES}/brut/partieB.csv"
SLOTS="$(slots_disponibles)"
CL="$(coeurs_locaux)"
CONFIGS="${B_CONFIGS_HYBRIDES}"
if [ "${SLOTS}" -ge 8 ] && [[ " ${CONFIGS} " != *" 2x4 "* ]]; then CONFIGS="${CONFIGS} 2x4"; fi
titre "Partie B — mode $(mode_execution), ${SLOTS} slot(s) MPI, ${CL} cœur(s) local(aux)"
info "configurations hybrides : ${CONFIGS}"

for n in ${B_TAILLES}; do
    info "N=${n} : séquentiel"
    mesurer "${CSV}" non 1 "${BIN}/matrice_seq" "${n}"

    for t in ${B_THREADS_OMP}; do
        surch=non; [ "${t}" -gt "${CL}" ] && surch=oui
        info "N=${n} : OpenMP ${t} thread(s) (surcharge=${surch})"
        mesurer "${CSV}" "${surch}" "${t}" "${BIN}/matrice_omp" "${n}"
    done

    for p in ${B_PROCS_MPI}; do
        surch=non; [ "${p}" -gt "${SLOTS}" ] && surch=oui
        construire_mpirun "${p}"
        info "N=${n} : MPI ${p} processus (surcharge=${surch})"
        mesurer "${CSV}" "${surch}" 1 "${MPIRUN[@]}" "${BIN}/matrice_mpi" "${n}"
    done

    for c in ${CONFIGS}; do
        p="${c%x*}"; t="${c#*x}"
        surch=non; [ $((p * t)) -gt "${SLOTS}" ] && surch=oui
        construire_mpirun "${p}"
        info "N=${n} : hybride ${p} processus x ${t} threads (surcharge=${surch})"
        mesurer "${CSV}" "${surch}" "${t}" "${MPIRUN[@]}" "${BIN}/matrice_hybride" "${n}"
    done
done
succes "Partie B terminée -> ${CSV}"
